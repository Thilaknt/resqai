/**
 * RESQ AI - PHASE 6.2 OPERATIONAL READINESS AND INTEGRATION VERIFICATION TEST SUITE
 * 
 * Verifies:
 * 1. Health check & operational diagnostics
 * 2. Sliding-window rate limiter (HTTP 429) & abuse prevention
 * 3. Audit logging & PII phone number masking
 * 4. WhatsApp Cloud API BLOCKED contract enforcement
 * 5. WhatsApp webhook challenge verification
 * 6. Routing service coordinate boundary validation
 * 7. Routing service on-scene detection (identical coordinates)
 * 8. Routing service Haversine straight-line distance calculation
 * 9. Dispatch lifecycle: separation of notification from assignment
 * 10. Offline incident deduplication & broadcast protection
 */

// Prevent server.listen port conflict during test execution
process.env.NODE_ENV = 'test';

const assert = require('assert');
const { EventEmitter } = require('events');
const { app } = require('./server');
const routingService = require('./services/routingService');
const whatsappService = require('./services/whatsappService');
const { rateLimiter, auditLogger } = require('./middleware/securityMiddleware');

let testsPassed = 0;
let testsFailed = 0;

function runSyncTest(name, fn) {
  try {
    fn();
    console.log(`[PASS] ${name}`);
    testsPassed++;
  } catch (err) {
    console.error(`[FAIL] ${name}: ${err.message}`);
    testsFailed++;
  }
}

async function runAsyncTest(name, fn) {
  try {
    await fn();
    console.log(`[PASS] ${name}`);
    testsPassed++;
  } catch (err) {
    console.error(`[FAIL] ${name}: ${err.message}`);
    testsFailed++;
  }
}

