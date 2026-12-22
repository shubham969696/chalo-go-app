'use strict';

const config = require('../config');
const { round2 } = require('./geo');

/**
 * Calculates transparent, itemized ride fare breakdown.
 * Commission & taxes/gateway fees are ALWAYS itemized separately (PDF Section 7).
 */
function calculateRideFare({
  distanceKm,
  detourKm = 0,
  vehicleType = 'car',
  seats = 1,
  rules = config.fare.ride,
  commissionRate = config.fare.commissionRate,
  gstRate = config.fare.gstRate,
  gatewayFeeRate = config.fare.paymentGatewayFeeRate,
  fareVersion = config.fare.version,
}) {
  const perKm = rules.perKmByVehicle[vehicleType] ?? rules.perKmByVehicle.car;
  const baseFare = round2(rules.baseFare);
  const distanceCharge = round2(Math.max(0, distanceKm) * perKm);
  const detourCharge = round2(Math.max(0, detourKm) * rules.perDetourKm);
  const seatCount = Math.max(1, Math.min(8, Number(seats) || 1));

  // Shared ride seat factor: each additional seat adds 80% of base+distance
  const perSeatSubtotal = Math.min(
    rules.maxFare,
    Math.max(rules.minFare, round2(baseFare + distanceCharge + detourCharge))
  );
  const subtotal = round2(
    seatCount === 1
      ? perSeatSubtotal
      : perSeatSubtotal * (1 + (seatCount - 1) * 0.85)
  );

  // Example blueprint split: total customer payment ₹200 -> commission ₹20 (10%) -> provider ₹180
  const commissionAmount = round2(subtotal * commissionRate);
  const taxAmount = round2(commissionAmount * gstRate);
  const gatewayFee = round2(subtotal * gatewayFeeRate);
  const totalAmount = round2(subtotal + taxAmount + gatewayFee);
  const providerEarning = round2(subtotal - commissionAmount);

  return {
    serviceType: 'ride',
    fareVersion,
    currency: 'INR',
    vehicleType,
    seats: seatCount,
    distanceKm: round2(distanceKm),
    detourKm: round2(detourKm),
    baseFare,
    distanceCharge,
    detourCharge,
    subtotal,
    commissionRate,
    commissionAmount,
    gstRate,
    taxAmount,
    gatewayFeeRate,
    gatewayFee,
    totalAmount,
    providerEarning,
    disclaimer: 'उदाहरण / पायलट गणना — अंतिम व्यावसायिक दर नहीं। (Pilot estimate only.)',
  };
}

/**
 * Calculates transparent, itemized parcel delivery fare breakdown (PDF Section 6 & 7).
 */
function calculateParcelFare({
  distanceKm,
  detourKm = 0,
  size = 'small',
  weightKg = 1,
  isFragile = false,
  rules = config.fare.parcel,
  commissionRate = config.fare.commissionRate,
  gstRate = config.fare.gstRate,
  gatewayFeeRate = config.fare.paymentGatewayFeeRate,
  fareVersion = config.fare.version,
}) {
  const baseFare = round2(rules.baseFare);
  const distanceCharge = round2(Math.max(0, distanceKm) * rules.perKm);
  const detourCharge = round2(Math.max(0, detourKm) * rules.perDetourKm);
  const sizeCharge = round2(rules.sizeAddon[size] ?? 0);
  const weightCharge = round2(Math.max(0, Number(weightKg) - 1) * rules.perKgRate);
  const fragileCharge = isFragile ? round2(rules.fragileAddon) : 0;

  const rawSubtotal = round2(
    baseFare + distanceCharge + detourCharge + sizeCharge + weightCharge + fragileCharge
  );
  const subtotal = Math.min(rules.maxFare, Math.max(rules.minFare, rawSubtotal));

  const commissionAmount = round2(subtotal * commissionRate);
  const taxAmount = round2(commissionAmount * gstRate);
  const gatewayFee = round2(subtotal * gatewayFeeRate);
  const totalAmount = round2(subtotal + taxAmount + gatewayFee);
  const providerEarning = round2(subtotal - commissionAmount);

  return {
    serviceType: 'parcel',
    fareVersion,
    currency: 'INR',
    size,
    weightKg: round2(Number(weightKg) || 1),
    isFragile: Boolean(isFragile),
    distanceKm: round2(distanceKm),
    detourKm: round2(detourKm),
    baseFare,
    distanceCharge,
    detourCharge,
    sizeCharge,
    weightCharge,
    fragileCharge,
    subtotal,
    commissionRate,
    commissionAmount,
    gstRate,
    taxAmount,
    gatewayFeeRate,
    gatewayFee,
    totalAmount,
    providerEarning,
    disclaimer: 'उदाहरण / पायलट गणना — अंतिम व्यावसायिक दर नहीं। (Pilot estimate only.)',
  };
}

module.exports = {
  calculateRideFare,
  calculateParcelFare,
};
