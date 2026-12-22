const axios = require('axios');
const recipientRegistry = require('../config/recipientRegistry');

/**
 * Verified Road Routing Service — Phase 6.0
 * 
 * Provides verified road distance, estimated travel time (ETA), and route geometry
 * via OpenStreetMap / OSRM engine.
 * 
 * Architectural Rules:
 * 1. Never invent or mock routes or ETAs when the routing provider is unreachable.
 * 2. Clearly report status: 'OK', 'ROUTING_NOT_CONFIGURED', 'ROUTING_UNAVAILABLE', or 'LOCATION_UNAVAILABLE'.
 * 3. Always preserve straight-line Haversine distance as an independent, clearly labelled measurement.
 * 4. Calculate routes separately for each station/responder unit using their authorized coordinates.
 * 5. Uses a fast timeout (4000ms) with graceful fallback so dispatch is never blocked.
 */
class RoutingService {
  constructor() {
    this.baseUrl = process.env.OSRM_ROUTING_URL || 'https://router.project-osrm.org';
    this.isEnabled = process.env.ROUTING_ENABLED !== 'false';
    this.providerName = 'OSRM_DRIVING';
    this.timeoutMs = parseInt(process.env.ROUTING_TIMEOUT_MS || '4000', 10);
  }

  /**
   * Calculate Haversine straight-line distance in kilometers
   */
  calculateHaversineKm(lat1, lon1, lat2, lon2) {
    if (lat1 == null || lon1 == null || lat2 == null || lon2 == null) return null;
    if ((lat1 === 0 && lon1 === 0) || (lat2 === 0 && lon2 === 0)) return null;
    if (isNaN(lat1) || isNaN(lon1) || isNaN(lat2) || isNaN(lon2)) return null;
    const toRad = deg => (deg * Math.PI) / 180;
    const R = 6371; // Earth radius in km

    const dLat = toRad(lat2 - lat1);
    const dLon = toRad(lon2 - lon1);
    const a =
      Math.sin(dLat / 2) * Math.sin(dLat / 2) +
      Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLon / 2) * Math.sin(dLon / 2);
    const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
    return parseFloat((R * c).toFixed(2));
  }

  /**
   * Calculate verified road route between two geographical coordinates
   * @param {Object} params
   * @param {number} params.startLat
   * @param {number} params.startLng
   * @param {number} params.destLat
   * @param {number} params.destLng
   * @returns {Promise<Object>} RoadRouteResult
   */
  async calculateRoadRoute({ startLat, startLng, destLat, destLng }) {
    const calculatedAt = new Date().toISOString();

    // 1. Check coordinates presence and validity
    if (
      startLat == null || startLng == null || destLat == null || destLng == null ||
      (startLat === 0 && startLng === 0) || (destLat === 0 && destLng === 0) ||
      isNaN(startLat) || isNaN(startLng) || isNaN(destLat) || isNaN(destLng) ||
      startLat < -90 || startLat > 90 || destLat < -90 || destLat > 90 ||
      startLng < -180 || startLng > 180 || destLng < -180 || destLng > 180
    ) {
      return {
        status: 'LOCATION_UNAVAILABLE',
        roadDistanceKm: null,
        durationMinutes: null,
        formattedEta: 'LOCATION_UNAVAILABLE',
        geometry: null,
        provider: this.providerName,
        calculatedAt,
        error: 'One or both coordinates are missing, out of geographical bounds, or zero-initialized (0,0)'
      };
    }

    // 1b. On-scene check: identical coordinates (unit already at destination)
    if (startLat === destLat && startLng === destLng) {
      return {
        status: 'OK',
        roadDistanceKm: 0.0,
        durationMinutes: 0.0,
        formattedEta: 'On Scene (0.0 km)',
        geometry: { type: 'Point', coordinates: [startLng, startLat] },
        provider: this.providerName,
        calculatedAt,
        error: null
      };
    }

    // 2. Check if routing provider is configured/enabled
    if (!this.isEnabled) {
      return {
        status: 'ROUTING_NOT_CONFIGURED',
        roadDistanceKm: null,
        durationMinutes: null,
        formattedEta: 'ROUTING_NOT_CONFIGURED',
        geometry: null,
        provider: this.providerName,
        calculatedAt,
        error: 'Road routing engine is disabled by configuration (ROUTING_ENABLED=false)'
      };
    }

    // 3. Query OSRM routing endpoint: format is lon,lat;lon,lat
    try {
      const url = `${this.baseUrl}/route/v1/driving/${startLng},${startLat};${destLng},${destLat}?overview=simplified&geometries=geojson`;

      const response = await axios.get(url, {
        timeout: this.timeoutMs,
        headers: {
          'User-Agent': 'ResQ-AI-Emergency-Routing/1.0 (https://resq.ai)'
        }
      });

      if (response.data && response.data.code === 'Ok' && response.data.routes && response.data.routes.length > 0) {
        const primaryRoute = response.data.routes[0];
        const roadDistanceKm = parseFloat((primaryRoute.distance / 1000).toFixed(2));
        const durationMinutes = parseFloat((primaryRoute.duration / 60).toFixed(1));
        const roundedMinutes = Math.max(1, Math.round(durationMinutes));

        return {
          status: 'OK',
          roadDistanceKm,
          durationMinutes,
          formattedEta: `${roundedMinutes} min${roundedMinutes > 1 ? 's' : ''} (${roadDistanceKm} km road)`,
          geometry: primaryRoute.geometry || null,
          provider: this.providerName,
          calculatedAt,
          error: null
        };
      } else {
        return {
          status: 'ROUTING_UNAVAILABLE',
          roadDistanceKm: null,
          durationMinutes: null,
          formattedEta: 'ROUTING_UNAVAILABLE',
          geometry: null,
          provider: this.providerName,
          calculatedAt,
          error: response.data ? `OSRM error code: ${response.data.code}` : 'No route returned by provider'
        };
      }
    } catch (err) {
      const isTimeout = err.code === 'ECONNABORTED' || err.message.includes('timeout');
      return {
        status: 'ROUTING_UNAVAILABLE',
        roadDistanceKm: null,
        durationMinutes: null,
        formattedEta: 'ROUTING_UNAVAILABLE',
        geometry: null,
        provider: this.providerName,
        calculatedAt,
        error: isTimeout ? 'Routing provider timed out (> 4000ms)' : `Routing provider error: ${err.message}`
      };
    }
  }

  /**
   * Calculate verified routes for all registered emergency service stations to an incident
   * @param {number} incidentLat
   * @param {number} incidentLng
   * @returns {Promise<Array<Object>>} Stations with straight-line and verified road metrics
   */
  async calculateAllStationRoutes(incidentLat, incidentLng) {
    const stations = recipientRegistry.getAllStations();
    const lat = incidentLat != null ? parseFloat(incidentLat) : null;
    const lng = incidentLng != null ? parseFloat(incidentLng) : null;

    const results = await Promise.all(
      stations.map(async station => {
        // 1. Calculate straight-line Haversine distance
        const straightLineKm = this.calculateHaversineKm(
          station.latitude,
          station.longitude,
          lat,
          lng
        );

        // 2. Calculate verified road route
        let roadRoute;
        if (lat != null && lng != null && lat !== 0 && lng !== 0) {
          roadRoute = await this.calculateRoadRoute({
            startLat: station.latitude,
            startLng: station.longitude,
            destLat: lat,
            destLng: lng
          });
        } else {
          roadRoute = {
            status: 'LOCATION_UNAVAILABLE',
            roadDistanceKm: null,
            durationMinutes: null,
            formattedEta: 'LOCATION_UNAVAILABLE',
            geometry: null,
            provider: this.providerName,
            calculatedAt: new Date().toISOString(),
            error: 'Incident location coordinates unavailable'
          };
        }

        return {
          agencyId: station.agencyId,
          agencyName: station.agencyName,
          serviceType: station.serviceType,
          stationCoordinates: {
            latitude: station.latitude,
            longitude: station.longitude
          },
          straightLineDistance: {
            distanceKm: straightLineKm,
            formatted: straightLineKm != null ? `${straightLineKm} km (Straight-line)` : 'LOCATION_UNAVAILABLE',
            measurement: straightLineKm != null ? 'STRAIGHT_LINE_HAVERSINE' : 'UNAVAILABLE'
          },
          roadRoute,
          contactPhoneMasked: recipientRegistry.maskPhone(station.contactPhone)
        };
      })
    );

    return results;
  }
}

module.exports = new RoutingService();
