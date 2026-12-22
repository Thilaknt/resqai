const fs = require('fs');
const path = require('path');
const fcmPushService = require('./fcmPushService');
const fast2smsService = require('./fast2smsService');
const whatsappService = require('./whatsappService');
const recipientRegistry = require('../config/recipientRegistry');
const emergencyGuidanceService = require('./emergencyGuidanceService');
const routingService = require('./routingService');
const geminiService = require('./geminiService');

/**
 * Centralized Notification Orchestrator — Phase 5.8 / 6.4 Hardened
 * 
 * Automatically orchestrates emergency report distribution across:
 * 1. FCM Push Notifications (Admins, Eligible Responders, Emergency Service Agencies)
 * 2. Cellular / Provider SMS (Fast2SMS)
 * 3. WhatsApp Business Messaging (Meta Cloud API / Webhook integration)
 * 4. Deterministic Incident Triage & Emergency Service Mapping
 * 5. Incident Escalation & Safety Guidance Integration
 * 6. Persistent incident lifecycle surviving server restarts (`backend/data/orchestrator_ledger.json`)
 * 7. Concurrency-safe atomic state transitions and terminal-state protection
 */
class NotificationOrchestrator {
  constructor() {
    // Data persistence configuration
    this.dataPath = process.env.DATA_DIR ? path.resolve(process.env.DATA_DIR) : path.join(__dirname, '../data');
    this.ledgerFilePath = path.join(this.dataPath, 'orchestrator_ledger.json');
    this.responderStateFilePath = path.join(this.dataPath, 'responder_state.json');

    // Multi-channel status ledger: incidentId -> MultiChannelRecord
    this.orchestratorLedger = new Map();

    // Acknowledgement & Escalation Tracking: incidentId -> AckRecord
    this.acknowledgmentLedger = new Map();

    // Tracked ordinary responder runtime state (availability, last updated)
    this.responderStates = new Map();

    // Default escalation threshold in milliseconds (default: 60 seconds for tests/dev)
    this.escalationThresholdMs = parseInt(process.env.ESCALATION_THRESHOLD_MS || '60000', 10);

    this._loadLedger();
    this._loadResponderStates();
  }

  _loadResponderStates() {
    try {
      if (fs.existsSync(this.responderStateFilePath)) {
        const parsed = JSON.parse(fs.readFileSync(this.responderStateFilePath, 'utf8'));
        if (parsed && typeof parsed === 'object') {
          for (const [k, v] of Object.entries(parsed)) {
            this.responderStates.set(k, v);
          }
        }
      }
    } catch (err) {
      console.warn('⚠️ Could not load responder states:', err.message);
    }
  }

  _saveResponderStates() {
    try {
      if (!fs.existsSync(this.dataPath)) {
        fs.mkdirSync(this.dataPath, { recursive: true });
      }
      const obj = {};
      for (const [k, v] of this.responderStates.entries()) {
        obj[k] = v;
      }
      const tempPath = `${this.responderStateFilePath}.${Date.now()}.tmp`;
      fs.writeFileSync(tempPath, JSON.stringify(obj, null, 2), 'utf8');
      try {
        fs.renameSync(tempPath, this.responderStateFilePath);
      } catch (_) {
        fs.copyFileSync(tempPath, this.responderStateFilePath);
        try { fs.unlinkSync(tempPath); } catch (_) {}
      }
    } catch (err) {
      console.warn('⚠️ Could not save responder states:', err.message);
    }
  }

  _isAuthorizedOrdinaryResponderId(responderId) {
    if (!responderId) return false;
    const norm = String(responderId).trim();
    return norm === '96239d80-0c6a-4644-be4e-fcd384be0138' ||
      norm === 'RESP-001' ||
      norm.includes('7760589665');
  }

  _compactRoute(route) {
    if (!route || typeof route !== 'object') return null;
    return {
      status: route.status || 'ROUTING_UNAVAILABLE',
      roadDistanceKm: route.roadDistanceKm ?? null,
      durationMinutes: route.durationMinutes ?? null,
      formattedEta: route.formattedEta || 'ROUTING_UNAVAILABLE',
      provider: route.provider || null,
      calculatedAt: route.calculatedAt || null,
      error: route.error || null
    };
  }

  /**
   * Persist explicit availability for a responder without fabricating fake statuses
   */
  updateResponderAvailability(responderId, availability) {
    if (!responderId) throw new Error('responderId is required');
    const canonicalKey = this._isAuthorizedOrdinaryResponderId(responderId)
      ? '96239d80-0c6a-4644-be4e-fcd384be0138'
      : String(responderId);
    const normalized = String(availability || 'AVAILABLE').toUpperCase();
    const prev = this.responderStates.get(canonicalKey) || {};
    const state = {
      ...prev,
      responderId: canonicalKey,
      availability: normalized,
      updatedAt: new Date().toISOString()
    };
    this.responderStates.set(canonicalKey, state);
    this._saveResponderStates();

    // Mirror availability on matching registered FCM devices if present
    for (const d of fcmPushService.deviceRegistry.values()) {
      if (d.role === 'RESPONDER' && (d.userId === responderId || this._isAuthorizedOrdinaryResponderId(d.userId) || String(d.phone || '').includes('7760589665'))) {
        d.availability = normalized;
        d.updatedAt = new Date().toISOString();
      }
    }
    fcmPushService._savePersistedData();
    return state;
  }

  getResponderAvailability(responderId) {
    const canonicalKey = this._isAuthorizedOrdinaryResponderId(responderId)
      ? '96239d80-0c6a-4644-be4e-fcd384be0138'
      : String(responderId || '');
    const state = this.responderStates.get(canonicalKey);
    if (state && state.availability) return state.availability;
    for (const d of fcmPushService.deviceRegistry.values()) {
      if (d.role === 'RESPONDER' && (d.userId === responderId || this._isAuthorizedOrdinaryResponderId(d.userId) || String(d.phone || '').includes('7760589665'))) {
        return d.availability || 'AVAILABLE';
      }
    }
    return 'AVAILABLE';
  }

  _loadLedger() {
    try {
      if (fs.existsSync(this.ledgerFilePath)) {
        const raw = fs.readFileSync(this.ledgerFilePath, 'utf8');
        const parsed = JSON.parse(raw);
        if (typeof parsed === 'object') {
          for (const [key, record] of Object.entries(parsed)) {
            this.orchestratorLedger.set(key, record);
          }
          console.log(`📂 Loaded ${this.orchestratorLedger.size} orchestrator incident record(s) from persistent storage.`);
        }
      }
    } catch (err) {
      console.warn('⚠️ Could not load persisted orchestrator ledger:', err.message);
    }
  }

  _saveLedger() {
    try {
      if (!fs.existsSync(this.dataPath)) {
        fs.mkdirSync(this.dataPath, { recursive: true });
      }
      const ledgerObj = {};
      for (const [key, record] of this.orchestratorLedger.entries()) {
        ledgerObj[key] = record;
      }
      // Atomic write pattern: write to temporary file then rename with fallback for Windows locking
      const tempPath = `${this.ledgerFilePath}.${Date.now()}.tmp`;
      fs.writeFileSync(tempPath, JSON.stringify(ledgerObj, null, 2), 'utf8');
      try {
        fs.renameSync(tempPath, this.ledgerFilePath);
      } catch (renameErr) {
        fs.copyFileSync(tempPath, this.ledgerFilePath);
        try { fs.unlinkSync(tempPath); } catch (_) {}
      }
    } catch (err) {
      console.warn('⚠️ Could not persist orchestrator ledger:', err.message);
    }
  }

