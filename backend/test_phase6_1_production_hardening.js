const assert = require('assert');
const routingService = require('./services/routingService');
const whatsappService = require('./services/whatsappService');
const notificationOrchestrator = require('./services/notificationOrchestrator');
const recipientRegistry = require('./config/recipientRegistry');
const { rateLimiter, requireAuthorization, validateIncidentInput } = require('./middleware/securityMiddleware');

async function runPhase61Tests() {
  console.log('====================================================');
  console.log('🛡️ RESQ AI — PHASE 6.1 PRODUCTION HARDENING SUITE');
  console.log('====================================================\n');

  let passed = 0;
  let total = 0;

  function test(name, fn) {
    total++;
    try {
      fn();
      console.log(`✅ PASS: ${name}`);
      passed++;
    } catch (e) {
      console.error(`❌ FAIL: ${name}\n   Error: ${e.message}`);
    }
  }

  async function asyncTest(name, fn) {
    total++;
    try {
      await fn();
      console.log(`✅ PASS: ${name}`);
      passed++;
    } catch (e) {
      console.error(`❌ FAIL: ${name}\n   Error: ${e.message}`);
    }
  }

  // ====================================================
  // 1. CONFIGURATION & SECURITY AUDIT (Objective 1)
  // ====================================================
  console.log('--- 1. Configuration & Security Audit ---');

  test('Security Middleware: Rate limiter blocks requests exceeding threshold', () => {
    const limiter = rateLimiter({ windowMs: 1000, max: 3, endpointName: 'TEST_ENDPOINT' });
    const req = { ip: '127.0.0.99', connection: {} };
    let statusSent = null;
    let jsonSent = null;
    const res = {
      status: (code) => { statusSent = code; return { json: (d) => { jsonSent = d; } }; }
    };

    let nextCalled = 0;
    const next = () => { nextCalled++; };

    // First 3 requests should pass
    limiter(req, res, next);
    limiter(req, res, next);
    limiter(req, res, next);
    assert.strictEqual(nextCalled, 3, 'First 3 requests must pass');

    // 4th request must be rate-limited with HTTP 429
    limiter(req, res, next);
    assert.strictEqual(statusSent, 429, 'Excess request must return HTTP 429');
    assert.strictEqual(jsonSent.status, 'RATE_LIMIT_EXCEEDED');
  });

  test('Security Middleware: Rejects spoofed role headers (x-user-role) without auth token', () => {
    const authMiddleware = requireAuthorization();
    const req = {
      headers: { 'x-user-role': 'ADMIN' },
      ip: '127.0.0.1'
    };
    let statusSent = null;
    let jsonSent = null;
    const res = {
      status: (code) => { statusSent = code; return { json: (d) => { jsonSent = d; } }; }
    };
    let nextCalled = false;
    const next = () => { nextCalled = true; };

    authMiddleware(req, res, next);
    assert.strictEqual(nextCalled, false, 'Unauthenticated role header must not pass');
    assert.strictEqual(statusSent, 401, 'Must return HTTP 401 Unauthorized');
    assert.strictEqual(jsonSent.status, 'UNAUTHORIZED_ROLE_SPOOFING');
  });

  test('Security Middleware: Input validation rejects invalid coordinate ranges', () => {
    const reqInvalidLat = {
      body: { incident: { latitude: 95.5, longitude: 76.4 } }
    };
    let statusSent = null;
    const res = {
      status: (code) => { statusSent = code; return { json: () => {} }; }
    };
    let nextCalled = false;

    validateIncidentInput(reqInvalidLat, res, () => { nextCalled = true; });
    assert.strictEqual(statusSent, 400, 'Latitude > 90 must return HTTP 400');
    assert.strictEqual(nextCalled, false);

    const reqValid = {
      body: { incident: { latitude: 13.25, longitude: 76.48 } }
    };
    validateIncidentInput(reqValid, res, () => { nextCalled = true; });
    assert.strictEqual(nextCalled, true, 'Valid coordinates must pass');
  });

  // ====================================================
  // 2. WHATSAPP BUSINESS INTEGRATION AUDIT (Objective 2)
  // ====================================================
  console.log('\n--- 2. WhatsApp Business Integration Audit ---');

  test('Missing WhatsApp credentials keep status strictly BLOCKED without simulation', () => {
    const missing = whatsappService.getMissingConfigurations();
    assert(missing.length > 0, 'Should detect missing credentials');
    assert.strictEqual(whatsappService.isConfigured(), false);
  });

  await asyncTest('Dispatch attempt on unconfigured WhatsApp returns BLOCKED with activation steps', async () => {
    const res = await whatsappService.dispatchWhatsApp({
      to: '+917760589665',
      message: 'ResQ AI Emergency Alert Test',
      incidentId: 'inc_test_hardening_01'
    });
    assert.strictEqual(res.status, 'BLOCKED');
    assert(res.error.includes('BLOCKED'));
    assert(Array.isArray(res.activationSteps) && res.activationSteps.length >= 3);
  });

  // ====================================================
  // 3. ROAD ROUTING RELIABILITY (Objective 4)
  // ====================================================
  console.log('\n--- 3. Road Routing Reliability & Edge Cases ---');

  await asyncTest('Routing handles out-of-bounds coordinates with LOCATION_UNAVAILABLE', async () => {
    const outOfBounds = await routingService.calculateRoadRoute({
      startLat: 105.0, // > 90
      startLng: 76.48,
      destLat: 13.25,
      destLng: 76.49
    });
    assert.strictEqual(outOfBounds.status, 'LOCATION_UNAVAILABLE');
    assert.strictEqual(outOfBounds.roadDistanceKm, null);
  });

  await asyncTest('Routing handles on-scene identical coordinates (distance 0.0 km)', async () => {
    const onScene = await routingService.calculateRoadRoute({
      startLat: 13.2550,
      startLng: 76.4750,
      destLat: 13.2550,
      destLng: 76.4750
    });
    assert.strictEqual(onScene.status, 'OK');
    assert.strictEqual(onScene.roadDistanceKm, 0.0);
    assert.strictEqual(onScene.durationMinutes, 0.0);
    assert.strictEqual(onScene.formattedEta, 'On Scene (0.0 km)');
  });

  await asyncTest('Routing handles real OSRM coordinates with verified metrics', async () => {
    const realRoute = await routingService.calculateRoadRoute({
      startLat: 13.2550,
      startLng: 76.4750,
      destLat: 13.2600,
      destLng: 76.4900
    });
    if (realRoute.status === 'OK') {
      assert(realRoute.roadDistanceKm > 0);
      assert(realRoute.durationMinutes > 0);
      assert(realRoute.geometry != null, 'Geometry must be present on successful route');
    } else {
      assert.strictEqual(realRoute.status, 'ROUTING_UNAVAILABLE');
    }
  });

  // ====================================================
  // 4. MULTI-CLIENT DISPATCH & LIFECYCLE (Objective 5)
  // ====================================================
  console.log('\n--- 4. Multi-Client Dispatch & Operational Lifecycle ---');

  const testInc = {
    id: `inc_hardening_${Date.now()}`,
    clientIncidentId: `cli_h_${Date.now()}`,
    incidentType: 'ROAD_ACCIDENT',
    severity: 'P1_CRITICAL',
    description: 'Two-car highway collision with blocked lane',
    locationName: 'Tiptur Bypass NH-206',
    latitude: 13.2640,
    longitude: 76.4850,
    trappedPeopleCount: 1,
    injuriesCount: 2
  };

  let distRecord;

  await asyncTest('Multi-channel distribution determines required services and notifies eligible units', async () => {
    distRecord = await notificationOrchestrator.distributeIncident({
      incident: testInc,
      contactPhone: '+917760589665'
    });

    assert.strictEqual(distRecord.lifecycleState, 'NOTIFIED');
    assert(distRecord.triage.requiredServices.includes('POLICE'), 'Must require Police');
    assert(distRecord.triage.requiredServices.includes('MEDICAL'), 'Must require Medical');
    assert.strictEqual(distRecord.assignment.status, 'UNASSIGNED', 'Notification must NEVER mark responder assigned');
  });

  test('Responder acknowledges incident -> state transitions to ACKNOWLEDGED', () => {
    const ack = notificationOrchestrator.acknowledgeIncident(testInc.id, 'RESP_POLICE_01');
    assert.strictEqual(ack.responderAcknowledgment.status, 'ACKNOWLEDGED');
    assert.strictEqual(ack.lifecycleState, 'ACKNOWLEDGED');
  });

  test('Explicit responder assignment records separate assignment state -> ASSIGNED', () => {
    const assign = notificationOrchestrator.assignResponder(testInc.id, 'RESP_POLICE_01');
    assert.strictEqual(assign.assignment.status, 'ASSIGNED');
    assert.strictEqual(assign.assignment.assignedResponderId, 'RESP_POLICE_01');
    assert.strictEqual(assign.lifecycleState, 'ASSIGNED');
  });

  test('Operational lifecycle progression advances through EN_ROUTE -> ARRIVED -> RESOLVED', () => {
    const id = testInc.id;

    const r1 = notificationOrchestrator.updateLifecycleState(id, 'EN_ROUTE', { actor: 'RESP_POLICE_01' });
    assert.strictEqual(r1.lifecycleState, 'EN_ROUTE');

    const r2 = notificationOrchestrator.updateLifecycleState(id, 'ARRIVED', { actor: 'RESP_POLICE_01' });
    assert.strictEqual(r2.lifecycleState, 'ARRIVED');

    const r3 = notificationOrchestrator.updateLifecycleState(id, 'RESPONDING', { actor: 'RESP_POLICE_01' });
    assert.strictEqual(r3.lifecycleState, 'RESPONDING');

    const r4 = notificationOrchestrator.updateLifecycleState(id, 'RESOLVED', { actor: 'ADMIN_COMMANDER' });
    assert.strictEqual(r4.lifecycleState, 'RESOLVED');
  });

  // ====================================================
  // 5. EMERGENCY GUIDANCE INTEGRITY (Objective 6)
  // ====================================================
  console.log('\n--- 5. Emergency Guidance Integrity & Safety Advisory ---');

  test('Guidance includes medical disclaimer and concise actionable steps', () => {
    const guidance = notificationOrchestrator.escalateIncident(testInc.id, 'Test timeout');
    assert(guidance.guidance != null);
    assert(guidance.guidance.disclaimer.includes('ADVISORY NOTICE'), 'Must contain advisory notice disclaimer');
    assert(Array.isArray(guidance.guidance.actionSteps));
    assert(guidance.guidance.actionSteps.length >= 3);
  });

  console.log('\n====================================================');
  console.log(`🏁 RESULT: ${passed}/${total} TESTS PASSED`);
  console.log('====================================================\n');

  if (passed !== total) {
    process.exit(1);
  }
}

runPhase61Tests();
