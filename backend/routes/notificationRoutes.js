const express = require('express');
const router = express.Router();
const fcmPushService = require('../services/fcmPushService');

/**
 * Mobile Push Notification Routes — Phase 5.3
 * Authoritative device registration, stable event identity dispatch, and delivery state tracking.
 */

// GET /api/notifications — Operational Notification Audit Log & Attempt History
router.get('/', (req, res) => {
  try {
    const recipientUserId = req.query.recipient_user_id || req.query.recipientId || null;
    const role = req.query.role || null;
    let jobs = fcmPushService.getAllJobs();
    if (recipientUserId) {
      const targetUpper = String(recipientUserId).toUpperCase();
      jobs = jobs.filter(j =>
        String(j.recipientTarget || '').toUpperCase().includes(targetUpper)
      );
    }
    if (role) {
      const roleUpper = String(role).toUpperCase();
      jobs = jobs.filter(j => String(j.targetRole || '').toUpperCase() === roleUpper);
    }
    jobs.sort((a, b) => new Date(b.updatedAt || b.createdAt || 0) - new Date(a.updatedAt || a.createdAt || 0));
    const items = jobs.map(j => ({
      id: j.jobId,
      event_key: j.eventKey,
      incident_id: j.incidentId,
      notification_type: j.eventType,
      target_role: j.targetRole,
      recipient_target: j.recipientTarget,
      delivery_status: j.status,
      channel: 'FCM_PUSH',
      title: `${j.eventType}: ${j.incidentId}`,
      message: `Target: ${j.recipientTarget} • Status: ${j.status}`,
      attempts: j.attempts,
      recipients_count: j.recipientsCount,
      success_count: j.successCount,
      error: j.error,
      created_at: j.createdAt,
      updated_at: j.updatedAt
    }));
    return res.status(200).json(items);
  } catch (error) {
    return res.status(500).json({ error: error.message });
  }
});

// POST /api/notifications — Record operational notification attempt in ledger
router.post('/', (req, res) => {
  try {
    const { incident_id, recipient_user_id, agency_id, notification_type, title, message, delivery_status } = req.body || {};
    const incId = incident_id || `inc_${Date.now()}`;
    const target = recipient_user_id || agency_id || 'ADMIN';
    const evt = String(notification_type || 'INCIDENT_ASSIGNED').toUpperCase();
    const eventKey = fcmPushService.buildEventKey(incId, evt, target);
    const existing = fcmPushService.getJob(eventKey);
    if (existing) {
      return res.status(200).json(existing);
    }
    const job = {
      jobId: `job_${Date.now()}_${Math.random().toString(36).substring(2, 7)}`,
      eventKey,
      incidentId: incId,
      eventType: evt,
      targetRole: agency_id ? 'EMERGENCY_SERVICE' : 'RESPONDER',
      recipientTarget: target,
      status: delivery_status || 'QUEUED',
      attempts: 1,
      recipientsCount: 1,
      successCount: 0,
      failureCount: 0,
      prunedTokensCount: 0,
      title,
      message,
      createdAt: new Date().toISOString(),
      updatedAt: new Date().toISOString(),
      providerResponse: null,
      error: null
    };
    fcmPushService.jobsLedger.set(eventKey, job);
    fcmPushService._savePersistedData();
    return res.status(201).json(job);
  } catch (error) {
    return res.status(500).json({ error: error.message });
  }
});

// POST /api/notifications/register-device
router.post('/register-device', (req, res) => {
  try {
    const { token, userId, role, agencyId, latitude, longitude, capabilities, availability, phone } = req.body;
    if (!token) {
      return res.status(400).json({ error: 'Device token is required' });
    }

    const registration = fcmPushService.registerDevice({
      token,
      userId,
      role: role || 'CITIZEN',
      agencyId,
      latitude,
      longitude,
      capabilities,
      availability,
      phone
    });

    return res.status(200).json({
      success: true,
      message: 'Device successfully registered for push alerts',
      registration: {
        userId: registration.userId,
        role: registration.role,
        agencyId: registration.agencyId,
        availability: registration.availability,
        latitude: registration.latitude,
        longitude: registration.longitude,
        capabilities: registration.capabilities,
        registeredAt: registration.registeredAt
      }
    });
  } catch (error) {
    return res.status(500).json({ error: error.message });
  }
});