  /**
   * Triage incident to determine required emergency services and capabilities
   */
  triageIncident(incident) {
    const rawType = String(incident.incidentType || 'GENERAL').toUpperCase();
    const rawSeverity = String(incident.severity || 'P2_HIGH').toUpperCase();
    const desc = String(incident.description || '').toUpperCase();
    const trappedCount = parseInt(incident.trappedPeopleCount || 0, 10);
    const injuriesCount = parseInt(incident.injuriesCount || 0, 10);

    const requiredServices = new Set();
    const requiredCapabilities = new Set();
    let urgency = 'MODERATE';
    const rationaleParts = [];

    // Rule 1: FIRE
    if (rawType.includes('FIRE') || desc.includes('FIRE') || desc.includes('FLAME') || desc.includes('SMOKE')) {
      requiredServices.add('FIRE_RESCUE');
      requiredCapabilities.add('FIRE');
      requiredCapabilities.add('SEARCH_RESCUE');
      rationaleParts.add ? null : null;
      rationaleParts.push('Fire detected: Fire & Rescue service required');
      if (trappedCount > 0 || injuriesCount > 0 || desc.includes('BURN') || desc.includes('CASUALT') || desc.includes('TRAP')) {
        requiredServices.add('MEDICAL');
        requiredCapabilities.add('MEDICAL');
        rationaleParts.push('Casualties/burns/entrapment reported: Medical unit required');
      }
    }

    // Rule 2: MEDICAL
    if (rawType.includes('MEDIC') || rawType.includes('HEALTH') || injuriesCount > 0 || desc.includes('INJUR') || desc.includes('BLEED') || desc.includes('UNCONSCIOUS')) {
      requiredServices.add('MEDICAL');
      requiredCapabilities.add('MEDICAL');
      requiredCapabilities.add('FIRST_AID');
      rationaleParts.push('Medical distress reported: Ambulance & EMS required');
    }

    // Rule 3: ROAD ACCIDENT
    if (rawType.includes('ROAD') || rawType.includes('ACCIDENT') || desc.includes('CRASH') || desc.includes('COLLISION')) {
      requiredServices.add('POLICE');
      requiredServices.add('MEDICAL');
      requiredCapabilities.add('ROAD_ACCIDENT');
      requiredCapabilities.add('TRAFFIC_CONTROL');
      requiredCapabilities.add('MEDICAL');
      rationaleParts.push('Traffic collision: Police and Medical required');
      if (trappedCount > 0 || desc.includes('PINNED') || desc.includes('TRAPPED')) {
        requiredServices.add('FIRE_RESCUE');
        requiredCapabilities.add('SEARCH_RESCUE');
        rationaleParts.push('Victim entrapment: Fire rescue hydraulic extraction required');
      }
    }

    // Rule 4: FLOOD / CYCLONE / STORM
    if (rawType.includes('FLOOD') || rawType.includes('CYCLONE') || rawType.includes('STORM') || desc.includes('WATER') || desc.includes('SUBMERGED')) {
      requiredServices.add('DISASTER_MGMT');
      requiredServices.add('FIRE_RESCUE');
      requiredCapabilities.add('FLOOD');
      requiredCapabilities.add('WATER_RESCUE');
      rationaleParts.push('Flood hazard: Disaster Management and Rescue Boats required');
      if (injuriesCount > 0) {
        requiredServices.add('MEDICAL');
      }
    }

    // Rule 5: COLLAPSE / EARTHQUAKE
    if (rawType.includes('COLLAPSE') || rawType.includes('EARTHQUAKE') || rawType.includes('LANDSLIDE') || desc.includes('RUBBLE') || trappedCount > 0) {
      requiredServices.add('DISASTER_MGMT');
      requiredServices.add('FIRE_RESCUE');
      requiredServices.add('MEDICAL');
      requiredCapabilities.add('SEARCH_RESCUE');
      requiredCapabilities.add('HEAVY_EQUIPMENT');
      rationaleParts.push('Structural collapse: Multi-agency USAR required');
    }

    // Default Fallback
    if (requiredServices.size === 0) {
      requiredServices.add('DISASTER_MGMT');
      requiredServices.add('POLICE');
      requiredCapabilities.add('GENERAL');
      rationaleParts.push('General emergency: Disaster Management and Police alerted');
    }

    // Determine Urgency
    if (rawSeverity === 'P1_CRITICAL' || trappedCount > 0 || injuriesCount > 0 || requiredServices.has('FIRE_RESCUE') && desc.includes('TRAPPED')) {
      urgency = 'CRITICAL';
    } else if (rawSeverity === 'P2_HIGH') {
      urgency = 'HIGH';
    } else if (rawSeverity === 'P4_LOW') {
      urgency = 'LOW';
    }

    return {
      incidentType: rawType,
      urgency,
      severity: rawSeverity,
      requiredServices: Array.from(requiredServices),
      requiredCapabilities: Array.from(requiredCapabilities),
      triageRationale: rationaleParts.join(' | ') || 'Standard operational triage',
      triagedAt: new Date().toISOString()
    };
  }

  /**
   * Calculate station-to-incident operational distances for all emergency services
   */
  calculateStationDistances(incidentLat, incidentLng) {
    const lat = incidentLat != null ? parseFloat(incidentLat) : null;
    const lng = incidentLng != null ? parseFloat(incidentLng) : null;

    const allStations = recipientRegistry.getAllStations();
    return allStations.map(station => {
      let distanceKm = null;
      let calculationMethod = 'UNAVAILABLE';

      if (lat != null && lng != null && lat !== 0.0 && lng !== 0.0 && station.latitude != null && station.longitude != null) {
        distanceKm = fcmPushService.calculateDistanceKm(station.latitude, station.longitude, lat, lng);
        calculationMethod = 'STRAIGHT_LINE_HAVERSINE';
      }

      return {
        agencyId: station.agencyId,
        agencyName: station.agencyName,
        serviceType: station.serviceType,
        stationCoordinates: {
          latitude: station.latitude,
          longitude: station.longitude
        },
        distanceKm,
        calculationMethod,
        roadEtaAvailable: false, // Road route requires OSRM / client routing query
        contactPhoneMasked: recipientRegistry.maskPhone(station.contactPhone)
      };
    });
  }

