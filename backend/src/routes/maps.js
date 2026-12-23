'use strict';

const config = require('../config');
const { haversineKm, estimateDurationMin, round2 } = require('../utils/geo');
const { HttpError } = require('../utils/http');

/**
 * Decodes Google Directions encoded polyline string into [{ lat, lng }, ...].
 */
function decodePolyline(encoded) {
  const points = [];
  let index = 0;
  let lat = 0;
  let lng = 0;

  while (index < encoded.length) {
    let shift = 0;
    let result = 0;
    let byte;
    do {
      byte = encoded.charCodeAt(index++) - 63;
      result |= (byte & 0x1f) << shift;
      shift += 5;
    } while (byte >= 0x20);
    lat += result & 1 ? ~(result >> 1) : result >> 1;

    shift = 0;
    result = 0;
    do {
      byte = encoded.charCodeAt(index++) - 63;
      result |= (byte & 0x1f) << shift;
      shift += 5;
    } while (byte >= 0x20);
    lng += result & 1 ? ~(result >> 1) : result >> 1;

    points.push({ lat: lat / 1e5, lng: lng / 1e5 });
  }
  return points;
}

function parseCoord(url, key) {
  const raw = url.searchParams.get(key);
  if (raw === null || raw.trim() === '') return null;
  const n = Number(raw);
  return Number.isFinite(n) ? n : null;
}

/**
 * Server-side Google Maps proxy endpoints (Blueprint Section 11: API keys stay on server!).
 * Automatically uses official Google Maps APIs when GOOGLE_MAPS_API_KEY is set on Render;
 * falls back cleanly to free OpenStreetMap Nominatim + OSRM so search & routing work immediately.
 */
