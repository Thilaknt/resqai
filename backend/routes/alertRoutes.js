const express = require('express');
const router = express.Router();
const geminiService = require('../services/geminiService');
const fast2smsService = require('../services/fast2smsService');
const smsProviderService = require('../services/smsProviderService');
const fcmPushService = require('../services/fcmPushService');
const notificationOrchestrator = require('../services/notificationOrchestrator');
const { rateLimiter, requireAuthorization, validateIncidentInput } = require('../middleware/securityMiddleware');

// POST /api/alerts/analyze
router.post('/analyze', async (req, res) => {
    try {
        const { message } = req.body;
        if (!message) return res.status(400).json({ error: 'Message requires payload' });
        
        const analysis = await geminiService.analyzeEmergency(message);
        return res.json(analysis);
    } catch (error) {
        return res.status(500).json({ error: error.message });
    }
});

// POST /api/alerts/dispatch-sms (Authoritative SMS with idempotency & retry tracking)
router.post('/dispatch-sms', rateLimiter({ windowMs: 60000, max: 30, endpointName: 'DISPATCH_SMS' }), requireAuthorization(), async (req, res) => {
    try {
        const { phone, message, incidentId, idempotencyKey } = req.body;
        if (!phone || !message) {
            return res.status(400).json({ error: 'Phone number and message body are required' });
        }

        const record = await fast2smsService.dispatchSMS({
            to: phone,
            message,
            incidentId,
            idempotencyKey
        });

        const httpStatus = record.status === 'FAILED' ? 400 : 200;
        return res.status(httpStatus).json(record);
    } catch (error) {
        return res.status(500).json({ error: error.message });
    }
});

// GET /api/alerts/sms-status/:idempotencyKey (Check SMS delivery lifecycle state)
router.get('/sms-status/:idempotencyKey', (req, res) => {
    try {
        const record = fast2smsService.getDeliveryRecord(req.params.idempotencyKey);
        if (!record) {
            return res.status(404).json({ error: 'Delivery record not found for specified key' });
        }
        return res.status(200).json(record);
    } catch (error) {
        return res.status(500).json({ error: error.message });
    }
});

// POST /api/alerts/notify (Legacy Fast2SMS wrapper)
router.post('/notify', async (req, res) => {
    try {
        const { phone, body, incidentId, idempotencyKey } = req.body;
        if (!phone || !body) return res.status(400).json({ error: 'Phone and body missing' });
        
        const record = await fast2smsService.dispatchSMS({
            to: phone,
            message: body,
            incidentId,
            idempotencyKey
        });
        return res.json({ success: record.status === 'ACCEPTED', record });
    } catch (error) {
        return res.status(500).json({ error: error.message });
    }
});

// POST /api/alerts/notify-bulk (Send SMS to multiple responders)
router.post('/notify-bulk', rateLimiter({ windowMs: 60000, max: 20, endpointName: 'NOTIFY_BULK' }), requireAuthorization(), async (req, res) => {
    try {
        const { phones, body, incidentId } = req.body;
        if (!phones || !Array.isArray(phones) || phones.length === 0) {
          return res.status(400).json({ error: 'Phones array required' });
        }
        if (!body) return res.status(400).json({ error: 'Message body required' });
        
        const result = await fast2smsService.dispatchBulkSMS({
            phones,
            message: body,
            incidentId
        });
        return res.json(result);
    } catch (error) {
        return res.status(500).json({ error: error.message });
    }
});