  /**
   * Distribute emergency incident across all available channels automatically
   * @param {Object} params
   * @param {Object} params.incident - Incident payload
   * @param {string} [params.contactPhone] - Contact phone number
   * @param {Object} [params.dispatchPolicy] - Custom policy flags
   * @returns {Promise<Object>} Comprehensive distribution ledger
   */
  async distributeIncident({ incident, contactPhone = null, dispatchPolicy = {}, precomputedAiAnalysis = null }) {
    if (!incident || (!incident.id && !incident.clientIncidentId)) {
      throw new Error('Valid incident with id or clientIncidentId is required');
    }

    const canonicalId = String(incident.id || incident.clientIncidentId);
    const clientIncId = incident.clientIncidentId ? String(incident.clientIncidentId) : null;

    // Idempotent retry check: Check canonicalId and clientIncidentId across the ledger
    let existingRecord = null;
    if (this.orchestratorLedger.has(canonicalId)) {
      existingRecord = this.orchestratorLedger.get(canonicalId);
    } else if (clientIncId && this.orchestratorLedger.has(clientIncId)) {
      existingRecord = this.orchestratorLedger.get(clientIncId);
    } else if (clientIncId) {
      for (const rec of this.orchestratorLedger.values()) {
        if (rec.clientIncidentId === clientIncId || rec.incidentDetails?.clientIncidentId === clientIncId) {
          existingRecord = rec;
          break;
        }
      }
    }

    if (existingRecord) {
      console.log(`ℹ️ Idempotent incident distribution detected for canonicalId=${canonicalId}, clientIncId=${clientIncId}. Returning existing ledger record.`);
      return { ...existingRecord, isIdempotentDuplicate: true };
    }

    // Trigger AI Situational Analysis only if caller hasn't already run triage
    let aiAssessment = precomputedAiAnalysis;
    if (!aiAssessment) {
      try {
        aiAssessment = await geminiService.analyzeEmergencyIncident(incident);
      } catch (aiErr) {
        console.warn('⚠️ AI analysis fallback:', aiErr.message);
        aiAssessment = geminiService.deterministicTriage(incident, aiErr.message);
      }
    }

    const triage = this.triageIncident(incident);
    if (aiAssessment) {
      // Merge AI required services and capabilities
      if (Array.isArray(aiAssessment.requiredServices) && aiAssessment.requiredServices.length > 0) {
        triage.requiredServices = Array.from(new Set([...triage.requiredServices, ...aiAssessment.requiredServices]));
      }
      if (Array.isArray(aiAssessment.requiredCapabilities) && aiAssessment.requiredCapabilities.length > 0) {
        triage.requiredCapabilities = Array.from(new Set([...triage.requiredCapabilities, ...aiAssessment.requiredCapabilities]));
      }
      if (aiAssessment.severity && (aiAssessment.severity === 'P1_CRITICAL' || triage.urgency === 'CRITICAL')) {
        triage.urgency = 'CRITICAL';
      }
      triage.aiAssessment = aiAssessment;
    }

    // Calculate both straight-line Haversine and verified road routes for emergency stations
    let stationDistances;
    try {
      stationDistances = await routingService.calculateAllStationRoutes(incident.latitude, incident.longitude);
    } catch (routeErr) {
      console.warn('⚠️ Routing calculation error during incident distribution:', routeErr.message);
      stationDistances = this.calculateStationDistances(incident.latitude, incident.longitude);
    }

    // Tag each station with isRecommended matching triage.requiredServices & compact geometry for ledger
    stationDistances = (stationDistances || []).map(st => ({
      ...st,
      roadRoute: this._compactRoute(st.roadRoute),
      isRecommended: triage.requiredServices.includes(st.serviceType)
    }));

    const incLat = incident.latitude != null ? parseFloat(incident.latitude) : null;
    const incLng = incident.longitude != null ? parseFloat(incident.longitude) : null;
    const authRespId = '96239d80-0c6a-4644-be4e-fcd384be0138';
    const currentRespAvailability = this.getResponderAvailability(authRespId);
    const shouldOfferResponder = currentRespAvailability !== 'OFF_DUTY';

    // Initial multi-channel status record with separated lifecycle & assignment states
    const statusRecord = {
      incidentId: canonicalId,
      clientIncidentId: clientIncId,
      publicIncidentId: incident.publicIncidentId || canonicalId,
      incidentLocation: {
        latitude: incLat,
        longitude: incLng,
        locationName: incident.locationName || 'Emergency Sector',
        accuracy: incident.locationAccuracy != null ? parseFloat(incident.locationAccuracy) : null,
        acquiredAt: incident.locationAcquiredAt || null,
        isLocationAvailable: incLat != null && incLng != null && !(incLat === 0 && incLng === 0)
      },
      incidentDetails: {
        title: incident.title || 'Emergency Incident',
        description: incident.description || '',
        incidentType: incident.incidentType || 'GENERAL',
        severity: incident.severity || 'P2_HIGH',
        reportedAt: incident.reportedAt || new Date().toISOString(),
        source: incident.source || 'CITIZEN',
        reporterName: incident.reporterName || 'Citizen',
        reportedByUserId: incident.reportedByUserId || null,
        injuriesCount: incident.injuriesCount || 0,
        trappedPeopleCount: incident.trappedPeopleCount || 0,
        estimatedPeopleAffected: incident.estimatedPeopleAffected || 0,
        hazards: incident.hazards || [],
        clientIncidentId: clientIncId
      },
      triage,
      aiAnalysis: aiAssessment,
      aiAnalysisStatus: aiAssessment ? (aiAssessment.analysisType === 'GEMINI_AI' ? 'COMPLETED' : 'FALLBACK_DETERMINISTIC') : 'FAILED',
      lifecycleState: 'NOTIFIED', // INCIDENT_REPORTED -> TRIAGED -> NOTIFIED -> ACKNOWLEDGED -> ASSIGNED -> EN_ROUTE -> ARRIVED -> RESPONDING -> RESOLVED
      lifecycleHistory: [
        { state: 'INCIDENT_REPORTED', timestamp: incident.reportedAt || new Date().toISOString(), actor: 'CITIZEN' },
        { state: 'TRIAGED', timestamp: triage.triagedAt, actor: 'SYSTEM' },
        { state: 'NOTIFIED', timestamp: new Date().toISOString(), actor: 'SYSTEM' }
      ],
      assignment: {
        status: 'UNASSIGNED', // UNASSIGNED, ASSIGNED, DECLINED, REASSIGNED
        offerStatus: shouldOfferResponder ? 'OFFERED' : 'RESPONDER_OFF_DUTY',
        offeredResponderId: shouldOfferResponder ? authRespId : null,
        offeredAt: shouldOfferResponder ? new Date().toISOString() : null,
        responderStatus: shouldOfferResponder ? 'OFFERED' : 'UNASSIGNED',
        assignedResponderId: null,
        assignedAt: null,
        acceptedAt: null,
        declinedAt: null,
        enRouteAt: null,
        arrivedAt: null,
        respondingAt: null,
        completedAt: null,
        declinedResponders: []
      },
      channels: {
        fcmAdmin: { status: 'QUEUED', recipients: 0 },
        fcmResponders: { status: 'QUEUED', recipients: 0, eligibleResponders: [] },
        fcmAgencies: { status: 'QUEUED', recipients: 0 },
        sms: { status: 'QUEUED', toMasked: null, error: null },
        whatsapp: { status: 'QUEUED', toMasked: null, error: null }
      },
      emergencyStations: stationDistances,
      officialServices: (stationDistances || []).map(st => ({
        agencyId: st.agencyId,
        agencyName: st.agencyName,
        serviceType: st.serviceType,
        isRecommended: st.isRecommended === true,
        requiredRationale: triage.triageRationale,
        distanceKm: st.straightLineDistance ? st.straightLineDistance.distanceKm : (st.distanceKm ?? null),
        roadRoute: this._compactRoute(st.roadRoute),
        dispatchStatus: st.isRecommended ? 'NOTIFIED' : 'STANDBY',
        unitStatus: st.isRecommended ? 'NOTIFIED' : 'STANDBY',
        deployedUnit: null,
        acknowledged: false,
        acknowledgedAt: null
      })),
      communityResponders: {
        status: 'EVALUATED',
        safetyRestriction: 'SAFE_COMMUNITY_ASSISTANCE_PERMITTED',
        isDangerousScene: false,
        allowedTasks: [],
        safetyNotice: '',
        eligibleCount: 0,
        notifiedCount: 0,
        eligibleCommunityResponders: []
      },
      communityAcknowledgment: {
        acknowledgedCount: 0,
        responders: []
      },
      responderAcknowledgment: {
        status: 'AWAITING_ACKNOWLEDGMENT', // AWAITING_ACKNOWLEDGMENT, ACKNOWLEDGED, TIMEOUT_ESCALATED
        acknowledgedBy: null,
        acknowledgedAt: null,
        escalated: false,
        escalatedAt: null
      },
      guidanceTriggered: false,
      guidance: null,
      dispatchedAt: new Date().toISOString(),
      updatedAt: new Date().toISOString()
    };
    this.orchestratorLedger.set(canonicalId, statusRecord);

    // 1. FCM Distribution Engine (Admins, Eligible Responders, Emergency Service Agencies)
    try {
      const fcmDistResult = await fcmPushService.distributeIncident({
        incident: {
          ...incident,
          id: canonicalId,
          urgency: triage.urgency,
          requiredServices: triage.requiredServices,
          requiredCapabilities: triage.requiredCapabilities
        },
        contactPhone,
        dispatchPolicy: {
          ...dispatchPolicy,
          sendSms: false // Handled directly below for accurate multi-channel tracking
        }
      });

      // Calculate recipient-specific distance and road route for EACH eligible responder
      const respondersWithRoutes = await Promise.all(
        (fcmDistResult.eligibleResponders || []).map(async (r) => {
          const rLat = r.latitude != null ? parseFloat(r.latitude) : null;
          const rLng = r.longitude != null ? parseFloat(r.longitude) : null;

          let straightLineKm = null;
          let straightLineFormatted = 'LOCATION_UNAVAILABLE';
          let roadRoute = {
            status: 'LOCATION_UNAVAILABLE',
            roadDistanceKm: null,
            durationMinutes: null,
            formattedEta: 'LOCATION_UNAVAILABLE',
            geometry: null,
            error: 'Recipient or incident coordinates unavailable'
          };

          const hasValidCoords = rLat != null && rLng != null && incLat != null && incLng != null &&
            !(rLat === 0 && rLng === 0) && !(incLat === 0 && incLng === 0) &&
            !isNaN(rLat) && !isNaN(rLng) && !isNaN(incLat) && !isNaN(incLng);

          if (hasValidCoords) {
            straightLineKm = routingService.calculateHaversineKm(rLat, rLng, incLat, incLng);
            straightLineFormatted = straightLineKm != null ? `${straightLineKm} km (Straight-line)` : 'LOCATION_UNAVAILABLE';

            try {
              roadRoute = await routingService.calculateRoadRoute({
                startLat: rLat,
                startLng: rLng,
                destLat: incLat,
                destLng: incLng
              });
            } catch (err) {
              roadRoute = {
                status: 'ROUTING_UNAVAILABLE',
                roadDistanceKm: null,
                durationMinutes: null,
                formattedEta: 'ROUTING_UNAVAILABLE',
                geometry: null,
                error: err.message
              };
            }
          }

          return {
            userId: r.userId,
            name: r.name || r.userId,
            agencyId: r.agencyId || null,
            role: r.role || 'RESPONDER',
            coordinates: {
              latitude: rLat,
              longitude: rLng,
              isAvailable: hasValidCoords
            },
            straightLineDistance: {
              distanceKm: straightLineKm,
              formatted: straightLineFormatted,
              measurement: 'STRAIGHT_LINE_HAVERSINE'
            },
            roadRoute: this._compactRoute(roadRoute),
            distanceKm: straightLineKm, // backwards compatibility
            capabilities: r.capabilities || [],
            availability: r.availability || 'AVAILABLE',
            assignmentStatus: 'UNASSIGNED',
            phoneMasked: recipientRegistry.maskPhone(r.phone)
          };
        })
      );

      // Update FCM channel states truthfully
      statusRecord.channels.fcmAdmin = {
        status: fcmDistResult.summary.adminsNotified > 0 ? 'PROVIDER_ACCEPTED' : 'NO_REGISTERED_DEVICE',
        recipients: fcmDistResult.summary.adminsNotified
      };
      statusRecord.channels.fcmResponders = {
        status: fcmDistResult.summary.respondersNotified > 0
          ? 'PROVIDER_ACCEPTED'
          : (fcmDistResult.summary.respondersIdentified > 0 ? 'NO_REGISTERED_DEVICE' : 'NO_ELIGIBLE_RESPONDERS'),
        recipients: fcmDistResult.summary.respondersNotified,
        eligibleCount: fcmDistResult.summary.respondersIdentified,
        eligibleResponders: respondersWithRoutes
      };
      statusRecord.channels.fcmAgencies = {
        status: fcmDistResult.summary.agenciesNotified > 0 ? 'PROVIDER_ACCEPTED' : 'NO_REGISTERED_DEVICE',
        recipients: fcmDistResult.summary.agenciesNotified
      };

      // Separately evaluate eligible community responders under strict safety policy
      try {
        const communityEval = fcmPushService.identifyEligibleCommunityResponders({ incident, maxRadiusKm: 10 });
        const communityWithRoutes = await Promise.all(
          communityEval.eligible.map(async (c) => {
            const cLat = c.latitude != null ? parseFloat(c.latitude) : null;
            const cLng = c.longitude != null ? parseFloat(c.longitude) : null;
            let straightLineKm = null;
            let roadRoute = { status: 'LOCATION_UNAVAILABLE', formattedEta: 'LOCATION_UNAVAILABLE' };
            if (cLat != null && cLng != null && incLat != null && incLng != null && !(cLat === 0 && cLng === 0) && !(incLat === 0 && incLng === 0)) {
              straightLineKm = routingService.calculateHaversineKm(cLat, cLng, incLat, incLng);
              try {
                roadRoute = await routingService.calculateRoadRoute({ startLat: cLat, startLng: cLng, destLat: incLat, destLng: incLng });
              } catch (_) {}
            }
            return {
              userId: c.userId,
              name: c.name,
              role: 'COMMUNITY_RESPONDER',
              verifiedQualifications: c.verifiedQualifications,
              distanceKm: straightLineKm,
              roadRoute: this._compactRoute(roadRoute),
              coordinates: { latitude: cLat, longitude: cLng },
              safetyRestriction: communityEval.safetyPolicy.safetyRestriction,
              allowedTasks: communityEval.safetyPolicy.allowedTasks
            };
          })
        );

        statusRecord.communityResponders = {
          status: communityWithRoutes.length > 0 ? 'IDENTIFIED' : 'NO_NEARBY_COMMUNITY_RESPONDERS',
          safetyRestriction: communityEval.safetyPolicy.safetyRestriction,
          isDangerousScene: communityEval.safetyPolicy.isDangerousScene,
          allowedTasks: communityEval.safetyPolicy.allowedTasks,
          safetyNotice: communityEval.safetyPolicy.safetyNotice,
          eligibleCount: communityWithRoutes.length,
          notifiedCount: 0,
          eligibleCommunityResponders: communityWithRoutes
        };
      } catch (commErr) {
        console.warn('⚠️ Community responder evaluation error:', commErr.message);
      }
    } catch (fcmErr) {
      console.warn('⚠️ NotificationOrchestrator FCM error:', fcmErr.message);
      statusRecord.channels.fcmAdmin.status = 'FAILED';
      statusRecord.channels.fcmResponders.status = 'FAILED';
    }

    // Resolve target emergency recipient phone for SMS & WhatsApp:
    // 1. Explicit contact phone if provided
    // 2. Or configured responder contact (7760589665)
    // 3. Or environment gateway
    const targetRawPhone = contactPhone || dispatchPolicy.smsRecipientPhone || recipientRegistry.authorizedTestResponderPhone;
    const normalizedTarget = recipientRegistry.normalizePhone(targetRawPhone);
    const maskedTarget = recipientRegistry.maskPhone(normalizedTarget);

    const alertMessage = `ResQ AI Alert: [${triage.urgency}] ${incident.incidentType || 'EMERGENCY'} reported at ${incident.locationName || 'Emergency Sector'}. Ref: ${canonicalId}`;

    // 2. SMS Channel Dispatch (Fast2SMS)
    const shouldSendSms = dispatchPolicy.sendSms !== false; // If offline SMS was attempted locally, sendSms is passed as false
    if (shouldSendSms && normalizedTarget) {
      statusRecord.channels.sms.status = 'SENDING';
      statusRecord.channels.sms.toMasked = maskedTarget;
      try {
        const smsResult = await fast2smsService.dispatchSMS({
          to: normalizedTarget,
          message: alertMessage,
          incidentId: canonicalId,
          idempotencyKey: `sms_${canonicalId}_${normalizedTarget.replace(/[^0-9]/g, '')}`
        });
        statusRecord.channels.sms.status = smsResult.status;
        statusRecord.channels.sms.requestId = smsResult.requestId || null;
        statusRecord.channels.sms.error = smsResult.error || null;
      } catch (smsErr) {
        statusRecord.channels.sms.status = 'FAILED';
        statusRecord.channels.sms.error = smsErr.message;
      }
    } else if (!shouldSendSms) {
      statusRecord.channels.sms.status = 'SKIPPED_ALREADY_DISPATCHED_LOCALLY';
      statusRecord.channels.sms.toMasked = maskedTarget;
    } else {
      statusRecord.channels.sms.status = 'NO_RECIPIENT_NUMBER';
    }

    // 3. WhatsApp Channel Dispatch (Meta Cloud API / Business API)
    const shouldSendWhatsApp = dispatchPolicy.sendWhatsApp !== false;
    if (shouldSendWhatsApp && normalizedTarget) {
      statusRecord.channels.whatsapp.status = 'SENDING';
      statusRecord.channels.whatsapp.toMasked = maskedTarget;
      try {
        const waResult = await whatsappService.dispatchWhatsApp({
          to: normalizedTarget,
          message: alertMessage,
          incidentId: canonicalId,
          idempotencyKey: `wa_${canonicalId}_${normalizedTarget.replace(/[^0-9]/g, '')}`
        });
        statusRecord.channels.whatsapp.status = waResult.status;
        statusRecord.channels.whatsapp.messageId = waResult.messageId || null;
        statusRecord.channels.whatsapp.error = waResult.error || null;
      } catch (waErr) {
        statusRecord.channels.whatsapp.status = 'FAILED';
        statusRecord.channels.whatsapp.error = waErr.message;
      }
    } else {
      statusRecord.channels.whatsapp.status = 'SKIPPED';
    }

    // 4. Check if Emergency Guidance is immediately required (e.g. zero eligible responders)
    if (statusRecord.channels.fcmResponders.eligibleCount === 0) {
      console.log(`ℹ️ Zero eligible responders for incident ${canonicalId}. Triggering immediate emergency safety guidance.`);
      statusRecord.guidanceTriggered = true;
      statusRecord.guidance = emergencyGuidanceService.getGuidanceForIncident(incident);
    }

    statusRecord.updatedAt = new Date().toISOString();
    this._saveLedger();
    return statusRecord;
  }