// DELETE /api/notifications/unregister-device
router.delete('/unregister-device', (req, res) => {
  try {
    const { token } = req.body;
    if (!token) {
      return res.status(400).json({ error: 'Device token is required' });
    }

    const removed = fcmPushService.unregisterDevice(token);
    return res.status(200).json({ success: removed });
  } catch (error) {
    return res.status(500).json({ error: error.message });
  }
});

// GET /api/notifications/devices (Diagnostic & Admin inspect)
router.get('/devices', (req, res) => {
  try {
    const { role } = req.query;
    const devices = fcmPushService.getRegisteredDevices(role);

    const safeDevices = devices.map(d => ({
      userId: d.userId,
      role: d.role,
      agencyId: d.agencyId,
      tokenMasked: d.token ? `${d.token.substring(0, 8)}...${d.token.slice(-6)}` : 'none',
      registeredAt: d.registeredAt,
      updatedAt: d.updatedAt
    }));

    return res.status(200).json({
      count: safeDevices.length,
      devices: safeDevices
    });
  } catch (error) {
    return res.status(500).json({ error: error.message });
  }
});

// POST /api/notifications/dispatch-push
router.post('/dispatch-push', async (req, res) => {
  try {
    const { incident, eventType, targetRole, agencyType, responderId, force } = req.body;
    if (!incident || !incident.id) {
      return res.status(400).json({ error: 'Incident payload with id is required' });
    }

    const result = await fcmPushService.sendIncidentPush({
      incident,
      eventType: eventType || 'INCIDENT_CONFIRMED',
      targetRole: targetRole || 'ADMIN',
      agencyType: agencyType || null,
      responderId: responderId || null,
      force: force === true
    });

    return res.status(200).json(result);
  } catch (error) {
    return res.status(500).json({ error: error.message });
  }
});

const notificationOrchestrator = require('../services/notificationOrchestrator');
const recipientRegistry = require('../config/recipientRegistry');
const emergencyGuidanceService = require('../services/emergencyGuidanceService');
const whatsappService = require('../services/whatsappService');
const { rateLimiter, requireAuthorization, validateIncidentInput } = require('../middleware/securityMiddleware');

// POST /api/notifications/distribute — Phase 5.8 Centralized Multi-Channel Distribution
// Automatically coordinates FCM push (Admins, Responders, Agencies), SMS (Fast2SMS), and WhatsApp
router.post('/distribute', rateLimiter({ windowMs: 60000, max: 40, endpointName: 'NOTIFY_DISTRIBUTE' }), requireAuthorization(), validateIncidentInput, async (req, res) => {
  try {
    const { incident, contactPhone, dispatchPolicy } = req.body;
    if (!incident || (!incident.id && !incident.clientIncidentId)) {
      return res.status(400).json({ error: 'Valid incident payload with id or clientIncidentId is required' });
    }

    const distributionResult = await notificationOrchestrator.distributeIncident({
      incident,
      contactPhone,
      dispatchPolicy: dispatchPolicy || {}
    });

    return res.status(200).json(distributionResult);
  } catch (error) {
    return res.status(500).json({ error: error.message });
  }
});

// GET /api/notifications/incidents — Consolidated Orchestrator Ledger Incidents
router.get('/incidents', (req, res) => {
  try {
    const incidents = notificationOrchestrator.getAllIncidents();
    return res.status(200).json({
      count: incidents.length,
      incidents
    });
  } catch (error) {
    return res.status(500).json({ error: error.message });
  }
});

// GET /api/notifications/orchestrator-status/:incidentId — Multi-Channel Status
router.get('/orchestrator-status/:incidentId', (req, res) => {
  try {
    const { incidentId } = req.params;
    const status = notificationOrchestrator.getIncidentStatus(incidentId);
    if (!status) {
      return res.status(404).json({ error: 'Incident multi-channel status record not found' });
    }
    return res.status(200).json(status);
  } catch (error) {
    return res.status(500).json({ error: error.message });
  }
});

// GET /api/notifications/incident-view/:incidentId — Recipient-Specific Operational View (Phase 6.6 Requirement 6 & 7)
router.get('/incident-view/:incidentId', async (req, res) => {
  try {
    const { incidentId } = req.params;
    const role = req.headers['x-user-role'] || req.query.role || 'ADMIN';
    const recipientId = req.headers['x-user-id'] || req.query.recipientId || null;
    const agencyId = req.headers['x-agency-id'] || req.query.agencyId || null;
    const latitude = req.query.lat || req.query.latitude || null;
    const longitude = req.query.lng || req.query.longitude || null;

    const view = await notificationOrchestrator.getRecipientSpecificIncidentView(incidentId, {
      role,
      recipientId,
      agencyId,
      latitude,
      longitude
    });

    if (!view) {
      return res.status(404).json({ error: `Incident ${incidentId} not found` });
    }

    return res.status(200).json(view);
  } catch (error) {
    return res.status(500).json({ error: error.message });
  }
});

