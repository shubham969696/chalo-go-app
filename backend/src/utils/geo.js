'use strict';

const config = require('../config');

const EARTH_RADIUS_KM = 6371;

function toRad(deg) {
  return (deg * Math.PI) / 180;
}

/**
 * Great-circle Haversine distance in kilometers.
 */
function haversineKm(lat1, lng1, lat2, lng2) {
  const dLat = toRad(lat2 - lat1);
  const dLng = toRad(lng2 - lng1);
  const a =
    Math.sin(dLat / 2) * Math.sin(dLat / 2) +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) *
    Math.sin(dLng / 2) * Math.sin(dLng / 2);
  const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
  return EARTH_RADIUS_KM * c;
}

/**
 * Estimates road distance using configurable road tortuosity factor.
 */
function estimateRoadDistanceKm(lat1, lng1, lat2, lng2) {
  const straight = haversineKm(lat1, lng1, lat2, lng2);
  return round2(straight * config.matching.roadFactor);
}

function estimateDurationMin(distanceKm) {
  return Math.max(5, Math.round((distanceKm / config.matching.avgSpeedKmh) * 60));
}

function round2(n) {
  return Math.round(n * 100) / 100;
}

/**
 * Projects point P onto segment A->B in local equirectangular km coordinates.
 * Returns { t (0..1 clamped along segment), distanceKm (perpendicular/clamped), closestLat, closestLng }.
 */
function projectPointToSegment(pLat, pLng, aLat, aLng, bLat, bLng) {
  const cosLat = Math.cos(toRad((aLat + bLat) / 2));
  const kx = 111.32 * cosLat;
  const ky = 110.574;

  const ax = 0;
  const ay = 0;
  const bx = (bLng - aLng) * kx;
  const by = (bLat - aLat) * ky;
  const px = (pLng - aLng) * kx;
  const py = (pLat - aLat) * ky;

  const abLenSq = bx * bx + by * by;
  let t = 0;
  if (abLenSq > 0) {
    t = Math.max(0, Math.min(1, ((px - ax) * bx + (py - ay) * by) / abLenSq));
  }

  const closestLat = aLat + t * (bLat - aLat);
  const closestLng = aLng + t * (bLng - aLng);
  const distanceKm = haversineKm(pLat, pLng, closestLat, closestLng);

  return { t, distanceKm: round2(distanceKm), closestLat, closestLng };
}

/**
 * Builds ordered route polyline points: origin -> stops -> destination.
 */
function buildRoutePoints(ride, stops = []) {
  const ordered = [...stops].sort((a, b) => a.stop_order - b.stop_order);
  return [
    { lat: ride.origin_lat, lng: ride.origin_lng, name: ride.origin_name },
    ...ordered.map((s) => ({ lat: s.lat, lng: s.lng, name: s.stop_name })),
    { lat: ride.dest_lat, lng: ride.dest_lng, name: ride.dest_name },
  ];
}

/**
 * Projects a point onto a multi-segment polyline, returning best segment distance
 * and normalized progress (0.0 at origin -> 1.0 at destination).
 */
function projectPointToPolyline(pLat, pLng, points) {
  let best = null;
  let totalLen = 0;
  const segLengths = [];

  for (let i = 0; i < points.length - 1; i++) {
    const len = haversineKm(points[i].lat, points[i].lng, points[i + 1].lat, points[i + 1].lng);
    segLengths.push(len);
    totalLen += len;
  }

  let accum = 0;
  for (let i = 0; i < points.length - 1; i++) {
    const proj = projectPointToSegment(
      pLat, pLng,
      points[i].lat, points[i].lng,
      points[i + 1].lat, points[i + 1].lng
    );
    const progress = totalLen > 0 ? (accum + proj.t * segLengths[i]) / totalLen : 0;
    const candidate = {
      segmentIndex: i,
      distanceKm: proj.distanceKm,
      progress: round2(progress),
      closestLat: proj.closestLat,
      closestLng: proj.closestLng,
    };
    if (!best || candidate.distanceKm < best.distanceKm) {
      best = candidate;
    }
    accum += segLengths[i];
  }
  return best;
}

