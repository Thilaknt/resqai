const express = require('express');
const router = express.Router();
const crypto = require('crypto');
const geminiService = require('../services/geminiService');
const notificationOrchestrator = require('../services/notificationOrchestrator');
const fcmPushService = require('../services/fcmPushService');
const { rateLimiter, requireAuthorization, validateIncidentInput } = require('../middleware/securityMiddleware');

function computeIncidentNotifStatus(record) {
  const incId = record.incidentId;
  const jobs = fcmPushService.getIncidentJobs(incId) || [];
  if (jobs.some(j => j.status === 'DELIVERED')) return 'DELIVERED';
  if (jobs.some(j => j.status === 'PROVIDER_ACCEPTED')) return 'PROVIDER_ACCEPTED';
  const smsStatus = record.channels?.sms?.status;
  if (smsStatus === 'DELIVERED') return 'DELIVERED';
  if (smsStatus === 'PROVIDER_ACCEPTED') return 'PROVIDER_ACCEPTED';
  if (jobs.some(j => j.status === 'QUEUED' || j.status === 'SENDING')) return 'QUEUED';
  if (jobs.some(j => j.status === 'NO_RECIPIENTS') || record.channels?.fcmAdmin?.status === 'NO_RECIPIENTS') {
    return 'NO_RECIPIENTS';
  }
  return 'UNKNOWN';
}

function formatNormalizedIncident(rec) {
  const details = rec.incidentDetails || {};
  const loc = rec.incidentLocation || {};
  const triage = rec.triage || {};
  const aiRaw = rec.aiAnalysis ? {
    ...rec.aiAnalysis,
    requiredResources: Array.from(new Set([
      ...(rec.aiAnalysis.requiredResources || []),
      ...(triage.requiredServices || [])
    ]))
  } : (triage.requiredServices ? {
    summary: triage.triageRationale || 'Automated emergency triage complete.',
    incidentType: details.incidentType || triage.incidentType || 'GENERAL',
    severity: details.severity || triage.severity || 'P2_HIGH',
    requiredResources: triage.requiredServices || [],
  } : null);

  return {
    id: rec.incidentId,
    publicIncidentId: rec.publicIncidentId || rec.incidentId,
    clientIncidentId: rec.clientIncidentId || rec.incidentId,
    title: details.title || 'Emergency Incident',
    description: details.description || '',
    incidentType: details.incidentType || triage.incidentType || 'GENERAL',
    severity: details.severity || triage.severity || 'P2_HIGH',
    status: rec.lifecycleState || 'NOTIFIED',
    dispatchStatus: rec.assignment?.status || rec.lifecycleState || 'NOTIFIED',
    source: details.source || 'CITIZEN',
    locationName: loc.locationName || 'Location Unavailable',
    latitude: loc.latitude != null ? loc.latitude : null,
    longitude: loc.longitude != null ? loc.longitude : null,
    locationAccuracy: loc.accuracy != null ? loc.accuracy : null,
    locationAcquiredAt: loc.acquiredAt || null,
    hasLocation: loc.isLocationAvailable !== false && loc.latitude != null && loc.longitude != null && !(loc.latitude === 0 && loc.longitude === 0),
    injuriesCount: details.injuriesCount || 0,
    trappedPeopleCount: details.trappedPeopleCount || 0,
    estimatedPeopleAffected: details.estimatedPeopleAffected || 0,
    hazards: details.hazards || [],
    reportedByUserId: details.reportedByUserId || null,
    reporterName: details.reporterName || 'Citizen',
    reportedAt: details.reportedAt || rec.dispatchedAt || new Date().toISOString(),
    updatedAt: rec.updatedAt || rec.dispatchedAt || null,
    aiAnalysis: aiRaw,
    aiAnalysisStatus: rec.aiAnalysisStatus || (rec.aiAnalysis ? 'COMPLETED' : 'PENDING'),
    isOfflineQueued: false,
    deliveryChannel: 'ONLINE_PUSH_SMS',
    notificationDeliveryStatus: computeIncidentNotifStatus(rec),
    requiredServices: triage.requiredServices || [],
    officialServices: rec.officialServices || [],
    assignment: rec.assignment || null,
    channels: rec.channels || null,
    lifecycleHistory: rec.lifecycleHistory || [],
    communityResponders: rec.communityResponders || {}
  };
}