// POST /api/notifications/acknowledge — Responder Acknowledges Incident
router.post('/acknowledge', requireAuthorization(), (req, res) => {
  try {
    const { incidentId, responderId } = req.body;
    if (!incidentId || !responderId) {
      return res.status(400).json({ error: 'incidentId and responderId are required' });
    }
    const updated = notificationOrchestrator.acknowledgeIncident(incidentId, responderId);
    if (!updated) {
      return res.status(404).json({ error: `Incident ${incidentId} not found` });
    }
    return res.status(200).json({ success: Boolean(updated), record: updated });
  } catch (error) {
    const status = error.statusCode || 500;
    return res.status(status).json({ error: error.message });
  }
});

// POST /api/notifications/escalate — Escalate unacknowledged or delayed incident
router.post('/escalate', requireAuthorization(), (req, res) => {
  try {
    const { incidentId, reason } = req.body;
    if (!incidentId) {
      return res.status(400).json({ error: 'incidentId is required' });
    }
    const updated = notificationOrchestrator.escalateIncident(incidentId, reason);
    if (!updated) {
      return res.status(404).json({ error: `Incident ${incidentId} not found` });
    }
    return res.status(200).json({ success: Boolean(updated), record: updated });
  } catch (error) {
    const status = error.statusCode || 500;
    return res.status(status).json({ error: error.message });
  }
});

// POST /api/notifications/assign — Explicitly Assign Responder
router.post('/assign', requireAuthorization({ roleRequired: 'DISPATCHER' }), (req, res) => {
  try {
    const { incidentId, responderId } = req.body;
    if (!incidentId || !responderId) {
      return res.status(400).json({ error: 'incidentId and responderId are required' });
    }
    const updated = notificationOrchestrator.assignResponder(incidentId, responderId);
    if (!updated) {
      return res.status(404).json({ error: `Incident ${incidentId} not found` });
    }
    return res.status(200).json({ success: Boolean(updated), record: updated });
  } catch (error) {
    const status = error.statusCode || 500;
    return res.status(status).json({ error: error.message });
  }
});

// POST /api/notifications/responders/:responderId/accept — Exclusive responder acceptance
router.post('/responders/:responderId/accept', requireAuthorization(), (req, res) => {
  try {
    const responderId = req.params.responderId;
    const incidentId = req.body.incidentId;
    if (!incidentId || !responderId) {
      return res.status(400).json({ error: 'incidentId and responderId are required' });
    }

    const updated = notificationOrchestrator.assignResponder(incidentId, responderId);
    if (!updated) {
      return res.status(404).json({ error: `Incident ${incidentId} not found` });
    }
    return res.status(200).json({ success: true, record: updated });
  } catch (error) {
    const status = error.statusCode || 500;
    return res.status(status).json({ error: error.message, code: error.code || 'INTERNAL_ERROR' });
  }
});

// POST /api/notifications/responders/:responderId/decline — Responder declines offered incident
router.post('/responders/:responderId/decline', requireAuthorization(), (req, res) => {
  try {
    const responderId = req.params.responderId;
    const incidentId = req.body.incidentId;
    const reason = req.body.reason || 'Responder unavailable';
    if (!incidentId || !responderId) {
      return res.status(400).json({ error: 'incidentId and responderId are required' });
    }

    const updated = notificationOrchestrator.declineIncident(incidentId, responderId, reason);
    if (!updated) {
      return res.status(404).json({ error: `Incident ${incidentId} not found` });
    }
    return res.status(200).json({ success: true, record: updated });
  } catch (error) {
    const status = error.statusCode || 500;
    return res.status(status).json({ error: error.message, code: error.code || 'INTERNAL_ERROR' });
  }
});

// POST /api/notifications/decline — Responder Declines Incident
router.post('/decline', requireAuthorization(), (req, res) => {
  try {
    const { incidentId, responderId, reason } = req.body;
    if (!incidentId || !responderId) {
      return res.status(400).json({ error: 'incidentId and responderId are required' });
    }
    const updated = notificationOrchestrator.declineIncident(incidentId, responderId, reason);
    if (!updated) {
      return res.status(404).json({ error: `Incident ${incidentId} not found` });
    }
    return res.status(200).json({ success: Boolean(updated), record: updated });
  } catch (error) {
    const status = error.statusCode || 500;
    return res.status(status).json({ error: error.message });
  }
});