// POST /api/alerts/ (Standard app submit logic with inline AI analysis & automatic notification distribution)
router.post('/', validateIncidentInput, async (req, res) => {
    try {
        const alertData = req.body;
        
        // Enhance incoming alert with local severity scoring via backend AI
        const analysis = await geminiService.analyzeEmergency(alertData.message || alertData.description || 'Emergency trigger without context.');
        alertData.severity = analysis.severity || 5;
        alertData.isGenuine = analysis.isGenuine !== undefined ? analysis.isGenuine : true;
        
        if (!alertData.isGenuine) {
           alertData.verificationStatus = 'FLAGGED_FOR_HUMAN_REVIEW';
           alertData.verificationReason = 'AI model flagged potential ambiguity or low confidence. Human authorization required before full unit dispatch.';
           console.log(`[Trust System] Alert flagged for human verification: ${alertData.message}`);
        } else {
           alertData.verificationStatus = 'VERIFIED_AUTOMATED';
        }

        const canonicalId = alertData.id || alertData.clientIncidentId || ('api_' + Date.now());
        alertData.id = canonicalId;
        alertData.publicIncidentId = alertData.publicIncidentId || canonicalId;

        // Automatically trigger multi-channel distribution via notificationOrchestrator
        // Human oversight rule: Do not reject reports solely because AI considers them unlikely genuine;
        // flag for human review and notify admin command center.
        let distributionResult = null;
        if (alertData.status !== 'RESOLVED') {
            const incPayload = {
                id: canonicalId,
                clientIncidentId: alertData.clientIncidentId || canonicalId,
                publicIncidentId: alertData.publicIncidentId,
                title: alertData.title || alertData.message || `Emergency: ${alertData.type || alertData.incidentType || 'GENERAL'}`,
                description: alertData.description || alertData.message || 'Citizen reported emergency.',
                severity: (typeof alertData.severity === 'number' ? (alertData.severity >= 5 ? 'P1_CRITICAL' : alertData.severity >= 4 ? 'P2_HIGH' : 'P3_MODERATE') : alertData.severity) || 'P1_CRITICAL',
                locationName: alertData.locationName || alertData.location || 'Emergency Coordinates',
                latitude: alertData.latitude != null ? parseFloat(alertData.latitude) : 0.0,
                longitude: alertData.longitude != null ? parseFloat(alertData.longitude) : 0.0,
                locationAccuracy: alertData.locationAccuracy != null ? parseFloat(alertData.locationAccuracy) : 10.0,
                incidentType: alertData.incidentType || alertData.type || 'GENERAL',
                reportedAt: alertData.reportedAt || new Date().toISOString(),
                source: alertData.source || 'CITIZEN'
            };

            distributionResult = await notificationOrchestrator.distributeIncident({
                incident: incPayload,
                contactPhone: alertData.contactPhone,
                dispatchPolicy: alertData.dispatchPolicy || {}
            });
        }

        res.status(201).json({
            ...alertData,
            distribution: distributionResult,
            orchestratorStatus: distributionResult
        });
    } catch (error) {
        res.status(500).json({ error: error.message });
    }
});

// POST /api/alerts/:id/accept
router.post('/:id/accept', async (req, res) => {
    try {
        const { responderId } = req.body;
        return res.status(200).json({ success: true, message: "Task Accepted. Reward points incremented!" });
    } catch (error) {
        return res.status(500).json({ error: error.message });
    }
});

// POST /api/alerts/:id/reject
router.post('/:id/reject', async (req, res) => {
    try {
        return res.status(200).json({ success: true, message: "Task Rejected" });
    } catch (error) {
        return res.status(500).json({ error: error.message });
    }
});

// POST /api/alerts/sms-delivery-receipt (Carrier/Provider Delivery Receipt Webhook)
router.post('/sms-delivery-receipt', (req, res) => {
    try {
        const { idempotencyKey, requestId, status, deliveredAt } = req.body;
        const key = idempotencyKey || requestId;
        if (!key) {
            return res.status(400).json({ error: 'idempotencyKey or requestId required' });
        }
        const updated = smsProviderService.recordDeliveryReceipt(key, deliveredAt || new Date().toISOString()) ||
                        fast2smsService.recordDeliveryReceipt(key, deliveredAt || new Date().toISOString());
        if (!updated) {
            return res.status(404).json({ error: 'Delivery record not found for specified key' });
        }
        const record = smsProviderService.getDeliveryRecord(key) || fast2smsService.getDeliveryRecord(key);
        return res.status(200).json({ success: true, record });
    } catch (error) {
        return res.status(500).json({ error: error.message });
    }
});

module.exports = router;