  /**
   * Responder Acknowledges Incident
   */
  acknowledgeIncident(incidentId, responderId) {
    const record = this.orchestratorLedger.get(String(incidentId));
    if (!record) return null;

    // Terminal state protection: cannot acknowledge already resolved incidents
    if (record.lifecycleState === 'RESOLVED') {
      const err = new Error(`Conflict: Incident ${incidentId} is already in terminal state RESOLVED. Acknowledgment rejected.`);
      err.statusCode = 409;
      err.code = 'INCIDENT_ALREADY_RESOLVED';
      throw err;
    }

    // Idempotent retry: if already acknowledged by the same responder, return existing record
    if (record.responderAcknowledgment.status === 'ACKNOWLEDGED' && record.responderAcknowledgment.acknowledgedBy === responderId) {
      return record;
    }

    record.responderAcknowledgment.status = 'ACKNOWLEDGED';
    record.responderAcknowledgment.acknowledgedBy = responderId;
    record.responderAcknowledgment.acknowledgedAt = new Date().toISOString();
    
    // Only advance lifecycle state to ACKNOWLEDGED if currently in earlier states
    if (record.lifecycleState === 'NOTIFIED' || record.lifecycleState === 'TRIAGED' || record.lifecycleState === 'INCIDENT_REPORTED') {
      record.lifecycleState = 'ACKNOWLEDGED';
    }

    if (!record.lifecycleHistory) record.lifecycleHistory = [];
    record.lifecycleHistory.push({
      state: 'ACKNOWLEDGED',
      timestamp: new Date().toISOString(),
      actor: responderId
    });

    record.updatedAt = new Date().toISOString();
    this._saveLedger();
    return record;
  }

  /**
   * Assign Responder to Incident (explicit assignment; distinct from notification)
   */
  assignResponder(incidentId, responderId) {
    const record = this.orchestratorLedger.get(String(incidentId));
    if (!record) return null;

    // Terminal state protection
    if (record.lifecycleState === 'RESOLVED') {
      const err = new Error(`Conflict: Incident ${incidentId} is already in terminal state RESOLVED. Assignment rejected.`);
      err.statusCode = 409;
      err.code = 'INCIDENT_ALREADY_RESOLVED';
      throw err;
    }

    // Concurrency / Race Condition check: reject conflicting assignment to different responder
    if (record.assignment.status === 'ASSIGNED' && record.assignment.assignedResponderId && record.assignment.assignedResponderId !== responderId) {
      const conflictErr = new Error(`Conflict: Incident ${incidentId} is already assigned to responder ${record.assignment.assignedResponderId}. Concurrent assignment to ${responderId} rejected.`);
      conflictErr.statusCode = 409;
      conflictErr.code = 'INCIDENT_ALREADY_ASSIGNED';
      throw conflictErr;
    }

    // Idempotent retry: if already assigned to the same responder, return existing record
    if (record.assignment.status === 'ASSIGNED' && record.assignment.assignedResponderId === responderId) {
      return record;
    }

    const now = new Date().toISOString();
    record.assignment.status = 'ASSIGNED';
    record.assignment.offerStatus = 'ACCEPTED';
    record.assignment.responderStatus = 'ACCEPTED';
    record.assignment.assignedResponderId = responderId;
    record.assignment.assignedAt = record.assignment.assignedAt || now;
    record.assignment.acceptedAt = now;

    record.responderAcknowledgment.status = 'ACKNOWLEDGED';
    record.responderAcknowledgment.acknowledgedBy = responderId;
    record.responderAcknowledgment.acknowledgedAt = record.responderAcknowledgment.acknowledgedAt || now;

    record.lifecycleState = 'ASSIGNED';
    if (!record.lifecycleHistory) record.lifecycleHistory = [];
    record.lifecycleHistory.push({
      state: 'ASSIGNED',
      timestamp: now,
      actor: responderId,
      notes: 'Responder accepted and claimed assignment'
    });

    if (this._isAuthorizedOrdinaryResponderId(responderId)) {
      this.updateResponderAvailability(responderId, 'BUSY');
    }

    record.updatedAt = now;
    this._saveLedger();
    return record;
  }

  /**
   * Responder Declines Incident (triggers reassignment and admin notification)
   */
  declineIncident(incidentId, responderId, reason = 'Responder unavailable') {
    const record = this.orchestratorLedger.get(String(incidentId));
    if (!record) return null;

    // Terminal state protection
    if (record.lifecycleState === 'RESOLVED') {
      const err = new Error(`Conflict: Incident ${incidentId} is already in terminal state RESOLVED. Decline rejected.`);
      err.statusCode = 409;
      err.code = 'INCIDENT_ALREADY_RESOLVED';
      throw err;
    }

    const now = new Date().toISOString();
    if (!record.assignment.declinedResponders) {
      record.assignment.declinedResponders = [];
    }
    record.assignment.declinedResponders.push({
      responderId,
      reason,
      declinedAt: now
    });
    record.assignment.status = 'DECLINED';
    record.assignment.offerStatus = 'DECLINED';
    record.assignment.responderStatus = 'DECLINED';
    record.assignment.declinedAt = now;
    record.assignment.declineReason = reason;
    record.assignment.assignedResponderId = null;

    // Escalate to admin
    record.responderAcknowledgment.status = 'DECLINED_ESCALATED';
    record.responderAcknowledgment.escalated = true;
    record.responderAcknowledgment.escalatedAt = now;
    record.responderAcknowledgment.escalationReason = `Responder ${responderId} declined: ${reason}`;

    if (!record.lifecycleHistory) record.lifecycleHistory = [];
    record.lifecycleHistory.push({
      state: 'DECLINED',
      timestamp: now,
      actor: responderId,
      notes: reason
    });

    if (this._isAuthorizedOrdinaryResponderId(responderId)) {
      this.updateResponderAvailability(responderId, 'AVAILABLE');
    }

    // Ensure emergency safety guidance is attached
    if (!record.guidance) {
      record.guidanceTriggered = true;
      record.guidance = emergencyGuidanceService.getGuidanceForIncident({
        id: incidentId,
        incidentType: record.triage.incidentType,
        description: record.triage.triageRationale
      });
    }

    record.updatedAt = now;
    this._saveLedger();
    return record;
  }

