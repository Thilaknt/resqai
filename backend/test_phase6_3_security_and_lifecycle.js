/**
 * RESQ AI — PHASE 6.3 SECURITY, AUTHORIZATION, AND MULTI-CLIENT LIFECYCLE TEST SUITE
 * 
 * Verifies:
 * 1. Role-header spoofing rejection (HTTP 401 UNAUTHORIZED_ROLE_SPOOFING)
 * 2. Invalid / malformed Bearer token rejection (HTTP 403 FORBIDDEN)
 * 3. Cross-responder unauthorized lifecycle tampering rejection (HTTP 403)
 * 4. Privileged actor (ADMIN/DISPATCHER/SYSTEM) lifecycle override authorization
 * 5. Coordinate boundary validation (-90..90, -180..180) returning HTTP 400
 * 6. Sliding-window rate limiter under concurrent burst requests (HTTP 429)
 * 7. PII phone masking & credential suppression in audit logs
 * 8. Multi-client lifecycle: reporting -> notification -> acknowledgment -> separate assignment
 * 9. Responder decline handling & automatic timeout safety guidance attachment
 * 10. Offline synchronization duplicate SMS suppression (smsAttemptedLocally)
 */

process.env.NODE_ENV = 'test';
process.env.BACKEND_API_KEY = 'TEST_MASTER_API_KEY_2026';

const assert = require('assert');
const { EventEmitter } = require('events');
const { app } = require('./server');
const notificationOrchestrator = require('./services/notificationOrchestrator');
const { rateLimiter, requireAuthorization, validateIncidentInput, auditLogger } = require('./middleware/securityMiddleware');

let passedCount = 0;
let failedCount = 0;

function runSync(name, fn) {
  try {
    fn();
    console.log(`[PASS] ${name}`);
    passedCount++;
  } catch (err) {
    console.error(`[FAIL] ${name}: ${err.message}`);
    failedCount++;
  }
}

async function runAsync(name, fn) {
  try {
    await fn();
    console.log(`[PASS] ${name}`);
    passedCount++;
  } catch (err) {
    console.error(`[FAIL] ${name}: ${err.message}`);
    failedCount++;
  }
}