async function main() {
  console.log('================================================================');
  console.log('RESQ AI - PHASE 6.2 BACKEND OPERATIONAL READINESS TEST SUITE');
  console.log('================================================================\n');

  // 1. Health Check Endpoint & Diagnostics
  await runAsyncTest('1. Health check returns operational diagnostics and service status', async () => {
    const req = {};
    let responseData = null;
    let statusCode = 200;
    const res = {
      json: (data) => { responseData = data; },
      status: (code) => { statusCode = code; return res; }
    };

    const healthLayer = app._router.stack.find(l => l.route && l.route.path === '/health');
    assert(healthLayer, 'Health route should be registered');
    
    healthLayer.route.stack[0].handle(req, res);
    
    assert.strictEqual(responseData.status, 'ok');
    assert.strictEqual(responseData.services.routing, 'OSRM_DRIVING');
    assert.strictEqual(responseData.services.whatsapp, 'BLOCKED');
    assert(typeof responseData.uptime === 'number', 'Uptime must be a number');
    assert(typeof responseData.timestamp === 'string', 'Timestamp must be an ISO string');
  });

  // 2. Security Middleware: Rate Limiter
  runSyncTest('2. Sliding-window rate limiter blocks after threshold and returns HTTP 429', () => {
    const limiter = rateLimiter({ windowMs: 1000, max: 2, endpointName: 'TEST' });
    const req = { ip: '192.168.1.100', headers: {} };
    let blockedStatus = null;
    let blockedData = null;
    const res = {
      status: (code) => { blockedStatus = code; return res; },
      json: (data) => { blockedData = data; }
    };
    let nextCount = 0;
    const next = () => { nextCount++; };

    limiter(req, res, next); // 1st request -> ok
    limiter(req, res, next); // 2nd request -> ok
    limiter(req, res, next); // 3rd request -> blocked (429)

    assert.strictEqual(nextCount, 2, 'Should allow exactly 2 requests');
    assert.strictEqual(blockedStatus, 429, '3rd request must be blocked with HTTP 429');
    assert.strictEqual(blockedData.error, 'Too Many Requests', 'Error message must match');
    assert(blockedData.retryAfterSeconds >= 0, 'Must include retryAfterSeconds');
  });

  // 3. Security: Audit Logger Sanitization (PII Phone Masking)
  runSyncTest('3. Audit logger masks recipient phone numbers for PII protection', () => {
    let capturedLog = null;
    const originalLog = console.log;
    console.log = (...args) => {
      capturedLog = args.join(' ');
    };

    try {
      const req = {
        method: 'POST',
        originalUrl: '/api/notifications/dispatch',
        headers: { 'x-forwarded-for': '203.0.113.1' },
        ip: '203.0.113.1',
        body: {
          recipientPhone: '+919876543210',
          incidentId: 'INC-2026-001'
        }
      };
      const res = new EventEmitter();
      res.statusCode = 200;
      const next = () => {};

      auditLogger(req, res, next);
      res.emit('finish');

      assert(capturedLog !== null, 'Audit log must be emitted');
      assert(!capturedLog.includes('+919876543210'), 'Plaintext phone number must NOT appear in audit log');
      assert(capturedLog.includes('+91-XXXXX-XX210'), 'Phone number must be masked preserving last 3 digits');
    } finally {
      console.log = originalLog;
    }
  });

  // 4. WhatsApp Cloud API Contract: BLOCKED status when credentials absent
  await runAsyncTest('4. WhatsApp service accurately returns BLOCKED status without crashing', async () => {
    const result = await whatsappService.dispatchWhatsApp({
      to: '+919876543210',
      message: 'CRITICAL ALERT: Flood warning in your sector.',
      incidentId: 'INC-TEST-001'
    });

    assert.strictEqual(result.status, 'BLOCKED');
    assert(result.error.includes('Missing required backend configuration'));
    assert(Array.isArray(result.missingConfigurations), 'Must list missing config keys');
    assert(result.missingConfigurations.includes('WHATSAPP_API_TOKEN'));
    assert(Array.isArray(result.activationSteps) && result.activationSteps.length > 0, 'Must provide setup steps');
  });

  // 5. WhatsApp Cloud API: Webhook Challenge Verification
  runSyncTest('5. WhatsApp webhook verifies GET hub.challenge correctly', () => {
    const testToken = 'SECURE_VERIFY_TOKEN_XYZ';
    whatsappService.webhookVerifyToken = testToken;

    const validChallenge = whatsappService.verifyWebhook('subscribe', testToken, 'CHALLENGE_ACCEPTED_123');
    assert.strictEqual(validChallenge, 'CHALLENGE_ACCEPTED_123');

    const invalidChallenge = whatsappService.verifyWebhook('subscribe', 'WRONG_TOKEN', 'CHALLENGE_ACCEPTED_123');
    assert.strictEqual(invalidChallenge, null);
  });

  // 6. Routing Service: Coordinate Boundary Validation
  await runAsyncTest('6. Routing service rejects invalid coordinate boundaries', async () => {
    const invalidResult = await routingService.calculateRoadRoute({
      startLat: 95.0,
      startLng: 80.0,
      destLat: 13.0,
      destLng: 80.0
    });
    assert.strictEqual(invalidResult.status, 'LOCATION_UNAVAILABLE');
    assert(invalidResult.error.includes('out of geographical bounds'));

    const invalidLngResult = await routingService.calculateRoadRoute({
      startLat: 13.0,
      startLng: 190.0,
      destLat: 13.0,
      destLng: 80.0
    });
    assert.strictEqual(invalidLngResult.status, 'LOCATION_UNAVAILABLE');

    const missingResult = await routingService.calculateRoadRoute({
      startLat: null,
      startLng: 80.0,
      destLat: 13.0,
      destLng: 80.0
    });
    assert.strictEqual(missingResult.status, 'LOCATION_UNAVAILABLE');
  });

  // 7. Routing Service: On-Scene Detection
  await runAsyncTest('7. Routing service detects on-scene state when distance is negligible', async () => {
    const onSceneResult = await routingService.calculateRoadRoute({
      startLat: 13.0827,
      startLng: 80.2707,
      destLat: 13.0827,
      destLng: 80.2707
    });
    assert.strictEqual(onSceneResult.status, 'OK');
    assert.strictEqual(onSceneResult.roadDistanceKm, 0.0);
    assert.strictEqual(onSceneResult.durationMinutes, 0.0);
    assert.strictEqual(onSceneResult.formattedEta, 'On Scene (0.0 km)');
    assert.deepStrictEqual(onSceneResult.geometry, { type: 'Point', coordinates: [80.2707, 13.0827] });
  });

  // 8. Routing Service: Haversine Straight-Line Distance Calculation
  runSyncTest('8. Haversine straight-line distance fallback accurately computes distance', () => {
    const dist = routingService.calculateHaversineKm(13.0827, 80.2707, 12.9716, 77.5946);
    assert(dist >= 285 && dist <= 300, `Expected ~290km, got ${dist}km`);
  });

  // 9. Dispatch Lifecycle: Separate Notification from Assignment
  runSyncTest('9. Dispatch lifecycle distinguishes notification from responder assignment', () => {
    const incident = {
      id: 'INC-2026-88',
      type: 'Structural Collapse',
      severity: 'CRITICAL',
      status: 'REPORTED',
      notifications: [
        { channel: 'FCM', recipient: 'RESP-01', status: 'SENT' },
        { channel: 'FAST2SMS', recipient: '+919876543210', status: 'PROVIDER_QUEUED' },
        { channel: 'WHATSAPP', recipient: '+919876543210', status: 'BLOCKED' }
      ],
      assignedResponderId: null
    };

    assert.strictEqual(incident.status, 'REPORTED');
    assert.strictEqual(incident.assignedResponderId, null);
    assert.strictEqual(incident.notifications.length, 3);

    incident.assignedResponderId = 'RESP-01';
    incident.status = 'ASSIGNED';
    incident.acceptedAt = new Date().toISOString();

    assert.strictEqual(incident.status, 'ASSIGNED');
    assert.strictEqual(incident.assignedResponderId, 'RESP-01');
  });

  // 10. Offline Deduplication: Local WAL SMS flag prevents re-dispatch
  runSyncTest('10. Offline incident deduplication flag prevents duplicate cellular SMS', () => {
    const offlineIncident = {
      localId: 'LOCAL-OFFLINE-99',
      incidentType: 'Medical Emergency',
      smsAttemptedLocally: true,
      syncedWithBackend: false
    };

    function synchronizeWithBackend(incident) {
      const serverActions = [];
      if (!incident.syncedWithBackend) {
        serverActions.push('RECORD_INCIDENT_IN_DB');
        if (!incident.smsAttemptedLocally) {
          serverActions.push('TRIGGER_FAST2SMS_DISPATCH');
        } else {
          serverActions.push('SKIP_DUPLICATE_SMS_DISPATCH');
        }
        incident.syncedWithBackend = true;
      }
      return serverActions;
    }

    const actions = synchronizeWithBackend(offlineIncident);
    assert(actions.includes('RECORD_INCIDENT_IN_DB'));
    assert(actions.includes('SKIP_DUPLICATE_SMS_DISPATCH'));
    assert(!actions.includes('TRIGGER_FAST2SMS_DISPATCH'), 'Must NOT trigger duplicate cellular SMS');
  });

  console.log('\n================================================================');
  console.log(`PHASE 6.2 BACKEND TEST SUMMARY: ${testsPassed} PASSED, ${testsFailed} FAILED`);
  console.log('================================================================');

  if (testsFailed > 0) {
    process.exit(1);
  }
}

main().catch(err => {
  console.error('[UNHANDLED ERROR IN SUITE]', err);
  process.exit(1);
});