  /**
   * Update Operational Lifecycle State
   * (e.g. EN_ROUTE -> ARRIVED -> RESPONDING -> RESOLVED)
   */
  updateLifecycleState(incidentId, newState, { actor = 'SYSTEM', notes = null } = {}) {
    const validStates = [
      'INCIDENT_REPORTED', 'TRIAGED', 'NOTIFIED', 'ACKNOWLEDGED',
      'ASSIGNED', 'EN_ROUTE', 'ARRIVED', 'RESPONDING', 'RESOLVED'
    ];
    if (!validStates.includes(newState)) {
      throw new Error(`Invalid lifecycle state: ${newState}. Must be one of: ${validStates.join(', ')}`);
    }

    const record = this.orchestratorLedger.get(String(incidentId));
    if (!record) return null;

    // Terminal state protection: once RESOLVED, cannot transition backward
    if (record.lifecycleState === 'RESOLVED') {
      if (newState === 'RESOLVED') {
        return record; // Idempotent duplicate resolve
      }
      const err = new Error(`Conflict: Incident ${incidentId} is in terminal state RESOLVED and cannot transition to ${newState}.`);
      err.statusCode = 409;
      err.code = 'INCIDENT_ALREADY_RESOLVED';
      throw err;
    }

    // Cross-responder authorization check:
    // If the incident has an assigned responder, an unauthorized responder cannot modify state.
    const assignedResponder = record.assignment?.assignedResponderId;
    const isPrivileged = actor === 'SYSTEM' || actor === 'DISPATCHER' || actor === 'ADMIN' ||
      (typeof actor === 'string' && (actor.startsWith('ADMIN') || actor.startsWith('DISPATCHER') || actor.startsWith('AGY-')));
    if (assignedResponder && actor && !isPrivileged && actor !== assignedResponder) {
      const authErr = new Error(`Unauthorized: Incident is assigned to responder ${assignedResponder}. Responder ${actor} is not authorized to update this incident.`);
      authErr.statusCode = 403;
      authErr.code = 'UNAUTHORIZED_CROSS_RESPONDER_MODIFICATION';
      throw authErr;
    }

    const now = new Date().toISOString();
    record.lifecycleState = newState;
    if (record.assignment && (assignedResponder === actor || isPrivileged)) {
      if (newState === 'EN_ROUTE') {
        record.assignment.responderStatus = 'EN_ROUTE';
        record.assignment.enRouteAt = now;
      } else if (newState === 'ARRIVED') {
        record.assignment.responderStatus = 'ARRIVED';
        record.assignment.arrivedAt = now;
      } else if (newState === 'RESPONDING') {
        record.assignment.responderStatus = 'RESPONDING';
        record.assignment.respondingAt = now;
      } else if (newState === 'RESOLVED') {
        record.assignment.responderStatus = 'RESOLVED';
        record.assignment.completedAt = now;
      }
    }
    if (newState === 'RESOLVED' && assignedResponder && this._isAuthorizedOrdinaryResponderId(assignedResponder)) {
      this.updateResponderAvailability(assignedResponder, 'AVAILABLE');
    }

    if (!record.lifecycleHistory) record.lifecycleHistory = [];
    record.lifecycleHistory.push({
      state: newState,
      timestamp: now,
      actor,
      notes
    });

    record.updatedAt = now;
    this._saveLedger();
    return record;
  }

  /**
   * Escalate Incident (e.g. when acknowledgement timeout expires)
   */
  escalateIncident(incidentId, reason = 'No responder acknowledgment within threshold') {
    const record = this.orchestratorLedger.get(String(incidentId));
    if (!record) return null;

    record.responderAcknowledgment.status = 'TIMEOUT_ESCALATED';
    record.responderAcknowledgment.escalated = true;
    record.responderAcknowledgment.escalatedAt = new Date().toISOString();
    record.responderAcknowledgment.escalationReason = reason;

    // Attach emergency safety guidance on escalation
    if (!record.guidance) {
      record.guidanceTriggered = true;
      record.guidance = emergencyGuidanceService.getGuidanceForIncident({
        id: incidentId,
        incidentType: record.triage.incidentType,
        description: record.triage.triageRationale
      });
    }

    record.updatedAt = new Date().toISOString();
    return record;
  }

  /**
   * Get complete multi-channel status record for an incident by ID or clientIncidentId
   */
  getIncidentStatus(incidentId) {
    if (!incidentId) return null;
    const idStr = String(incidentId);
    if (this.orchestratorLedger.has(idStr)) {
      return this.orchestratorLedger.get(idStr);
    }
    // Flexible search across clientIncidentId and publicIncidentId
    for (const record of this.orchestratorLedger.values()) {
      if (record.incidentId === idStr ||
          record.publicIncidentId === idStr ||
          record.clientIncidentId === idStr ||
          record.incidentDetails?.clientIncidentId === idStr) {
        return record;
      }
    }
    return null;
  }

  /**
   * Alias for getIncidentStatus
   */
  getIncident(incidentId) {
    return this.getIncidentStatus(incidentId);
  }

  /**
   * Get all operational incidents from the orchestrator ledger
   */
  getAllIncidents() {
    return Array.from(this.orchestratorLedger.values()).sort((a, b) => {
      const timeA = new Date(a.dispatchedAt || a.incidentDetails?.reportedAt || 0).getTime();
      const timeB = new Date(b.dispatchedAt || b.incidentDetails?.reportedAt || 0).getTime();
      return timeB - timeA;
    });
  }

  /**
   * Recipient-Specific Incident View (Phase 6.6 Requirement 6 & 7)
   * 
   * Provides:
   * - Administrator: Consolidated incident intelligence across all stations, responders, and channels
   * - Emergency Services / Responders: Recipient-specific distance, ETA, route status, triage recommendation, and safety guidance
   * - Zero route fabrication when routing fails; straight-line clearly labelled
   * - Role-based masking of citizen PII
   */
  async getRecipientSpecificIncidentView(incidentId, options = {}) {
    const record = this.getIncidentStatus(incidentId);
    if (!record) return null;

    const role = String(options.role || 'ADMIN').toUpperCase();
    const recipientId = options.recipientId || null;
    const agencyId = options.agencyId || null;
    let recLat = options.latitude != null ? parseFloat(options.latitude) : null;
    let recLng = options.longitude != null ? parseFloat(options.longitude) : null;

    // 1. If Administrator: Return full consolidated view
    if (role === 'ADMIN' || role === 'DISPATCHER') {
      return {
        viewRole: 'ADMIN',
        incidentId: record.incidentId,
        publicIncidentId: record.publicIncidentId,
        incidentLocation: record.incidentLocation,
        incidentDetails: record.incidentDetails,
        lifecycleState: record.lifecycleState,
        lifecycleHistory: record.lifecycleHistory,
        triage: record.triage,
        aiAnalysis: record.aiAnalysis,
        aiAnalysisStatus: record.aiAnalysisStatus,
        assignment: record.assignment,
        responderAcknowledgment: record.responderAcknowledgment,
        channels: record.channels,
        emergencyStations: record.emergencyStations,
        officialServices: record.officialServices || [],
        communityResponders: record.communityResponders || null,
        communityAcknowledgment: record.communityAcknowledgment || null,
        eligibleResponders: record.channels?.fcmResponders?.eligibleResponders || [],
        guidanceTriggered: record.guidanceTriggered,
        guidance: record.guidance,
        dispatchedAt: record.dispatchedAt,
        updatedAt: record.updatedAt
      };
    }

    // 2. Emergency Service Agency or Field Responder View
    // Resolve coordinates if not provided in options
    if ((recLat == null || recLng == null || (recLat === 0 && recLng === 0)) && recipientId) {
      // Look up from fcmPushService device registry
      const registered = Array.from(fcmPushService.deviceRegistry.values()).find(d => d.userId === recipientId);
      if (registered && registered.latitude && registered.longitude) {
        recLat = parseFloat(registered.latitude);
        recLng = parseFloat(registered.longitude);
      }
    }

    if ((recLat == null || recLng == null || (recLat === 0 && recLng === 0)) && agencyId) {
      // Look up from station registry
      const station = recipientRegistry.getStation(agencyId);
      if (station && station.latitude && station.longitude) {
        recLat = parseFloat(station.latitude);
        recLng = parseFloat(station.longitude);
      }
    }

    // Incident coordinates
    const incLat = record.incidentLocation?.latitude;
    const incLng = record.incidentLocation?.longitude;

    // Calculate recipient-specific distance & road route
    let straightLineKm = null;
    let straightLineFormatted = 'LOCATION_UNAVAILABLE';
    let roadRoute = {
      status: 'LOCATION_UNAVAILABLE',
      roadDistanceKm: null,
      durationMinutes: null,
      formattedEta: 'LOCATION_UNAVAILABLE',
      geometry: null,
      error: 'Recipient or incident coordinates unavailable'
    };

    const hasValidCoords = recLat != null && recLng != null && incLat != null && incLng != null &&
      !(recLat === 0 && recLng === 0) && !(incLat === 0 && incLng === 0) &&
      !isNaN(recLat) && !isNaN(recLng) && !isNaN(incLat) && !isNaN(incLng);

    if (hasValidCoords) {
      straightLineKm = routingService.calculateHaversineKm(recLat, recLng, incLat, incLng);
      straightLineFormatted = straightLineKm != null ? `${straightLineKm} km (Straight-line)` : 'LOCATION_UNAVAILABLE';

      try {
        roadRoute = await routingService.calculateRoadRoute({
          startLat: recLat,
          startLng: recLng,
          destLat: incLat,
          destLng: incLng
        });
      } catch (err) {
        roadRoute = {
          status: 'ROUTING_UNAVAILABLE',
          roadDistanceKm: null,
          durationMinutes: null,
          formattedEta: 'ROUTING_UNAVAILABLE',
          geometry: null,
          error: err.message
        };
      }
    }

    const isAssignedToThisRecipient = record.assignment?.assignedResponderId === recipientId;
    let serviceCategory = null;
    if (agencyId) {
      const station = recipientRegistry.getStation(agencyId);
      if (station) {
        serviceCategory = station.serviceType;
      }
    }
    const isServiceRecommended = record.triage?.requiredServices?.some(s => 
      s === agencyId ||
      s === serviceCategory ||
      (agencyId && (agencyId.includes(s) || s.includes(agencyId.replace('AGY-', '').split('-')[0]))) ||
      (role === s)
    ) || false;

    return {
      viewRole: role,
      recipientId,
      agencyId,
      incidentId: record.incidentId,
      publicIncidentId: record.publicIncidentId,
      incidentLocation: {
        locationName: record.incidentLocation?.locationName || 'Emergency Sector',
        latitude: record.incidentLocation?.latitude,
        longitude: record.incidentLocation?.longitude,
        accuracy: record.incidentLocation?.accuracy
      },
      incidentDetails: {
        title: record.incidentDetails?.title,
        description: record.incidentDetails?.description,
        incidentType: record.incidentDetails?.incidentType,
        severity: record.incidentDetails?.severity,
        reportedAt: record.incidentDetails?.reportedAt
      },
      lifecycleState: record.lifecycleState,
      urgency: record.triage?.urgency || 'HIGH',
      severity: record.triage?.severity || 'P2_HIGH',
      incidentType: record.triage?.incidentType || 'GENERAL',
      isRecommendedForMe: isServiceRecommended,
      triageRationale: record.triage?.triageRationale,
      recipientLocation: {
        latitude: recLat,
        longitude: recLng,
        isAvailable: hasValidCoords
      },
      straightLineDistance: {
        distanceKm: straightLineKm,
        formatted: straightLineFormatted,
        measurement: 'STRAIGHT_LINE_HAVERSINE'
      },
      roadRoute,
      assignment: {
        status: isAssignedToThisRecipient ? 'ASSIGNED_TO_YOU' : (record.assignment?.status || 'UNASSIGNED'),
        assignedResponderId: record.assignment?.assignedResponderId,
        isAssignedToYou: isAssignedToThisRecipient
      },
      acknowledgmentStatus: record.responderAcknowledgment?.status || 'AWAITING_ACKNOWLEDGMENT',
      safetyGuidance: record.guidance,
      dispatchedAt: record.dispatchedAt,
      updatedAt: record.updatedAt
    };
  }