// Advance Operational Incident Lifecycle State
const handleLifecycleState = (req, res) => {
  try {
    const incidentId = req.params.incidentId || req.body.incidentId;
    const state = req.body.state;
    const actor = req.headers['x-user-id'] || req.body.actor || 'SYSTEM';
    const notes = req.body.notes;

    if (!incidentId || !state) {
      return res.status(400).json({ error: 'incidentId and state are required' });
    }
    const updated = notificationOrchestrator.updateLifecycleState(incidentId, state, { actor, notes });
    if (!updated) {
      return res.status(404).json({ error: `Incident ${incidentId} not found in orchestrator ledger` });
    }
    return res.status(200).json({ success: Boolean(updated), record: updated });
  } catch (error) {
    const status = error.statusCode || 500;
    return res.status(status).json({ error: error.message, code: error.code || 'INTERNAL_ERROR' });
  }
};

router.post('/lifecycle-state', requireAuthorization(), handleLifecycleState);
router.post('/:incidentId/lifecycle-state', requireAuthorization(), handleLifecycleState);

// GET /api/notifications/emergency-guidance/:incidentType — Curated Life Safety Advice
router.get('/emergency-guidance/:incidentType', (req, res) => {
  try {
    const { incidentType } = req.params;
    const guidance = emergencyGuidanceService.getGuidanceForIncident({ incidentType });
    return res.status(200).json(guidance);
  } catch (error) {
    return res.status(500).json({ error: error.message });
  }
});

// GET /api/notifications/stations — Emergency Service Stations & Base Coordinates
router.get('/stations', (req, res) => {
  try {
    const stations = recipientRegistry.getAllStations();
    return res.status(200).json({ count: stations.length, stations });
  } catch (error) {
    return res.status(500).json({ error: error.message });
  }
});

// GET /api/notifications/authorized-test-responder — Test Contact Profile (7760589665)
router.get('/authorized-test-responder', (req, res) => {
  try {
    const responder = recipientRegistry.getAuthorizedTestResponder();
    return res.status(200).json(responder);
  } catch (error) {
    return res.status(500).json({ error: error.message });
  }
});

// GET /api/notifications/incident-jobs/:incidentId — Check all notification states for an incident
router.get('/incident-jobs/:incidentId', (req, res) => {
  try {
    const { incidentId } = req.params;
    const jobs = fcmPushService.getIncidentJobs(incidentId);
    return res.status(200).json({ incidentId, count: jobs.length, jobs });
  } catch (error) {
    return res.status(500).json({ error: error.message });
  }
});

// GET /api/notifications/job-status/:eventKey
router.get('/job-status/:eventKey', (req, res) => {
  try {
    const { eventKey } = req.params;
    const job = fcmPushService.getJob(decodeURIComponent(eventKey));
    if (!job) {
      return res.status(404).json({ error: 'Notification job not found' });
    }
    return res.status(200).json(job);
  } catch (error) {
    return res.status(500).json({ error: error.message });
  }
});

// GET /api/notifications/jobs
router.get('/jobs', (req, res) => {
  try {
    const jobs = fcmPushService.getAllJobs();
    return res.status(200).json({ count: jobs.length, jobs });
  } catch (error) {
    return res.status(500).json({ error: error.message });
  }
});

// POST /api/notifications/receipt
router.post('/receipt', (req, res) => {
  try {
    const { eventKey, clientTimestamp } = req.body;
    if (!eventKey) {
      return res.status(400).json({ error: 'eventKey is required' });
    }

    const success = fcmPushService.recordClientReceipt(eventKey, clientTimestamp);
    return res.status(200).json({ success, eventKey });
  } catch (error) {
    return res.status(500).json({ error: error.message });
  }
});

// GET /api/notifications/whatsapp/config-status — Audit WhatsApp Business API configuration
router.get('/whatsapp/config-status', (req, res) => {
  try {
    const isConfigured = whatsappService.isConfigured();
    const missing = whatsappService.getMissingConfigurations();
    return res.status(200).json({
      configured: isConfigured,
      status: isConfigured ? 'READY' : 'BLOCKED',
      missingConfigurations: missing,
      provider: 'Meta WhatsApp Cloud API (Graph API v19.0)',
      endpoint: whatsappService.phoneNumberId ? `https://graph.facebook.com/v19.0/${whatsappService.phoneNumberId}/messages` : null
    });
  } catch (error) {
    return res.status(500).json({ error: error.message });
  }
});