/**
 * ResQ AI Incident Routes — Authoritative Backend Persistence & Multi-Channel Routing
 * Bridges mobile citizen reporting, offline synchronization, and command dispatch.
 */

// Generate deterministic or unique canonical server incident ID
function generateServerIncidentId() {
  const now = new Date();
  const year = now.getFullYear();
  const month = String(now.getMonth() + 1).padStart(2, '0');
  const day = String(now.getDate()).padStart(2, '0');
  const nonce = crypto.randomBytes(3).toString('hex').toUpperCase();
  return `INC-${year}${month}${day}-${nonce}`;
}

// POST /api/incidents — Primary Incident Submission Endpoint
router.post('/', rateLimiter({ windowMs: 60000, max: 60, endpointName: 'INCIDENT_SUBMISSION' }), validateIncidentInput, async (req, res) => {
  try {
    const rawData = req.body;
    
    // Normalize client incident ID
    const clientIncidentId = String(
      rawData.client_incident_id ||
      rawData.clientIncidentId ||
      rawData.id ||
      `client_${Date.now()}_${Math.floor(Math.random() * 10000)}`
    ).trim();

    // Idempotency check: If this clientIncidentId already exists in orchestrator ledger, return it immediately
    const existing = notificationOrchestrator.getIncidentStatus(clientIncidentId);
    if (existing) {
      console.log(`ℹ️ Idempotent incident submission detected for clientIncidentId=${clientIncidentId}. Returning existing ledger record.`);
      return res.status(200).json({
        ...formatNormalizedIncident(existing),
        status: existing.lifecycleState || 'NOTIFIED',
        dispatchStatus: existing.assignment?.status || existing.lifecycleState || 'AWAITING_DISPATCH',
        distribution: existing,
        orchestratorStatus: existing,
        isIdempotentDuplicate: true
      });
    }

    // Generate canonical server incident ID
    const serverIncidentId = generateServerIncidentId();
    const publicIncidentId = serverIncidentId;

    const lat = rawData.latitude != null && rawData.latitude !== '' ? parseFloat(rawData.latitude) : null;
    const lng = rawData.longitude != null && rawData.longitude !== '' ? parseFloat(rawData.longitude) : null;
    const accuracy = rawData.location_accuracy != null
      ? parseFloat(rawData.location_accuracy)
      : (rawData.locationAccuracy != null ? parseFloat(rawData.locationAccuracy) : null);

    const incidentPayload = {
      id: serverIncidentId,
      serverIncidentId,
      clientIncidentId,
      publicIncidentId,
      title: rawData.title ? String(rawData.title).trim() : `Emergency: ${rawData.incident_type || rawData.incidentType || 'GENERAL'}`,
      description: rawData.description ? String(rawData.description).trim() : (rawData.message ? String(rawData.message).trim() : 'Citizen reported emergency.'),
      incidentType: String(rawData.incident_type || rawData.incidentType || rawData.type || 'GENERAL').toUpperCase(),
      severity: String(rawData.severity || 'P2_HIGH').toUpperCase(),
      source: rawData.source || 'CITIZEN',
      locationName: rawData.location_name || rawData.locationName || 'Location Unavailable',
      latitude: lat != null && !isNaN(lat) ? lat : null,
      longitude: lng != null && !isNaN(lng) ? lng : null,
      locationAccuracy: accuracy != null && !isNaN(accuracy) ? accuracy : null,
      locationAcquiredAt: rawData.location_acquired_at || rawData.locationAcquiredAt || null,
      injuriesCount: rawData.injuries_count != null ? parseInt(rawData.injuries_count, 10) : (rawData.injuriesCount != null ? parseInt(rawData.injuriesCount, 10) : 0),
      trappedPeopleCount: rawData.trapped_people_count != null ? parseInt(rawData.trapped_people_count, 10) : (rawData.trappedPeopleCount != null ? parseInt(rawData.trappedPeopleCount, 10) : 0),
      estimatedPeopleAffected: rawData.estimated_people_affected != null ? parseInt(rawData.estimated_people_affected, 10) : (rawData.estimatedPeopleAffected != null ? parseInt(rawData.estimatedPeopleAffected, 10) : 0),
      hazards: Array.isArray(rawData.hazards) ? rawData.hazards : [],
      reportedByUserId: rawData.reported_by_user_id || rawData.reportedByUserId || null,
      reporterName: rawData.reporter_name || rawData.reporterName || 'Citizen',
      reportedAt: rawData.reported_at || rawData.reportedAt || new Date().toISOString()
    };

    // Run AI Situational Analysis & Triage
    let aiAssessment = null;
    try {
      aiAssessment = await geminiService.analyzeEmergencyIncident(incidentPayload);
    } catch (aiErr) {
      console.warn('⚠️ Gemini AI analysis fallback:', aiErr.message);
      aiAssessment = geminiService.deterministicTriage(incidentPayload, aiErr.message);
    }

    // Distribute via Notification Orchestrator (reuse aiAssessment to avoid double AI roundtrip)
    const distributionResult = await notificationOrchestrator.distributeIncident({
      incident: incidentPayload,
      contactPhone: rawData.contactPhone || rawData.contact_phone || null,
      dispatchPolicy: rawData.dispatchPolicy || {},
      precomputedAiAnalysis: aiAssessment
    });

    // Format response conforming to IncidentReportModel
    const responsePayload = {
      ...formatNormalizedIncident(distributionResult),
      status: distributionResult.lifecycleState || 'NOTIFIED',
      dispatchStatus: distributionResult.assignment?.status || 'UNASSIGNED',
      distribution: distributionResult,
      orchestratorStatus: distributionResult
    };

    console.log(`✅ Incident persisted & dispatched: id=${serverIncidentId}, client=${clientIncidentId}, type=${incidentPayload.incidentType}`);
    return res.status(201).json(responsePayload);
  } catch (error) {
    console.error('❌ POST /api/incidents error:', error);
    return res.status(500).json({ error: error.message });
  }
});

