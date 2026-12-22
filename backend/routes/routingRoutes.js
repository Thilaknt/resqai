const express = require('express');
const router = express.Router();
const routingService = require('../services/routingService');

/**
 * Verified Road Routing & Telemetry Routes — Phase 6.0
 */

// GET /api/routing/status — Inspect Routing Provider Readiness
router.get('/status', (req, res) => {
  return res.status(200).json({
    provider: routingService.providerName,
    enabled: routingService.isEnabled,
    baseUrl: routingService.baseUrl,
    timeoutMs: routingService.timeoutMs,
    status: routingService.isEnabled ? 'READY' : 'ROUTING_NOT_CONFIGURED'
  });
});

// POST /api/routing/route — Calculate Verified Road Route
router.post('/route', async (req, res) => {
  try {
    const { startLat, startLng, destLat, destLng, serviceType } = req.body;

    if (startLat == null || startLng == null || destLat == null || destLng == null) {
      return res.status(400).json({
        status: 'LOCATION_UNAVAILABLE',
        error: 'startLat, startLng, destLat, and destLng are all required numbers'
      });
    }

    const sLat = parseFloat(startLat);
    const sLng = parseFloat(startLng);
    const dLat = parseFloat(destLat);
    const dLng = parseFloat(destLng);

    // Calculate straight-line Haversine
    const straightLineKm = routingService.calculateHaversineKm(sLat, sLng, dLat, dLng);

    // Calculate verified road route
    const roadRoute = await routingService.calculateRoadRoute({
      startLat: sLat,
      startLng: sLng,
      destLat: dLat,
      destLng: dLng
    });

    return res.status(200).json({
      serviceType: serviceType || 'GENERAL',
      startCoordinates: { latitude: sLat, longitude: sLng },
      destCoordinates: { latitude: dLat, longitude: dLng },
      straightLineDistance: {
        distanceKm: straightLineKm,
        formatted: straightLineKm != null ? `${straightLineKm} km (Straight-line)` : 'LOCATION_UNAVAILABLE',
        measurement: 'STRAIGHT_LINE_HAVERSINE'
      },
      roadRoute
    });
  } catch (error) {
    return res.status(500).json({
      status: 'ROUTING_UNAVAILABLE',
      error: error.message
    });
  }
});

// POST /api/routing/stations — Calculate Multi-Station Emergency Routes
router.post('/stations', async (req, res) => {
  try {
    const { incidentLat, incidentLng } = req.body;

    const lat = incidentLat != null ? parseFloat(incidentLat) : null;
    const lng = incidentLng != null ? parseFloat(incidentLng) : null;

    const stationRoutes = await routingService.calculateAllStationRoutes(lat, lng);

    return res.status(200).json({
      incidentCoordinates: { latitude: lat, longitude: lng },
      stationsCount: stationRoutes.length,
      stations: stationRoutes
    });
  } catch (error) {
    return res.status(500).json({
      status: 'ROUTING_UNAVAILABLE',
      error: error.message
    });
  }
});

module.exports = router;