// GET /api/notifications/whatsapp/webhook — Meta Webhook Subscription Verification
router.get('/whatsapp/webhook', (req, res) => {
  const mode = req.query['hub.mode'];
  const token = req.query['hub.verify_token'];
  const challenge = req.query['hub.challenge'];

  const verifiedChallenge = whatsappService.verifyWebhook(mode, token, challenge);
  if (verifiedChallenge) {
    console.log('✅ WhatsApp Webhook verified successfully by Meta');
    return res.status(200).send(verifiedChallenge);
  } else {
    return res.status(403).json({ error: 'Verification failed: invalid mode or verify_token' });
  }
});

// POST /api/notifications/responders/:responderId/location — Real-time Responder Location Updates
router.post('/responders/:responderId/location', (req, res) => {
  try {
    const { responderId } = req.params;
    const { latitude, longitude, accuracy, heading, speed, isEnRoute, timestamp } = req.body;
    if (latitude == null || longitude == null) {
      return res.status(400).json({ error: 'latitude and longitude are required' });
    }

    const result = notificationOrchestrator.updateResponderLocation({
      responderId,
      latitude,
      longitude,
      accuracy,
      heading,
      speed,
      isEnRoute: isEnRoute === true,
      timestamp: timestamp || new Date().toISOString()
    });

    return res.status(200).json(result);
  } catch (error) {
    const status = error.statusCode || 500;
    return res.status(status).json({ error: error.message });
  }
});

// POST /api/notifications/community-responders/acknowledge — Community Volunteer Task Acknowledgment
router.post('/community-responders/acknowledge', (req, res) => {
  try {
    const { incidentId, communityResponderId, taskType } = req.body;
    if (!incidentId || !communityResponderId) {
      return res.status(400).json({ error: 'incidentId and communityResponderId are required' });
    }

    const updated = notificationOrchestrator.acknowledgeCommunityTask(incidentId, communityResponderId, taskType);
    if (!updated) {
      return res.status(404).json({ error: `Incident ${incidentId} not found` });
    }
    return res.status(200).json({ success: true, communityAcknowledgment: updated.communityAcknowledgment });
  } catch (error) {
    const status = error.statusCode || 500;
    return res.status(status).json({ error: error.message });
  }
});

// POST /api/notifications/agencies/acknowledge — Official Emergency Service Agency Acknowledgment
router.post('/agencies/acknowledge', (req, res) => {
  try {
    const { incidentId, agencyId, notes } = req.body;
    if (!incidentId || !agencyId) {
      return res.status(400).json({ error: 'incidentId and agencyId are required' });
    }

    const updated = notificationOrchestrator.recordOfficialServiceAcknowledgment(incidentId, agencyId, notes);
    if (!updated) {
      return res.status(404).json({ error: `Incident ${incidentId} not found` });
    }
    return res.status(200).json({ success: true, record: updated });
  } catch (error) {
    const status = error.statusCode || 500;
    return res.status(status).json({ error: error.message });
  }
});

// GET /api/notifications/predictive/risk-overview — Predictive Disaster Intelligence Assessment
const predictiveIntelligenceService = require('../services/predictiveIntelligenceService');
router.get('/predictive/risk-overview', async (req, res) => {
  try {
    const lat = req.query.lat || req.query.latitude || 13.2555;
    const lng = req.query.lng || req.query.longitude || 76.4777;
    const assessment = await predictiveIntelligenceService.evaluatePredictiveRisk({
      latitude: parseFloat(lat),
      longitude: parseFloat(lng)
    });
    return res.status(200).json(assessment);
  } catch (error) {
    return res.status(500).json({ error: error.message });
  }
});

// GET /api/notifications/predictive/risk-zones — Spatial Hazard & Risk Zones
router.get('/predictive/risk-zones', (req, res) => {
  try {
    return res.status(200).json({
      success: true,
      zonesCount: predictiveIntelligenceService.spatialRiskZones.length,
      riskZones: predictiveIntelligenceService.spatialRiskZones
    });
  } catch (error) {
    return res.status(500).json({ error: error.message });
  }
});

module.exports = router;