  /**
   * Update live location for a responder during active operations
   * Validates coordinates, freshness, updates device registry and any active assignments.
   */
  updateResponderLocation({ responderId, latitude, longitude, accuracy = null, heading = null, speed = null, isEnRoute = false, timestamp = new Date().toISOString() }) {
    if (!responderId) throw new Error('responderId is required');
    const lat = parseFloat(latitude);
    const lng = parseFloat(longitude);
    if (isNaN(lat) || isNaN(lng) || (lat === 0 && lng === 0) || lat < -90 || lat > 90 || lng < -180 || lng > 180) {
      const err = new Error('Invalid geographic coordinates provided');
      err.statusCode = 400;
      err.code = 'INVALID_COORDINATES';
      throw err;
    }

    // 1. Update in device registry
    fcmPushService.updateDeviceLocation({ userId: responderId, latitude: lat, longitude: lng, accuracy });

    // 2. Update active assignments in orchestrator ledger
    const updatedIncidents = [];
    for (const [incId, record] of this.orchestratorLedger.entries()) {
      if (record.assignment && record.assignment.assignedResponderId === responderId && record.lifecycleState !== 'RESOLVED') {
        if (!record.assignment.responderLiveLocation) {
          record.assignment.responderLiveLocation = {};
        }
        record.assignment.responderLiveLocation = {
          latitude: lat,
          longitude: lng,
          accuracy: accuracy != null ? parseFloat(accuracy) : null,
          heading: heading != null ? parseFloat(heading) : null,
          speed: speed != null ? parseFloat(speed) : null,
          timestamp,
          isStale: false,
          updatedAt: new Date().toISOString()
        };

        // If responder explicitly signaled en route or moving with assignment
        if (isEnRoute && record.lifecycleState === 'ASSIGNED') {
          record.lifecycleState = 'EN_ROUTE';
          if (!record.lifecycleHistory) record.lifecycleHistory = [];
          record.lifecycleHistory.push({
            state: 'EN_ROUTE',
            timestamp: new Date().toISOString(),
            actor: responderId,
            notes: 'Responder initiated travel to incident coordinates'
          });
        }
        record.updatedAt = new Date().toISOString();
        updatedIncidents.push(incId);
      }
    }

    this._saveLedger();
    return {
      success: true,
      responderId,
      coordinates: { latitude: lat, longitude: lng, accuracy },
      timestamp,
      updatedIncidentsCount: updatedIncidents.length,
      updatedIncidents
    };
  }

  /**
   * Community Responder Acknowledges Assistance Task
   * Strictly separate from official emergency service acknowledgment
   */
  acknowledgeCommunityTask(incidentId, communityResponderId, taskType = 'PERIMETER_WARNING') {
    const record = this.getIncidentStatus(incidentId);
    if (!record) return null;

    if (record.lifecycleState === 'RESOLVED') {
      const err = new Error(`Conflict: Incident ${incidentId} is already in terminal state RESOLVED.`);
      err.statusCode = 409;
      err.code = 'INCIDENT_ALREADY_RESOLVED';
      throw err;
    }

    if (!record.communityAcknowledgment) {
      record.communityAcknowledgment = {
        acknowledgedCount: 0,
        responders: []
      };
    }

    const existing = record.communityAcknowledgment.responders.find(r => r.responderId === communityResponderId);
    if (!existing) {
      record.communityAcknowledgment.responders.push({
        responderId: communityResponderId,
        taskType,
        acknowledgedAt: new Date().toISOString(),
        role: 'COMMUNITY_RESPONDER' // Explicitly neutral, non-professional
      });
      record.communityAcknowledgment.acknowledgedCount = record.communityAcknowledgment.responders.length;
    }

    record.updatedAt = new Date().toISOString();
    this._saveLedger();
    return record;
  }

  /**
   * Official Emergency Service Acknowledges / Updates Dispatch Lifecycle
   */
  recordOfficialServiceAcknowledgment(incidentId, agencyId, notes = null, targetStatus = null) {
    const record = this.getIncidentStatus(incidentId);
    if (!record) return null;

    if (record.lifecycleState === 'RESOLVED') {
      const err = new Error(`Conflict: Incident ${incidentId} is already in terminal state RESOLVED.`);
      err.statusCode = 409;
      err.code = 'INCIDENT_ALREADY_RESOLVED';
      throw err;
    }

    const now = new Date().toISOString();
    const resolvedUnitStatus = targetStatus ? String(targetStatus).toUpperCase() : 'ACCEPTED';

    if (Array.isArray(record.officialServices)) {
      const service = record.officialServices.find(s => s.agencyId === agencyId);
      if (service) {
        service.acknowledged = true;
        service.acknowledgedAt = service.acknowledgedAt || now;
        service.dispatchStatus = resolvedUnitStatus === 'ACKNOWLEDGED' ? 'ACKNOWLEDGED' : resolvedUnitStatus;
        service.unitStatus = resolvedUnitStatus;
        service.officialNotes = notes || service.officialNotes || null;
        service.updatedAt = now;
        if (resolvedUnitStatus === 'ACCEPTED' || resolvedUnitStatus === 'EN_ROUTE') {
          service.enRouteAt = service.enRouteAt || (resolvedUnitStatus === 'EN_ROUTE' ? now : null);
        }
        if (resolvedUnitStatus === 'ARRIVED') service.arrivedAt = now;
        if (resolvedUnitStatus === 'RESOLVED') service.completedAt = now;
      }
    }

    if (!record.officialServiceAcknowledgments) {
      record.officialServiceAcknowledgments = [];
    }
    record.officialServiceAcknowledgments.push({
      agencyId,
      status: resolvedUnitStatus,
      acknowledgedAt: now,
      notes
    });

    if (!record.lifecycleHistory) record.lifecycleHistory = [];
    record.lifecycleHistory.push({
      state: `${agencyId}:${resolvedUnitStatus}`,
      timestamp: now,
      actor: agencyId,
      notes
    });

    // Propagate terminal resolution to incident lifecycle if service resolved the incident
    if (resolvedUnitStatus === 'RESOLVED') {
      record.lifecycleState = 'RESOLVED';
      if (record.assignment) {
        record.assignment.completedAt = now;
      }
    } else if ((resolvedUnitStatus === 'ACCEPTED' || resolvedUnitStatus === 'EN_ROUTE') &&
        (record.lifecycleState === 'NOTIFIED' || record.lifecycleState === 'TRIAGED' || record.lifecycleState === 'INCIDENT_REPORTED')) {
      record.lifecycleState = resolvedUnitStatus === 'EN_ROUTE' ? 'EN_ROUTE' : 'ASSIGNED';
    } else if (resolvedUnitStatus === 'ARRIVED' && record.lifecycleState !== 'RESOLVED') {
      record.lifecycleState = 'ARRIVED';
    }

    record.updatedAt = now;
    this._saveLedger();
    return record;
  }