/**
 * Evaluates whether a rider's pickup->drop (or parcel pickup->drop) matches a driver's ride route.
 * Checks:
 *  1. Direction along route (pickup progress < drop progress)
 *  2. Pickup proximity to route corridor (road estimate)
 *  3. Drop proximity to route corridor (road estimate)
 *  4. Total extra detour distance & time
 *  5. Time window difference (optional for parcel)
 */
function evaluateRouteMatch({
  ride,
  stops = [],
  pickupLat,
  pickupLng,
  dropLat,
  dropLng,
  desiredTime = null,
  driverRating = 5.0,
  limits = config.matching,
}) {
  const points = buildRoutePoints(ride, stops);
  const pickupProj = projectPointToPolyline(pickupLat, pickupLng, points);
  const dropProj = projectPointToPolyline(dropLat, dropLng, points);

  if (!pickupProj || !dropProj) {
    return { matched: false, reason: 'invalid_route' };
  }

  // Must move forward along the driver's route (not backwards)
  if (pickupProj.progress >= dropProj.progress + 0.02) {
    return { matched: false, reason: 'opposite_direction' };
  }

  const pickupDetourKm = round2(pickupProj.distanceKm * limits.roadFactor);
  const dropDetourKm = round2(dropProj.distanceKm * limits.roadFactor);

  if (pickupDetourKm > limits.maxPickupRadiusKm) {
    return { matched: false, reason: 'pickup_too_far', pickupDetourKm };
  }
  if (dropDetourKm > limits.maxDropRadiusKm) {
    return { matched: false, reason: 'drop_too_far', dropDetourKm };
  }

  // Total extra detour approximated as pick+drop round-trip off corridor (capped nicely)
  const totalDetourKm = round2((pickupProj.distanceKm + dropProj.distanceKm) * limits.roadFactor * 1.35);
  if (totalDetourKm > limits.maxTotalDetourKm) {
    return { matched: false, reason: 'detour_limit_exceeded', totalDetourKm };
  }

  const detourMin = Math.round((totalDetourKm / limits.avgSpeedKmh) * 60);
  const segmentDistanceKm = estimateRoadDistanceKm(pickupLat, pickupLng, dropLat, dropLng);

  let timeDiffMin = 0;
  if (desiredTime) {
    const rideTs = Date.parse(ride.departure_time);
    const reqTs = Date.parse(desiredTime);
    if (!Number.isNaN(rideTs) && !Number.isNaN(reqTs)) {
      timeDiffMin = Math.round(Math.abs(rideTs - reqTs) / 60000);
      if (timeDiffMin > limits.maxTimeDiffMinutes) {
        return { matched: false, reason: 'time_window_mismatch', timeDiffMin };
      }
    }
  }

  // Match score out of 100 (route alignment 45, detour 25, time 20, rating 10)
  const alignmentRatio = Math.max(0, Math.min(1, dropProj.progress - pickupProj.progress));
  const routeScore = 45 * (0.4 + 0.6 * alignmentRatio);
  const detourScore = 25 * Math.max(0, 1 - totalDetourKm / limits.maxTotalDetourKm);
  const timeScore = desiredTime
    ? 20 * Math.max(0, 1 - timeDiffMin / limits.maxTimeDiffMinutes)
    : 18;
  const ratingScore = 10 * (Math.min(5, Math.max(1, driverRating)) / 5);

  const score = round2(routeScore + detourScore + timeScore + ratingScore);

  return {
    matched: true,
    matchScore: score,
    pickupDetourKm,
    dropDetourKm,
    totalDetourKm,
    detourMin,
    timeDiffMin,
    segmentDistanceKm,
    pickupProgress: pickupProj.progress,
    dropProgress: dropProj.progress,
  };
}

module.exports = {
  haversineKm,
  estimateRoadDistanceKm,
  estimateDurationMin,
  projectPointToSegment,
  projectPointToPolyline,
  buildRoutePoints,
  evaluateRouteMatch,
  round2,
};
