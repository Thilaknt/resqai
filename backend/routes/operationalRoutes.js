const express = require('express');
const router = express.Router();
const notificationOrchestrator = require('../services/notificationOrchestrator');
const fcmPushService = require('../services/fcmPushService');
const geminiService = require('../services/geminiService');
const { requireAuthorization } = require('../middleware/securityMiddleware');

/**
 * Operational Command, Assignments, Agencies, Matching & GIS Routes
 * Serves the unified Express backend for mobile & web portals across independent internet networks.
 */

// GET /api/assignments — Live assignments/offers derived from authoritative orchestratorLedger
router.get('/assignments', (req, res) => {
  try {
    const { responder_id, agency_id, incident_id, assignment_type } = req.query;
    const list = notificationOrchestrator.getAssignments({
      responderId: responder_id || null,
      agencyId: agency_id || null,
      incidentId: incident_id || null,
      assignmentType: assignment_type || null
    });
    return res.status(200).json(list);
  } catch (error) {
    return res.status(500).json({ error: error.message });
  }
});

// GET /api/assignments/:id — Single assignment detail
router.get('/assignments/:id', (req, res) => {
  try {
    const item = notificationOrchestrator.getAssignmentById(req.params.id);
    if (!item) {
      return res.status(404).json({ error: `Assignment ${req.params.id} not found` });
    }
    return res.status(200).json(item);
  } catch (error) {
    return res.status(500).json({ error: error.message });
  }
});

// POST /api/assignments — Admin or Official Agency creates/claims dispatch
router.post('/assignments', requireAuthorization(), (req, res) => {
  try {
    const { incident_id, incidentId, responder_id, responderId, agency_id, agencyId, notes } = req.body || {};
    const targetIncId = incident_id || incidentId;
    if (!targetIncId) {
      return res.status(400).json({ error: 'incident_id is required' });
    }

    const targetAgency = agency_id || agencyId;
    const targetResponder = responder_id || responderId;

    if (targetAgency && !targetResponder) {
      const updated = notificationOrchestrator.recordOfficialServiceAcknowledgment(
        targetIncId,
        targetAgency,
        notes || 'Official service unit dispatched',
        'ACCEPTED'
      );
      if (!updated) return res.status(404).json({ error: `Incident ${targetIncId} not found` });
      const svc = (updated.officialServices || []).find(s => s.agencyId === targetAgency);
      return res.status(201).json(
        svc
          ? notificationOrchestrator._buildAgencyAssignmentDto(updated, svc)
          : { id: `ASG-AGY-${targetAgency}-${updated.incidentId}`, incident_id: updated.incidentId, status: 'ACCEPTED' }
      );
    }

    const finalRespId = targetResponder || '96239d80-0c6a-4644-be4e-fcd384be0138';
    const updated = notificationOrchestrator.assignResponder(targetIncId, finalRespId);
    if (!updated) return res.status(404).json({ error: `Incident ${targetIncId} not found` });
    return res.status(201).json(notificationOrchestrator._buildResponderAssignmentDto(updated));
  } catch (error) {
    const status = error.statusCode || 500;
    return res.status(status).json({ error: error.message, code: error.code || 'INTERNAL_ERROR' });
  }
});

// Shared handler for PATCH /api/assignments/:id and POST /api/assignments/:id/status
const handleAssignmentStatusUpdate = (req, res) => {
  try {
    const { id } = req.params;
    const { status, decline_reason, declineReason, actor_user_id, actorUserId, notes } = req.body || {};
    if (!status) {
      return res.status(400).json({ error: 'status is required' });
    }

    const actor = actor_user_id || actorUserId || req.user?.responderId || req.user?.sub || null;
    const updated = notificationOrchestrator.updateAssignmentStatus({
      assignmentId: id,
      status,
      declineReason: decline_reason || declineReason || null,
      actorUserId: actor,
      notes: notes || null
    });

    if (!updated) {
      return res.status(404).json({ error: `Assignment ${id} not found` });
    }
    return res.status(200).json(updated);
  } catch (error) {
    const status = error.statusCode || 500;
    return res.status(status).json({ error: error.message, code: error.code || 'INTERNAL_ERROR' });
  }
};

router.patch('/assignments/:id', requireAuthorization(), handleAssignmentStatusUpdate);
router.post('/assignments/:id/status', requireAuthorization(), handleAssignmentStatusUpdate);

// GET /api/agencies — Configured Emergency Services + Real Active Deployment Counts
router.get('/agencies', (req, res) => {
  try {
    return res.status(200).json(notificationOrchestrator.getAgenciesOverview());
  } catch (error) {
    return res.status(500).json({ error: error.message });
  }
});