  /**
   * Build Assignment DTO conforming to Flutter AssignmentModel.fromMap()
   * Derived strictly from authoritative orchestratorLedger records (zero mock data).
   */
  _buildResponderAssignmentDto(record) {
    const details = record.incidentDetails || {};
    const loc = record.incidentLocation || {};
    const triage = record.triage || {};
    const assign = record.assignment || {};
    const responderProfile = recipientRegistry.getAuthorizedTestResponder();
    const canonicalRespId = responderProfile.userId;

    const assignedId = assign.assignedResponderId;
    const offeredId = assign.offeredResponderId;

    // Determine effective responder status for AssignmentModel state machine:
    // OFFERED -> ACCEPTED -> EN_ROUTE -> ARRIVED -> RESPONDING -> RESOLVED
    let effectiveStatus = 'OFFERED';
    if (assign.status === 'DECLINED' || assign.offerStatus === 'DECLINED') {
      effectiveStatus = 'DECLINED';
    } else if (record.lifecycleState === 'RESOLVED') {
      effectiveStatus = 'RESOLVED';
    } else if (assignedId) {
      if (assign.responderStatus && assign.responderStatus !== 'OFFERED' && assign.responderStatus !== 'UNASSIGNED') {
        effectiveStatus = assign.responderStatus;
      } else if (record.lifecycleState === 'ASSIGNED') {
        effectiveStatus = 'ACCEPTED';
      } else {
        effectiveStatus = record.lifecycleState || 'ACCEPTED';
      }
    } else {
      effectiveStatus = assign.offerStatus === 'OFFERED' ? 'OFFERED' : 'PENDING';
    }

    // Extract actual calculated distance/route if responder coordinates were registered
    const eligibleList = record.channels?.fcmResponders?.eligibleResponders || [];
    const matchedResp = eligibleList.find(r =>
      r.userId === (assignedId || offeredId) || this._isAuthorizedOrdinaryResponderId(r.userId)
    );
    const liveDevice = Array.from(fcmPushService.deviceRegistry.values()).find(
      d => d.role === 'RESPONDER' && this._isAuthorizedOrdinaryResponderId(d.userId)
    );

    let distKm = 0.0;
    let etaMinutes = 0.0;
    if (matchedResp && matchedResp.distanceKm != null) {
      distKm = matchedResp.distanceKm;
      if (matchedResp.roadRoute && matchedResp.roadRoute.durationMinutes != null) {
        etaMinutes = matchedResp.roadRoute.durationMinutes;
      }
    } else if (liveDevice && liveDevice.latitude && liveDevice.longitude && loc.latitude && loc.longitude) {
      const h = fcmPushService.calculateDistanceKm(liveDevice.latitude, liveDevice.longitude, loc.latitude, loc.longitude);
      if (h != null) distKm = h;
    }

    return {
      id: `ASG-RESP-${record.incidentId}`,
      incident_id: record.incidentId,
      incident_public_id: record.publicIncidentId || record.incidentId,
      agency_id: null,
      agency_name: responderProfile.agencyName,
      responder_id: assignedId || offeredId || canonicalRespId,
      responder_name: responderProfile.name,
      responder_phone: responderProfile.phone,
      assigned_by: 'SYSTEM_ORCHESTRATOR',
      assignment_type: 'COMMUNITY_RESPONDER',
      match_score: distKm > 0 ? Math.max(60, Math.round(100 - distKm * 2)) : 90.0,
      distance_km: distKm,
      estimated_arrival_minutes: etaMinutes,
      status: effectiveStatus,
      notes: assign.assignedResponderId
        ? 'Assigned ordinary responder'
        : 'Incoming emergency alert offered to authorized ordinary responder',
      decline_reason: assign.declineReason || null,
      assigned_at: assign.assignedAt || assign.offeredAt || record.dispatchedAt || new Date().toISOString(),
      accepted_at: assign.acceptedAt || null,
      declined_at: assign.declinedAt || null,
      en_route_at: assign.enRouteAt || null,
      arrived_at: assign.arrivedAt || null,
      responding_at: assign.respondingAt || null,
      completed_at: assign.completedAt || null,
      incident_title: details.title || 'Emergency Incident',
      incident_type: details.incidentType || triage.incidentType || 'GENERAL',
      incident_severity: details.severity || triage.severity || 'P2_HIGH',
      incident_location: loc.locationName || 'Location Unavailable',
      incident_latitude: loc.latitude,
      incident_longitude: loc.longitude,
      incident_description: details.description || '',
      ai_triage_summary: record.aiAnalysis?.summary || null,
      hazard_tags: record.aiAnalysis?.hazards || details.hazards || [],
      required_resources: triage.requiredCapabilities || triage.requiredServices || []
    };
  }

  _buildAgencyAssignmentDto(record, service) {
    const details = record.incidentDetails || {};
    const loc = record.incidentLocation || {};
    const triage = record.triage || {};
    const station = recipientRegistry.getStation(service.agencyId) || {};

    let status = service.unitStatus || service.dispatchStatus || 'NOTIFIED';
    if (status === 'NOTIFIED') status = 'OFFERED';
    if (status === 'ACKNOWLEDGED' || status === 'DISPATCHED') status = 'ACCEPTED';
    if (record.lifecycleState === 'RESOLVED') status = 'RESOLVED';

    return {
      id: `ASG-AGY-${service.agencyId}-${record.incidentId}`,
      incident_id: record.incidentId,
      incident_public_id: record.publicIncidentId || record.incidentId,
      agency_id: service.agencyId,
      agency_name: service.agencyName || station.agencyName || service.agencyId,
      responder_id: null,
      responder_name: service.agencyName || service.agencyId,
      responder_phone: station.contactPhone || null,
      assigned_by: 'SYSTEM_ORCHESTRATOR',
      assignment_type: 'PROFESSIONAL',
      match_score: service.isRecommended ? 98.0 : 75.0,
      distance_km: service.distanceKm ?? 0.0,
      estimated_arrival_minutes: service.roadRoute?.durationMinutes ?? 0.0,
      status,
      notes: service.officialNotes || service.requiredRationale || null,
      assigned_at: service.acknowledgedAt || record.dispatchedAt || new Date().toISOString(),
      accepted_at: service.acknowledgedAt || null,
      en_route_at: service.enRouteAt || null,
      arrived_at: service.arrivedAt || null,
      completed_at: service.completedAt || null,
      incident_title: details.title || 'Emergency Incident',
      incident_type: details.incidentType || triage.incidentType || 'GENERAL',
      incident_severity: details.severity || triage.severity || 'P2_HIGH',
      incident_location: loc.locationName || 'Location Unavailable',
      incident_latitude: loc.latitude,
      incident_longitude: loc.longitude,
      incident_description: details.description || '',
      ai_triage_summary: record.aiAnalysis?.summary || null,
      hazard_tags: record.aiAnalysis?.hazards || details.hazards || [],
      required_resources: triage.requiredCapabilities || triage.requiredServices || []
    };
  }

  /**
   * Retrieve real assignments/offers derived from the orchestrator ledger
   */
  getAssignments({ responderId = null, agencyId = null, incidentId = null, assignmentType = null } = {}) {
    const results = [];
    const records = this.getAllIncidents();

    for (const rec of records) {
      if (incidentId && rec.incidentId !== incidentId && rec.publicIncidentId !== incidentId) {
        continue;
      }

      const assign = rec.assignment || {};
      const hasResponderOfferOrClaim =
        assign.offeredResponderId != null ||
        assign.assignedResponderId != null ||
        (assign.declinedResponders && assign.declinedResponders.length > 0);

      // 1. Responder assignments / offers
      if (!agencyId && (!assignmentType || assignmentType.toUpperCase().includes('COMMUNITY') || assignmentType.toUpperCase() === 'RESPONDER')) {
        if (hasResponderOfferOrClaim) {
          const matchesResponder = !responderId ||
            this._isAuthorizedOrdinaryResponderId(responderId) ||
            assign.assignedResponderId === responderId ||
            assign.offeredResponderId === responderId;
          if (matchesResponder) {
            results.push(this._buildResponderAssignmentDto(rec));
          }
        }
      }

      // 2. Official Emergency Service agency dispatches
      if (!responderId && (!assignmentType || assignmentType.toUpperCase() === 'PROFESSIONAL')) {
        for (const svc of (rec.officialServices || [])) {
          if (agencyId && svc.agencyId !== agencyId) continue;
          // Only include services that were actually notified/recommended or explicitly acknowledged/dispatched
          if (svc.isRecommended || svc.acknowledged || (svc.dispatchStatus && svc.dispatchStatus !== 'STANDBY')) {
            results.push(this._buildAgencyAssignmentDto(rec, svc));
          }
        }
      }
    }

    return results;
  }

  getAssignmentById(assignmentId) {
    if (!assignmentId) return null;
    const all = this.getAssignments({});
    return all.find(a => a.id === assignmentId) || null;
  }

