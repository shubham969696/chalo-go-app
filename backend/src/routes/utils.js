'use strict';

const { HttpError } = require('../utils/http');

/**
 * Free zero-key India utility APIs (sourced from public-apis/public-apis & verified live):
 *  - Razorpay IFSC API: https://ifsc.razorpay.com/{CODE}
 *  - PostalPinCode API: https://api.postalpincode.in/pincode/{PIN}
 *    with automatic fallback to SearchPinCode: https://searchpincode.in/api/pincode/{PIN}
 */
async function handleUtilsRoutes({ method, pathname }) {
  // GET /api/utils/ifsc/:code
  const ifscMatch = method === 'GET' && pathname.match(/^\/api\/utils\/ifsc\/([^/]+)$/i);
  if (ifscMatch) {
    const code = decodeURIComponent(ifscMatch[1]).trim().toUpperCase();
    if (!/^[A-Z]{4}0[A-Z0-9]{6}$/.test(code)) {
      throw new HttpError(400, 'सही 11-अंकों का IFSC कोड दर्ज करें (जैसे: SBIN0000125)।', 'invalid_ifsc');
    }
    try {
      const res = await fetch(`https://ifsc.razorpay.com/${encodeURIComponent(code)}`, {
        signal: AbortSignal.timeout(8000),
      });
      if (res.status === 404) {
        throw new HttpError(404, 'यह IFSC कोड नहीं मिला। कृपया जाँच कर दोबारा डालें।', 'ifsc_not_found');
      }
      if (!res.ok) {
        throw new HttpError(502, 'IFSC सेवा अभी उपलब्ध नहीं है।', 'ifsc_upstream_error');
      }
      const d = await res.json();
      return {
        status: 200,
        payload: {
          ok: true,
          provider: 'razorpay-ifsc',
          bank: {
            ifsc: d.IFSC || code,
            bankName: d.BANK || '',
            branch: d.BRANCH || '',
            address: d.ADDRESS || '',
            city: d.CITY || '',
            district: d.DISTRICT || '',
            state: d.STATE || '',
            micr: d.MICR || '',
            upi: Boolean(d.UPI),
            imps: Boolean(d.IMPS),
            neft: Boolean(d.NEFT),
            rtgs: Boolean(d.RTGS),
          },
        },
      };
    } catch (err) {
      if (err instanceof HttpError) throw err;
      throw new HttpError(502, 'बैंक जानकारी जाँचने में समय लगा। कृपया पुनः प्रयास करें।', 'ifsc_timeout');
    }
  }

  // GET /api/utils/pincode/:pin
  const pinMatch = method === 'GET' && pathname.match(/^\/api\/utils\/pincode\/([^/]+)$/i);
  if (pinMatch) {
    const pin = decodeURIComponent(pinMatch[1]).trim();
    if (!/^[1-9][0-9]{5}$/.test(pin)) {
      throw new HttpError(400, 'सही 6-अंकों का भारतीय PIN कोड दर्ज करें (जैसे: 226001)।', 'invalid_pincode');
    }

    const providers = [
      { name: 'postalpincode', url: `https://api.postalpincode.in/pincode/${pin}` },
      { name: 'searchpincode', url: `https://searchpincode.in/api/pincode/${pin}` },
    ];

    for (const p of providers) {
      try {
        const res = await fetch(p.url, {
          headers: { 'User-Agent': 'ChaloGoApp/1.0 (https://chalo-go-api.onrender.com)' },
          signal: AbortSignal.timeout(8000),
        });
        if (!res.ok) continue;
        const data = await res.json();
        const entry = Array.isArray(data) ? data[0] : data;
        if (!entry || entry.Status !== 'Success' || !Array.isArray(entry.PostOffice) || !entry.PostOffice.length) {
          if (entry && entry.Status === 'Error') {
            throw new HttpError(404, 'इस PIN कोड का कोई रिकॉर्ड नहीं मिला।', 'pincode_not_found');
          }
          continue;
        }
        const offices = entry.PostOffice.map((o) => ({
          name: o.Name || '',
          branchType: o.BranchType || '',
          deliveryStatus: o.DeliveryStatus || '',
          block: o.Block || '',
          district: o.District || '',
          state: o.State || '',
          pincode: o.Pincode || pin,
        }));
        return {
          status: 200,
          payload: {
            ok: true,
            provider: p.name,
            pincode: pin,
            district: offices[0].district,
            state: offices[0].state,
            offices,
          },
        };
      } catch (err) {
        if (err instanceof HttpError) throw err;
        // Try next provider
      }
    }

    throw new HttpError(502, 'PIN कोड सेवा अभी उपलब्ध नहीं है। कृपया पुनः प्रयास करें।', 'pincode_upstream_error');
  }

  return null;
}

module.exports = { handleUtilsRoutes };