async function handleMapsRoutes({ method, pathname, url }) {
  const apiKey = config.googleMapsApiKey;
  const geoapifyKey = config.geoapifyApiKey;

  // GET /api/maps/autocomplete?q=...&lat=...&lng=...
  if (method === 'GET' && pathname === '/api/maps/autocomplete') {
    const q = String(url.searchParams.get('q') || '').trim();
    if (q.length < 2) {
      return { status: 200, payload: { ok: true, provider: apiKey ? 'google' : 'osm', predictions: [] } };
    }
    const biasLat = parseCoord(url, 'lat');
    const biasLng = parseCoord(url, 'lng');
    const hasBias = biasLat !== null && biasLng !== null;

    if (apiKey) {
      // 1) Places API (New) — required for projects enabled after Oct 2026
      try {
        const body = {
          input: q,
          includedRegionCodes: ['in'],
          languageCode: 'hi',
        };
        if (hasBias) {
          body.locationBias = {
            circle: {
              center: { latitude: biasLat, longitude: biasLng },
              radius: 50000,
            },
          };
        }
        const newRes = await fetch('https://places.googleapis.com/v1/places:autocomplete', {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            'X-Goog-Api-Key': apiKey,
          },
          body: JSON.stringify(body),
          signal: AbortSignal.timeout(8000),
        });
        if (newRes.ok) {
          const newData = await newRes.json();
          const suggestions = (newData.suggestions || [])
            .map((s) => s.placePrediction)
            .filter(Boolean);
          if (suggestions.length) {
            const predictions = suggestions.map((p) => ({
              placeId: p.placeId,
              name: p.structuredFormat?.mainText?.text || p.text?.text || q,
              address: p.text?.text || p.structuredFormat?.mainText?.text || q,
              provider: 'google',
            }));
            return { status: 200, payload: { ok: true, provider: 'google', predictions } };
          }
        }
      } catch (_) {
        // Try legacy fallback below
      }

      // 2) Places API (Legacy) fallback
      try {
        const params = new URLSearchParams({
          input: q,
          components: 'country:in',
          language: 'hi',
          key: apiKey,
        });
        if (hasBias) {
          params.set('location', `${biasLat},${biasLng}`);
          params.set('radius', '50000');
        }
        const res = await fetch(`https://maps.googleapis.com/maps/api/place/autocomplete/json?${params}`, {
          signal: AbortSignal.timeout(8000),
        });
        const data = await res.json();
        if (data.status === 'OK' || data.status === 'ZERO_RESULTS') {
          const predictions = (data.predictions || []).map((p) => ({
            placeId: p.place_id,
            name: p.structured_formatting?.main_text || p.description,
            address: p.description,
            provider: 'google',
          }));
          if (predictions.length || data.status === 'ZERO_RESULTS') {
            return { status: 200, payload: { ok: true, provider: 'google', predictions } };
          }
        }
      } catch (_) {
        // Fall through to Geoapify / OSM Nominatim
      }
    }

    // 3) Optional Geoapify Autocomplete (tier #2 between Google & OSM — fast, free tier!)
    if (geoapifyKey) {
      try {
        const gParams = new URLSearchParams({
          text: q,
          filter: 'countrycode:in',
          limit: '8',
          apiKey: geoapifyKey,
        });
        if (hasBias) {
          gParams.set('bias', `proximity:${biasLng},${biasLat}`);
        }
        const gRes = await fetch(`https://api.geoapify.com/v1/geocode/autocomplete?${gParams}`, {
          signal: AbortSignal.timeout(7000),
        });
        if (gRes.ok) {
          const gData = await gRes.json();
          const feats = Array.isArray(gData.features) ? gData.features : [];
          if (feats.length) {
            const predictions = feats.map((f) => {
              const props = f.properties || {};
              const lat = Number(props.lat);
              const lng = Number(props.lon);
              const pred = {
                placeId: `geoapify:${props.place_id || `${lat},${lng}`}`,
                name: props.name || props.address_line1 || props.formatted || q,
                address: props.formatted || props.address_line2 || props.name || q,
                lat,
                lng,
                provider: 'geoapify',
              };
              if (hasBias && Number.isFinite(lat) && Number.isFinite(lng)) {
                pred.distanceKm = round2(haversineKm(biasLat, biasLng, lat, lng));
              }
              return pred;
            });
            return { status: 200, payload: { ok: true, provider: 'geoapify', predictions } };
          }
        }
      } catch (_) {
        // Fall through to free OSM Nominatim
      }
    }

    // 4) Free Photon (Komoot) prefix-autocomplete engine — real type-ahead search by name!
    // Supports partial words ('gomti', 'charb', 'chinh'), Hindi ('लखनऊ'), and proximity bias.
    try {
      const pParams = new URLSearchParams({
        q,
        limit: '18',
        lang: 'en',
        lat: String(hasBias ? biasLat : 26.8467),
        lon: String(hasBias ? biasLng : 80.9462),
      });
      const pRes = await fetch(`https://photon.komoot.io/api/?${pParams}`, {
        headers: { 'User-Agent': 'ChaloGoApp/1.0 (https://chalo-go-api.onrender.com)' },
        signal: AbortSignal.timeout(7000),
      });
      if (pRes.ok) {
        const pData = await pRes.json();
        const features = Array.isArray(pData.features) ? pData.features : [];
        const seen = new Set();
        const predictions = [];
        for (const f of features) {
          const props = f.properties || {};
          if (props.countrycode && String(props.countrycode).toUpperCase() !== 'IN') continue;
          const coords = f.geometry?.coordinates;
          if (!Array.isArray(coords) || coords.length < 2) continue;
          const lng = Number(coords[0]);
          const lat = Number(coords[1]);
          if (!Number.isFinite(lat) || !Number.isFinite(lng)) continue;
          const name = String(props.name || props.street || props.city || props.county || q).trim();
          const addrParts = [
            props.name,
            props.street,
            props.district,
            props.city,
            props.county !== props.city ? props.county : null,
            props.state,
            props.postcode,
          ].filter((v) => v && String(v).trim().length > 0);
          // Deduplicate adjacent identical segments in address string
          const uniqueParts = [];
          for (const part of addrParts) {
            const s = String(part).trim();
            if (!uniqueParts.some((u) => u.toLowerCase() === s.toLowerCase())) {
              uniqueParts.push(s);
            }
          }
          const addr = uniqueParts.join(', ') || name;
          const dedupeKey = `${name.toLowerCase()}|${lat.toFixed(2)}|${lng.toFixed(2)}`;
          if (seen.has(dedupeKey)) continue;
          seen.add(dedupeKey);
          const pred = {
            placeId: `photon:${props.osm_type || 'N'}${props.osm_id || `${lat},${lng}`}`,
            name,
            address: addr,
            lat,
            lng,
            provider: 'photon',
          };
          if (hasBias) {
            pred.distanceKm = round2(haversineKm(biasLat, biasLng, lat, lng));
          }
          predictions.push(pred);
          if (predictions.length >= 10) break;
        }
        if (predictions.length) {
          return { status: 200, payload: { ok: true, provider: 'photon', predictions } };
        }
      }
    } catch (_) {
      // Fall through to OSM Nominatim
    }

    // 5) Free OpenStreetMap Nominatim fallback (India scoped, GPS-biased & deduplicated)
    let list = [];
    try {
      const nParams = new URLSearchParams({
        q,
        format: 'jsonv2',
        countrycodes: 'in',
        limit: '15',
        addressdetails: '1',
        'accept-language': 'en',
      });
      if (hasBias) {
        const dLat = 1.0;
        const dLng = 1.0;
        nParams.set('viewbox', `${biasLng - dLng},${biasLat + dLat},${biasLng + dLng},${biasLat - dLat}`);
        nParams.set('bounded', '0');
      }
      const res = await fetch(`https://nominatim.openstreetmap.org/search?${nParams}`, {
        headers: { 'User-Agent': 'ChaloGoApp/1.0 (https://chalo-go-api.onrender.com)' },
        signal: AbortSignal.timeout(8000),
      });
      if (!res.ok) {
        return { status: 200, payload: { ok: true, provider: 'osm', predictions: [] } };
      }
      list = await res.json();
    } catch (_) {
      return { status: 200, payload: { ok: true, provider: 'osm', predictions: [] } };
    }
    const seen = new Set();
    let predictions = [];
    for (const item of Array.isArray(list) ? list : []) {
      const lat = Number(item.lat);
      const lng = Number(item.lon);
      if (!Number.isFinite(lat) || !Number.isFinite(lng)) continue;
      const name = (item.name || String(item.display_name || '').split(',')[0] || q).trim();
      const addr = String(item.display_name || name).trim();
      const dedupeKey = `${name.toLowerCase()}|${lat.toFixed(2)}|${lng.toFixed(2)}`;
      if (seen.has(dedupeKey)) continue;
      seen.add(dedupeKey);
      const pred = {
        placeId: `osm:${item.place_id}`,
        name,
        address: addr,
        lat,
        lng,
        provider: 'osm',
      };
      if (hasBias) {
        pred.distanceKm = round2(haversineKm(biasLat, biasLng, lat, lng));
      }
      predictions.push(pred);
    }
    if (hasBias) {
      predictions.sort((a, b) => (a.distanceKm ?? 0) - (b.distanceKm ?? 0));
    }
    predictions = predictions.slice(0, 8);
    return { status: 200, payload: { ok: true, provider: 'osm', predictions } };
  }

  // GET /api/maps/place?placeId=...
  if (method === 'GET' && pathname === '/api/maps/place') {
    const placeId = String(url.searchParams.get('placeId') || '').trim();
    if (!placeId) throw new HttpError(400, 'placeId आवश्यक है।', 'missing_place_id');
    if (!apiKey) {
      throw new HttpError(503, 'GOOGLE_MAPS_API_KEY सेट नहीं है।', 'google_maps_not_configured');
    }
    // 1) Places API (New) Details
    try {
      const newRes = await fetch(`https://places.googleapis.com/v1/places/${encodeURIComponent(placeId)}?languageCode=hi`, {
        headers: {
          'X-Goog-Api-Key': apiKey,
          'X-Goog-FieldMask': 'id,displayName,formattedAddress,location',
        },
        signal: AbortSignal.timeout(8000),
      });
      if (newRes.ok) {
        const place = await newRes.json();
        if (place.location && Number.isFinite(place.location.latitude) && Number.isFinite(place.location.longitude)) {
          return {
            status: 200,
            payload: {
              ok: true,
              provider: 'google',
              place: {
                name: place.displayName?.text || place.formattedAddress,
                address: place.formattedAddress || place.displayName?.text,
                lat: place.location.latitude,
                lng: place.location.longitude,
              },
            },
          };
        }
      }
    } catch (_) {
      // Try legacy fallback below
    }

    // 2) Places API (Legacy) Details fallback
    const params = new URLSearchParams({
      place_id: placeId,
      fields: 'name,formatted_address,geometry',
      language: 'hi',
      key: apiKey,
    });
    const res = await fetch(`https://maps.googleapis.com/maps/api/place/details/json?${params}`, {
      signal: AbortSignal.timeout(8000),
    });
    const data = await res.json();
    if (data.status !== 'OK' || !data.result?.geometry?.location) {
      throw new HttpError(404, 'स्थान का विवरण नहीं मिला।', 'place_not_found');
    }
    return {
      status: 200,
      payload: {
        ok: true,
        provider: 'google',
        place: {
          name: data.result.name || data.result.formatted_address,
          address: data.result.formatted_address || data.result.name,
          lat: data.result.geometry.location.lat,
          lng: data.result.geometry.location.lng,
        },
      },
    };
  }

  // GET /api/maps/reverse?lat=...&lng=...
  if (method === 'GET' && pathname === '/api/maps/reverse') {
    const lat = parseCoord(url, 'lat');
    const lng = parseCoord(url, 'lng');
    if (lat === null || lng === null) {
      throw new HttpError(400, 'सही lat और lng आवश्यक हैं।', 'invalid_coordinates');
    }

    if (apiKey) {
      const params = new URLSearchParams({
        latlng: `${lat},${lng}`,
        language: 'hi',
        key: apiKey,
      });
      const res = await fetch(`https://maps.googleapis.com/maps/api/geocode/json?${params}`, {
        signal: AbortSignal.timeout(8000),
      });
      const data = await res.json();
      if (data.status === 'OK' && data.results?.length) {
        const first = data.results[0];
        const shortName = first.address_components?.[0]?.short_name || first.formatted_address;
        return {
          status: 200,
          payload: {
            ok: true,
            provider: 'google',
            place: {
              name: shortName,
              address: first.formatted_address,
              lat,
              lng,
            },
          },
        };
      }
    }

    // 2) Optional Geoapify Reverse Geocoding
    if (geoapifyKey) {
      try {
        const gParams = new URLSearchParams({
          lat: String(lat),
          lon: String(lng),
          apiKey: geoapifyKey,
        });
        const gRes = await fetch(`https://api.geoapify.com/v1/geocode/reverse?${gParams}`, {
          signal: AbortSignal.timeout(7000),
        });
        if (gRes.ok) {
          const gData = await gRes.json();
          const props = gData.features?.[0]?.properties;
          if (props) {
            const shortName = props.suburb || props.neighbourhood || props.city || props.county || props.name || 'वर्तमान लोकेशन';
            return {
              status: 200,
              payload: {
                ok: true,
                provider: 'geoapify',
                place: {
                  name: shortName,
                  address: props.formatted || shortName,
                  lat,
                  lng,
                },
              },
            };
          }
        }
      } catch (_) {
        // Fall through to free OSM Nominatim
      }
    }

    // Free OpenStreetMap Nominatim reverse geocoding fallback
    try {
      const nParams = new URLSearchParams({
        lat: String(lat),
        lon: String(lng),
        format: 'jsonv2',
        'accept-language': 'en',
      });
      const res = await fetch(`https://nominatim.openstreetmap.org/reverse?${nParams}`, {
        headers: { 'User-Agent': 'ChaloGoApp/1.0 (https://chalo-go-api.onrender.com)' },
        signal: AbortSignal.timeout(8000),
      });
      if (res.ok) {
        const item = await res.json();
        const addr = item.address || {};
        const shortName =
          addr.suburb || addr.village || addr.town || addr.city_district || addr.city || addr.county || item.name || 'वर्तमान लोकेशन';
        return {
          status: 200,
          payload: {
            ok: true,
            provider: 'osm',
            place: {
              name: shortName,
              address: item.display_name || shortName,
              lat,
              lng,
            },
          },
        };
      }
    } catch (_) {
      // Fall through to coordinate fallback
    }

    return {
      status: 200,
      payload: {
        ok: true,
        provider: 'gps',
        place: {
          name: 'वर्तमान लोकेशन',
          address: `${lat.toFixed(4)}, ${lng.toFixed(4)}`,
          lat,
          lng,
        },
      },
    };
  }

  // GET /api/maps/distance?fromLat=..&fromLng=..&toLat=..&toLng=..
  if (method === 'GET' && pathname === '/api/maps/distance') {
    const fromLat = parseCoord(url, 'fromLat');
    const fromLng = parseCoord(url, 'fromLng');
    const toLat = parseCoord(url, 'toLat');
    const toLng = parseCoord(url, 'toLng');
    if (fromLat === null || fromLng === null || toLat === null || toLng === null) {
      throw new HttpError(400, 'सही from/to निर्देशांक आवश्यक हैं।', 'invalid_coordinates');
    }

    if (apiKey) {
      // 1) Routes API v2 — required for projects enabled after Oct 2026
      try {
        const routeRes = await fetch('https://routes.googleapis.com/directions/v2:computeRoutes', {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            'X-Goog-Api-Key': apiKey,
            'X-Goog-FieldMask': 'routes.distanceMeters,routes.duration,routes.polyline.encodedPolyline',
          },
          body: JSON.stringify({
            origin: { location: { latLng: { latitude: fromLat, longitude: fromLng } } },
            destination: { location: { latLng: { latitude: toLat, longitude: toLng } } },
            travelMode: 'DRIVE',
            languageCode: 'hi',
          }),
          signal: AbortSignal.timeout(9000),
        });
        if (routeRes.ok) {
          const rData = await routeRes.json();
          const route = rData.routes?.[0];
          if (route && Number.isFinite(route.distanceMeters)) {
            const secs = parseInt(String(route.duration || '0'), 10) || 0;
            const poly = route.polyline?.encodedPolyline || '';
            return {
              status: 200,
              payload: {
                ok: true,
                provider: 'google',
                distanceKm: round2(route.distanceMeters / 1000),
                durationMin: Math.max(1, Math.round(secs / 60)),
                polyline: poly ? decodePolyline(poly) : [{ lat: fromLat, lng: fromLng }, { lat: toLat, lng: toLng }],
              },
            };
          }
        }
      } catch (_) {
        // Try legacy fallback below
      }

      // 2) Directions API (Legacy) fallback
      try {
        const params = new URLSearchParams({
          origin: `${fromLat},${fromLng}`,
          destination: `${toLat},${toLng}`,
          mode: 'driving',
          language: 'hi',
          key: apiKey,
        });
        const res = await fetch(`https://maps.googleapis.com/maps/api/directions/json?${params}`, {
          signal: AbortSignal.timeout(9000),
        });
        const data = await res.json();
        if (data.status === 'OK' && data.routes?.length) {
          const leg = data.routes[0].legs[0];
          const poly = data.routes[0].overview_polyline?.points || '';
          return {
            status: 200,
            payload: {
              ok: true,
              provider: 'google',
              distanceKm: round2(leg.distance.value / 1000),
              durationMin: Math.max(1, Math.round(leg.duration.value / 60)),
              polyline: poly ? decodePolyline(poly) : [{ lat: fromLat, lng: fromLng }, { lat: toLat, lng: toLng }],
            },
          };
        }
      } catch (_) {
        // Fall through to OSRM
      }
    }

    // Free OSRM real road distance & route fallback
    try {
      const osrmUrl = `https://router.project-osrm.org/route/v1/driving/${fromLng},${fromLat};${toLng},${toLat}?overview=full&geometries=geojson`;
      const res = await fetch(osrmUrl, { signal: AbortSignal.timeout(8000) });
      if (res.ok) {
        const data = await res.json();
        const route = data.routes?.[0];
        if (route) {
          const coords = (route.geometry?.coordinates || []).map((c) => ({ lat: c[1], lng: c[0] }));
          return {
            status: 200,
            payload: {
              ok: true,
              provider: 'osrm',
              distanceKm: round2(route.distance / 1000),
              durationMin: Math.max(1, Math.round(route.duration / 60)),
              polyline: coords,
            },
          };
        }
      }
    } catch (_) {
      // Fallback to haversine road estimate
    }

    const straight = haversineKm(fromLat, fromLng, toLat, toLng);
    const roadKm = round2(straight * 1.28);
    return {
      status: 200,
      payload: {
        ok: true,
        provider: 'estimate',
        distanceKm: roadKm,
        durationMin: estimateDurationMin(roadKm),
        polyline: [{ lat: fromLat, lng: fromLng }, { lat: toLat, lng: toLng }],
      },
    };
  }

  return null;
}

module.exports = { handleMapsRoutes, decodePolyline };