  /**
   * Unified assignment state transition endpoint handler for Responder & Emergency Services
   */
  updateAssignmentStatus({ assignmentId, status, declineReason = null, actorUserId = null, notes = null }) {
    if (!assignmentId || !status) {
      throw new Error('assignmentId and status are required');
    }
    const targetStatus = String(status).toUpperCase();
    const idStr = String(assignmentId);

    // 1. Official agency assignment: ASG-AGY-<AGENCY_ID>-<INCIDENT_ID>
    if (idStr.startsWith('ASG-AGY-')) {
      const rest = idStr.substring('ASG-AGY-'.length);
      const station = recipientRegistry.getAllStations().find(s => rest.startsWith(`${s.agencyId}-`));
      if (!station) return null;
      const incId = rest.substring(station.agencyId.length + 1);
      const updatedRec = this.recordOfficialServiceAcknowledgment(incId, station.agencyId, notes, targetStatus);
      if (!updatedRec) return null;
      const svc = (updatedRec.officialServices || []).find(s => s.agencyId === station.agencyId);
      return svc ? this._buildAgencyAssignmentDto(updatedRec, svc) : null;
    }

    // 2. Responder assignment: ASG-RESP-<INCIDENT_ID> or raw incidentId
    const incId = idStr.startsWith('ASG-RESP-') ? idStr.substring('ASG-RESP-'.length) : idStr;
    const record = this.getIncidentStatus(incId);
    if (!record) return null;

    const responderId = actorUserId || record.assignment?.assignedResponderId || record.assignment?.offeredResponderId || '96239d80-0c6a-4644-be4e-fcd384be0138';

    let updatedRecord;
    if (targetStatus === 'ACCEPTED') {
      updatedRecord = this.assignResponder(record.incidentId, responderId);
    } else if (targetStatus === 'DECLINED') {
      updatedRecord = this.declineIncident(record.incidentId, responderId, declineReason || 'Unit unavailable');
    } else if (['EN_ROUTE', 'ARRIVED', 'RESPONDING', 'RESOLVED', 'COMPLETED'].includes(targetStatus)) {
      const mapped = targetStatus === 'COMPLETED' ? 'RESOLVED' : targetStatus;
      updatedRecord = this.updateLifecycleState(record.incidentId, mapped, { actor: responderId, notes });
    } else {
      const err = new Error(`Unsupported assignment status: ${targetStatus}`);
      err.statusCode = 400;
      throw err;
    }

    return updatedRecord ? this._buildResponderAssignmentDto(updatedRecord) : null;
  }

  /**
   * Candidate responder recommendations from actual tracked entities (no fake data)
   */
  getCandidateRecommendations(incidentId) {
    const record = this.getIncidentStatus(incidentId);
    if (!record) return [];

    const incLat = record.incidentLocation?.latitude;
    const incLng = record.incidentLocation?.longitude;
    const hasIncLoc = incLat != null && incLng != null && !(incLat === 0 && incLng === 0);

    const candidates = [];
    const resp = recipientRegistry.getAuthorizedTestResponder();
    const respAvail = this.getResponderAvailability(resp.userId);
    const liveRespDevice = Array.from(fcmPushService.deviceRegistry.values()).find(
      d => d.role === 'RESPONDER' && this._isAuthorizedOrdinaryResponderId(d.userId)
    );
    const rLat = liveRespDevice?.latitude ?? null;
    const rLng = liveRespDevice?.longitude ?? null;
    let rDist = null;
    if (hasIncLoc && rLat && rLng) {
      rDist = fcmPushService.calculateDistanceKm(rLat, rLng, incLat, incLng);
    }

    candidates.push({
      responder_id: resp.userId,
      name: resp.name,
      role: 'COMMUNITY_RESPONDER',
      phone: resp.phoneMasked,
      availability: respAvail,
      distance_km: rDist,
      score: respAvail === 'AVAILABLE' ? 92 : 40,
      reasons: [
        'Authorized Ordinary Responder (+917760589665)',
        rDist != null ? `Live GPS ${rDist} km away` : 'Availability tracked; GPS awaiting mobile check-in'
      ]
    });

    for (const st of recipientRegistry.getAllStations()) {
      const isRec = record.triage?.requiredServices?.includes(st.serviceType) || false;
      const stDist = hasIncLoc ? fcmPushService.calculateDistanceKm(st.latitude, st.longitude, incLat, incLng) : null;
      candidates.push({
        agency_id: st.agencyId,
        responder_id: null,
        name: st.agencyName,
        role: st.serviceType,
        availability: 'AVAILABLE',
        distance_km: stDist,
        score: isRec ? 98 : 65,
        reasons: [
          isRec ? `Recommended for ${record.triage?.incidentType || 'incident'}` : 'Standby official emergency service',
          stDist != null ? `Station ${stDist} km (straight-line)` : 'Location unavailable'
        ]
      });
    }

    candidates.sort((a, b) => (b.score || 0) - (a.score || 0));
    return candidates;
  }

  /**
   * Configured agencies overview + real active deployment counts from ledger
   */
  getAgenciesOverview() {
    const stations = recipientRegistry.getAllStations();
    const incidents = this.getAllIncidents();
    return stations.map(st => {
      let activeIncidents = 0;
      let resolvedIncidents = 0;
      for (const inc of incidents) {
        const svc = (inc.officialServices || []).find(s => s.agencyId === st.agencyId);
        if (svc && (svc.isRecommended || svc.acknowledged)) {
          if (inc.lifecycleState === 'RESOLVED') resolvedIncidents++;
          else activeIncidents++;
        }
      }
      const onlineDevices = fcmPushService.getRegisteredDevices('EMERGENCY_SERVICE')
        .filter(d => d.agencyId === st.agencyId).length;
      return {
        id: st.agencyId,
        agency_id: st.agencyId,
        name: st.agencyName,
        agency_type: st.serviceType,
        service_type: st.serviceType,
        contact_phone: st.contactPhone,
        operating_region: 'Tiptur Operational Sector',
        latitude: st.latitude,
        longitude: st.longitude,
        capabilities: st.capabilities,
        active_deployments: activeIncidents,
        resolved_incidents: resolvedIncidents,
        online_devices: onlineDevices,
        status: 'VERIFIED'
      };
    });
  }

  /**
   * Single authorized responder overview (no fabricated units or fake availability)
   */
  getRespondersOverview() {
    const resp = recipientRegistry.getAuthorizedTestResponder();
    const availability = this.getResponderAvailability(resp.userId);
    const devices = fcmPushService.getRegisteredDevices('RESPONDER')
      .filter(d => this._isAuthorizedOrdinaryResponderId(d.userId) || String(d.phone || '').includes('7760589665'));
    const activeInc = this.getAllIncidents().find(
      i => i.assignment?.assignedResponderId && this._isAuthorizedOrdinaryResponderId(i.assignment.assignedResponderId) && i.lifecycleState !== 'RESOLVED'
    );
    const liveDev = devices[0] || null;
    return [{
      id: resp.userId,
      user_id: resp.userId,
      name: resp.name,
      role: 'COMMUNITY_RESPONDER',
      phone: resp.phone,
      phone_masked: resp.phoneMasked,
      availability_status: availability,
      online_registered: devices.length > 0,
      latitude: liveDev?.latitude ?? resp.latitude,
      longitude: liveDev?.longitude ?? resp.longitude,
      has_live_gps: Boolean(liveDev && liveDev.latitude && liveDev.longitude),
      active_incident_id: activeInc?.incidentId || null,
      capabilities: resp.capabilities
    }];
  }

  /**
   * Authoritative GIS Overview matching mobile GisOverviewModel.fromMap()
   */
  getGisOverview() {
    const stations = recipientRegistry.getAllStations();
    const resp = this.getRespondersOverview()[0];
    const predictiveIntelligenceService = require('./predictiveIntelligenceService');

    return {
      admin: {
        id: 'admin-hiriyur',
        name: 'Admin Command Center',
        role: 'ADMIN',
        location_name: 'Hiriyur, Karnataka',
        latitude: 13.9454,
        longitude: 76.6186,
        phone: '7892300541'
      },
      reference: {
        name: 'Tiptur, Karnataka',
        latitude: 13.2555,
        longitude: 76.4777
      },
      services: stations.map((st, idx) => ({
        id: st.agencyId,
        registration_id: st.agencyId,
        name: idx === 0 ? 'Emergency Service 1' : 'Emergency Service 2',
        type: st.agencyName,
        contact_phone: st.contactPhone.replace(/^\+91/, ''),
        latitude: st.latitude,
        longitude: st.longitude,
        operating_region: 'Tiptur Operational Sector',
        distance_to_admin_km: fcmPushService.calculateDistanceKm(st.latitude, st.longitude, 13.9454, 76.6186) || 0.0,
        capabilities: st.capabilities
      })),
      responders: [
        {
          id: resp.id,
          name: resp.name,
          role: 'COMMUNITY_RESPONDER',
          designation: 'Community Responder',
          agency_id: null,
          agency_name: 'Community Response Network',
          phone: resp.phone,
          latitude: resp.latitude,
          longitude: resp.longitude,
          operating_radius_km: 5.0,
          availability_status: resp.availability_status,
          distance_to_admin_km: fcmPushService.calculateDistanceKm(resp.latitude, resp.longitude, 13.9454, 76.6186) || 0.0,
          capabilities: resp.capabilities
        }
      ],
      incidents: this.getAllIncidents().map(rec => ({
        id: rec.incidentId,
        public_incident_id: rec.publicIncidentId || rec.incidentId,
        title: rec.incidentDetails?.title || 'Emergency Incident',
        incident_type: rec.incidentDetails?.incidentType || 'GENERAL',
        severity: rec.incidentDetails?.severity || 'P2_HIGH',
        status: rec.lifecycleState || 'NOTIFIED',
        latitude: rec.incidentLocation?.latitude ?? null,
        longitude: rec.incidentLocation?.longitude ?? null,
        location_name: rec.incidentLocation?.locationName || 'Location Unavailable',
        has_location: rec.incidentLocation?.isLocationAvailable !== false &&
          rec.incidentLocation?.latitude != null &&
          rec.incidentLocation?.longitude != null &&
          !(rec.incidentLocation?.latitude === 0 && rec.incidentLocation?.longitude === 0),
        reported_at: rec.incidentDetails?.reportedAt || rec.dispatchedAt || null
      })),
      risk_zones: predictiveIntelligenceService.spatialRiskZones || [],
      shelters: []
    };
  }
}

module.exports = new NotificationOrchestrator();