// GET /api/incidents — Retrieve All Consolidated Incidents
router.get('/', (req, res) => {
  try {
    const rawIncidents = notificationOrchestrator.getAllIncidents();
    const normalized = rawIncidents.map(formatNormalizedIncident);

    return res.status(200).json({
      count: normalized.length,
      items: normalized,
      incidents: normalized
    });
  } catch (error) {
    return res.status(500).json({ error: error.message });
  }
});

// GET /api/incidents/:id — Retrieve Single Incident Status
router.get('/:id', (req, res) => {
  try {
    const { id } = req.params;
    const record = notificationOrchestrator.getIncidentStatus(id);
    if (!record) {
      return res.status(404).json({ error: `Incident ${id} not found` });
    }
    return res.status(200).json({
      ...formatNormalizedIncident(record),
      incidentId: record.incidentId,
      ...record
    });
  } catch (error) {
    return res.status(500).json({ error: error.message });
  }
});

// PATCH /api/incidents/:id — Update Incident Details or Lifecycle Status
router.patch('/:id', requireAuthorization(), async (req, res) => {
  try {
    const { id } = req.params;
    const updates = req.body;
    const record = notificationOrchestrator.getIncidentStatus(id);
    if (!record) {
      return res.status(404).json({ error: `Incident ${id} not found` });
    }

    if (updates.status) {
      notificationOrchestrator.updateLifecycleState(record.incidentId, String(updates.status).toUpperCase(), {
        actor: req.user?.sub || 'ADMIN',
        notes: updates.notes || 'Updated via incident API'
      });
    }
    if (updates.description) record.incidentDetails.description = updates.description;
    if (updates.severity) record.incidentDetails.severity = updates.severity;
    if (updates.injuriesCount != null) record.incidentDetails.injuriesCount = updates.injuriesCount;
    if (updates.trappedPeopleCount != null) record.incidentDetails.trappedPeopleCount = updates.trappedPeopleCount;
    if (updates.estimatedPeopleAffected != null) record.incidentDetails.estimatedPeopleAffected = updates.estimatedPeopleAffected;
    if (Array.isArray(updates.hazards)) record.incidentDetails.hazards = updates.hazards;
    if (updates.additionalNotes) record.incidentDetails.additionalNotes = updates.additionalNotes;

    record.updatedAt = new Date().toISOString();
    notificationOrchestrator._saveLedger();

    return res.status(200).json({ success: true, record: formatNormalizedIncident(record) });
  } catch (error) {
    const status = error.statusCode || 500;
    return res.status(status).json({ error: error.message });
  }
});

module.exports = router;