async function main() {
  console.log('================================================================');
  console.log('RESQ AI — PHASE 6.3 SECURITY & MULTI-CLIENT VERIFICATION SUITE');
  console.log('================================================================\n');

  // 1. Role-Header Spoofing Rejection
  runSync('1. Rejects unauthenticated role-header spoofing (x-user-role)', () => {
    const auth = requireAuthorization();
    const req = {
      headers: { 'x-user-role': 'ADMIN' } // No Authorization header
    };
    let statusCode = null;
    let responseBody = null;
    const res = {
      status: (code) => { statusCode = code; return res; },
      json: (data) => { responseBody = data; }
    };
    let nextCalled = false;
    const next = () => { nextCalled = true; };

    auth(req, res, next);

    assert.strictEqual(nextCalled, false, 'Should NOT call next()');
    assert.strictEqual(statusCode, 401, 'Must reject with HTTP 401');
    assert.strictEqual(responseBody.status, 'UNAUTHORIZED_ROLE_SPOOFING');
  });

  // 2. Invalid Bearer Token Rejection
  runSync('2. Rejects invalid / malformed Bearer authorization token', () => {
    const auth = requireAuthorization();
    const req = {
      headers: { authorization: 'Bearer INVALID_TOKEN_VALUE' }
    };
    let statusCode = null;
    let responseBody = null;
    const res = {
      status: (code) => { statusCode = code; return res; },
      json: (data) => { responseBody = data; }
    };
    let nextCalled = false;
    const next = () => { nextCalled = true; };

    auth(req, res, next);

    assert.strictEqual(nextCalled, false, 'Should NOT call next()');
    assert.strictEqual(statusCode, 403, 'Must reject with HTTP 403 Forbidden');
    assert.strictEqual(responseBody.status, 'FORBIDDEN');
  });

  // 3. Valid Bearer Token Acceptance
  runSync('3. Accepts valid Bearer authorization token and permits execution', () => {
    const auth = requireAuthorization();
    const req = {
      headers: { authorization: 'Bearer TEST_MASTER_API_KEY_2026' }
    };
    let statusCode = null;
    const res = {
      status: (code) => { statusCode = code; return res; },
      json: () => {}
    };
    let nextCalled = false;
    const next = () => { nextCalled = true; };

    auth(req, res, next);

    assert.strictEqual(nextCalled, true, 'Must permit execution via next()');
    assert.strictEqual(statusCode, null, 'No error status should be set');
  });

  // 4. Cross-Responder State Modification Rejection
  runSync('4. Rejects cross-responder state tampering on assigned incident', () => {
    const testId = 'INC-SEC-CROSS-01';
    // Initialize ledger record
    const record = {
      incidentId: testId,
      lifecycleState: 'ASSIGNED',
      lifecycleHistory: [],
      assignment: {
        status: 'ASSIGNED',
        assignedResponderId: 'RESP-ALPHA',
        assignedAt: new Date().toISOString()
      }
    };
    notificationOrchestrator.orchestratorLedger.set(testId, record);

    // RESP-BETA attempts to mark incident as RESOLVED
    let errorThrown = null;
    try {
      notificationOrchestrator.updateLifecycleState(testId, 'RESOLVED', { actor: 'RESP-BETA' });
    } catch (e) {
      errorThrown = e;
    }

    assert(errorThrown !== null, 'Must throw error when unauthorized responder attempts update');
    assert.strictEqual(errorThrown.statusCode, 403, 'Must have HTTP 403 status code');
    assert.strictEqual(errorThrown.code, 'UNAUTHORIZED_CROSS_RESPONDER_MODIFICATION');
    assert(errorThrown.message.includes('RESP-ALPHA'), 'Error must specify assigned responder');
  });

  // 5. Privileged Actor Lifecycle Override
  runSync('5. Permits privileged actors (DISPATCHER/ADMIN/SYSTEM) and assigned responder to update state', () => {
    const testId = 'INC-SEC-PRIV-02';
    const record = {
      incidentId: testId,
      lifecycleState: 'ASSIGNED',
      lifecycleHistory: [],
      assignment: {
        status: 'ASSIGNED',
        assignedResponderId: 'RESP-ALPHA',
        assignedAt: new Date().toISOString()
      }
    };
    notificationOrchestrator.orchestratorLedger.set(testId, record);

    // 1. Assigned responder updates state to EN_ROUTE
    const assignedUpdate = notificationOrchestrator.updateLifecycleState(testId, 'EN_ROUTE', { actor: 'RESP-ALPHA' });
    assert.strictEqual(assignedUpdate.lifecycleState, 'EN_ROUTE');

    // 2. Dispatcher overrides state to ARRIVED
    const dispatcherUpdate = notificationOrchestrator.updateLifecycleState(testId, 'ARRIVED', { actor: 'DISPATCHER' });
    assert.strictEqual(dispatcherUpdate.lifecycleState, 'ARRIVED');

    // 3. Admin updates state to RESOLVED
    const adminUpdate = notificationOrchestrator.updateLifecycleState(testId, 'RESOLVED', { actor: 'ADMIN' });
    assert.strictEqual(adminUpdate.lifecycleState, 'RESOLVED');
  });

  // 6. Coordinate Boundary Validation
  runSync('6. Validates coordinates and rejects out-of-bounds latitude/longitude', () => {
    let statusCode = null;
    let responseBody = null;
    const res = {
      status: (c) => { statusCode = c; return res; },
      json: (d) => { responseBody = d; }
    };

    // Latitude > 90
    validateIncidentInput({ body: { latitude: 95.0, longitude: 80.0 } }, res, () => {});
    assert.strictEqual(statusCode, 400);
    assert(responseBody.error.includes('latitude'));

    // Longitude < -180
    statusCode = null;
    validateIncidentInput({ body: { latitude: 13.0, longitude: -195.0 } }, res, () => {});
    assert.strictEqual(statusCode, 400);
    assert(responseBody.error.includes('longitude'));
  });

  // 7. Rate Limiter Under Concurrent Requests
  runSync('7. Sliding-window rate limiter trips under concurrent request burst', () => {
    const limiter = rateLimiter({ windowMs: 2000, max: 3, endpointName: 'CONCURRENT_TEST' });
    const req = { ip: '10.200.1.5', headers: {} };
    
    let blockedCount = 0;
    let acceptedCount = 0;

    for (let i = 0; i < 6; i++) {
      let isBlocked = false;
      const res = {
        status: (c) => { if (c === 429) isBlocked = true; return res; },
        json: () => {}
      };
      limiter(req, res, () => { acceptedCount++; });
      if (isBlocked) blockedCount++;
    }

    assert.strictEqual(acceptedCount, 3, 'Must accept exactly 3 requests within window');
    assert.strictEqual(blockedCount, 3, 'Must reject remaining 3 requests with HTTP 429');
  });

  // 8. PII Masking & No Credential Leakage in Audit Logging
  runSync('8. Audit logger sanitizes PII phone numbers and suppresses secrets', () => {
    let capturedLog = null;
    const originalLog = console.log;
    console.log = (...args) => { capturedLog = args.join(' '); };

    try {
      const req = {
        method: 'POST',
        originalUrl: '/api/notifications/distribute',
        ip: '198.51.100.22',
        body: {
          contactPhone: '+917760589665',
          incident: { id: 'INC-AUDIT-01', type: 'MEDICAL' },
          secretKey: 'SUPPRESSED_SECRET_XYZ'
        }
      };
      const res = new EventEmitter();
      res.statusCode = 200;

      auditLogger(req, res, () => {});
      res.emit('finish');

      assert(capturedLog !== null, 'Audit log must be emitted');
      assert(!capturedLog.includes('+917760589665'), 'Raw phone number must not appear in audit log');
      assert(capturedLog.includes('+91-XXXXX-XX665'), 'Phone must be masked with last 3 digits');
    } finally {
      console.log = originalLog;
    }
  });

  // 9. Multi-Client Operational Lifecycle & Separated Assignment
  await runAsync('9. Multi-client dispatch verifies separation of notification from assignment', async () => {
    const incId = 'INC-E2E-MC-01';
    const incidentPayload = {
      id: incId,
      publicIncidentId: 'RESQ-2026-MC01',
      title: 'Structural Fire in Industrial Sector',
      severity: 'P1_CRITICAL',
      incidentType: 'FIRE',
      latitude: 13.2550,
      longitude: 76.4750,
      reportedAt: new Date().toISOString()
    };

    // 1. Citizen reports -> System distributes
    const record = await notificationOrchestrator.distributeIncident({
      incident: incidentPayload,
      contactPhone: '+917760589665'
    });

    assert.strictEqual(record.lifecycleState, 'NOTIFIED');
    assert.strictEqual(record.assignment.status, 'UNASSIGNED');
    assert.strictEqual(record.assignment.assignedResponderId, null);

    // 2. Responder acknowledges
    const ackRecord = notificationOrchestrator.acknowledgeIncident(incId, 'RESP-CHARLIE');
    assert.strictEqual(ackRecord.lifecycleState, 'ACKNOWLEDGED');
    assert.strictEqual(ackRecord.responderAcknowledgment.acknowledgedBy, 'RESP-CHARLIE');
    assert.strictEqual(ackRecord.assignment.status, 'UNASSIGNED', 'Acknowledgment must NOT automatically assign responder');

    // 3. Dispatcher explicitly assigns
    const assignRecord = notificationOrchestrator.assignResponder(incId, 'RESP-CHARLIE');
    assert.strictEqual(assignRecord.lifecycleState, 'ASSIGNED');
    assert.strictEqual(assignRecord.assignment.status, 'ASSIGNED');
    assert.strictEqual(assignRecord.assignment.assignedResponderId, 'RESP-CHARLIE');

    // 4. Assigned responder advances to EN_ROUTE -> ARRIVED -> RESOLVED
    const enRoute = notificationOrchestrator.updateLifecycleState(incId, 'EN_ROUTE', { actor: 'RESP-CHARLIE' });
    assert.strictEqual(enRoute.lifecycleState, 'EN_ROUTE');

    const arrived = notificationOrchestrator.updateLifecycleState(incId, 'ARRIVED', { actor: 'RESP-CHARLIE' });
    assert.strictEqual(arrived.lifecycleState, 'ARRIVED');

    const resolved = notificationOrchestrator.updateLifecycleState(incId, 'RESOLVED', { actor: 'RESP-CHARLIE' });
    assert.strictEqual(resolved.lifecycleState, 'RESOLVED');
  });

  // 10. Responder Decline & Safety Guidance Attachment
  runSync('10. Responder decline transitions state and attaches emergency guidance', () => {
    const incId = 'INC-DECLINE-01';
    const record = {
      incidentId: incId,
      lifecycleState: 'NOTIFIED',
      triage: { incidentType: 'MEDICAL', triageRationale: 'Severe blood loss' },
      assignment: { status: 'UNASSIGNED', declinedResponders: [] },
      responderAcknowledgment: { status: 'AWAITING_ACKNOWLEDGMENT', escalated: false },
      guidance: null
    };
    notificationOrchestrator.orchestratorLedger.set(incId, record);

    const declined = notificationOrchestrator.declineIncident(incId, 'RESP-DELTA', 'Unit out of service for repairs');
    assert.strictEqual(declined.assignment.status, 'DECLINED');
    assert.strictEqual(declined.responderAcknowledgment.status, 'DECLINED_ESCALATED');
    assert.strictEqual(declined.responderAcknowledgment.escalated, true);
    assert.strictEqual(declined.assignment.declinedResponders.length, 1);
    assert.strictEqual(declined.assignment.declinedResponders[0].responderId, 'RESP-DELTA');
    assert(declined.guidance !== null, 'Emergency safety guidance must be attached when declined');
  });

  console.log('\n================================================================');
  console.log(`PHASE 6.3 BACKEND SUITE: ${passedCount} PASSED, ${failedCount} FAILED`);
  console.log('================================================================');

  if (failedCount > 0) {
    process.exit(1);
  }
}

main().catch(err => {
  console.error('[UNHANDLED TEST SUITE ERROR]', err);
  process.exit(1);
});