// GET /api/responders — Registered/Tracked Authorized Ordinary Responder (+917760589665 only)
router.get('/responders', (req, res) => {
  try {
    return res.status(200).json(notificationOrchestrator.getRespondersOverview());
  } catch (error) {
    return res.status(500).json({ error: error.message });
  }
});

// PUT /api/responders/:id/availability — Update Authorized Ordinary Responder Readiness
router.put('/responders/:id/availability', requireAuthorization(), (req, res) => {
  try {
    const { id } = req.params;
    const status = req.body?.availability_status || req.body?.availability || req.body?.status || 'AVAILABLE';
    const updated = notificationOrchestrator.updateResponderAvailability(id, status);
    return res.status(200).json({ success: true, ...updated });
  } catch (error) {
    return res.status(500).json({ error: error.message });
  }
});

// POST /api/responders/:id/location — Responder GPS Telemetry (mirror of notification route)
router.post('/responders/:id/location', requireAuthorization(), (req, res) => {
  try {
    const { id } = req.params;
    const { latitude, longitude, accuracy, accuracy_meters, heading, speed, isEnRoute, timestamp } = req.body || {};
    if (latitude == null || longitude == null) {
      return res.status(400).json({ error: 'latitude and longitude are required' });
    }
    const result = notificationOrchestrator.updateResponderLocation({
      responderId: id,
      latitude,
      longitude,
      accuracy: accuracy ?? accuracy_meters,
      heading,
      speed,
      isEnRoute: isEnRoute === true,
      timestamp: timestamp || new Date().toISOString()
    });
    return res.status(200).json(result);
  } catch (error) {
    return res.status(error.statusCode || 500).json({ error: error.message });
  }
});

// POST /api/matching/recommend — Ranked candidate recommendations from live registry
router.post('/matching/recommend', (req, res) => {
  try {
    const { incident_id, incidentId, max_results } = req.body || {};
    const targetId = incident_id || incidentId;
    if (!targetId) {
      return res.status(400).json({ error: 'incident_id is required' });
    }
    const recs = notificationOrchestrator.getCandidateRecommendations(targetId);
    const limit = parseInt(max_results || '5', 10);
    return res.status(200).json({
      incident_id: targetId,
      recommendations: recs.slice(0, isNaN(limit) ? 5 : limit)
    });
  } catch (error) {
    return res.status(500).json({ error: error.message });
  }
});

// GET /api/gis/overview — Authoritative GIS Overview (Single backend unified)
router.get('/gis/overview', (req, res) => {
  try {
    return res.status(200).json(notificationOrchestrator.getGisOverview());
  } catch (error) {
    return res.status(500).json({ error: error.message });
  }
});

// GET /api/gis/relationship — Geographic distances for active incident
router.get('/gis/relationship', async (req, res) => {
  try {
    const incidentId = req.query.incident_id || req.query.incidentId || null;
    if (incidentId) {
      const view = await notificationOrchestrator.getRecipientSpecificIncidentView(incidentId, { role: 'ADMIN' });
      if (!view) return res.status(404).json({ error: `Incident ${incidentId} not found` });
      return res.status(200).json({
        incident_id: view.incidentId,
        location: view.incidentLocation,
        stations: view.emergencyStations,
        responders: view.eligibleResponders
      });
    }
    return res.status(200).json({ stations: notificationOrchestrator.calculateStationDistances(req.query.lat, req.query.lng) });
  } catch (error) {
    return res.status(500).json({ error: error.message });
  }
});

// POST /api/ai/analyze/text — Unified AI Situational Triage Preview
router.post('/ai/analyze/text', async (req, res) => {
  try {
    const text = req.body?.text || req.body?.message || '';
    if (!String(text).trim()) {
      return res.status(400).json({ error: 'text is required' });
    }
    const analysis = await geminiService.analyzeEmergencyIncident({
      description: String(text).trim(),
      title: 'Citizen Situational Preview',
      incidentType: req.body?.incident_type || 'GENERAL',
    });
    return res.status(200).json({
      summary: analysis.summary || String(text).trim(),
      incident_type: analysis.incidentType || 'OTHER',
      severity: analysis.severity || 'P2_HIGH',
      severity_confidence: analysis.confidence || 0.85,
      hazards: analysis.hazards || [],
      required_resources: analysis.requiredResources || analysis.requiredServices || [],
      recommended_actions: analysis.recommendedActions || [],
      assessment_reason: analysis.assessmentReason || analysis.reasoning || null,
    });
  } catch (error) {
    return res.status(500).json({ error: error.message });
  }
});

module.exports = router;

