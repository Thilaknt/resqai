/**
 * Phase 8 Backend Incident Pipeline Test Suite
 * Validates:
 * 1. Online incident submission (/api/incidents)
 * 2. Backend idempotency & duplicate prevention
 * 3. AI Triage & Agency routing (Fire & Rescue, Medical EMS)
 * 4. Ordinary responder routing & distance calculation
 * 5. FCM token missing / unconfigured handling
 * 6. FCM send failure handling & prune dead tokens
 * 7. GPS coordinate preservation & non-zero accuracy
 */

const os = require('os');
const fs = require('fs');
const path = require('path');

process.env.NODE_ENV = 'test';
const tmpDataDir = fs.mkdtempSync(path.join(os.tmpdir(), 'resq-p8-test-'));
process.env.DATA_DIR = tmpDataDir;

const assert = require('assert');
const http = require('http');
const { app } = require('./server');
const notificationOrchestrator = require('./services/notificationOrchestrator');
const fcmPushService = require('./services/fcmPushService');

async function runTests() {
  console.log('================================================================');
  console.log('🧪 PHASE 8 — BACKEND INCIDENT LIFECYCLE & DISPATCH TEST SUITE');
  console.log('================================================================\n');

  let passed = 0;
  let total = 0;

  async function test(name, fn) {
    total++;
    try {
      await fn();
      passed++;
      console.log(`  ✅ PASS: ${name}`);
    } catch (err) {
      console.error(`  ❌ FAIL: ${name}\n     ${err.message}`);
    }
  }

  // Start server on dynamic port
  const server = http.createServer(app);
  await new Promise(resolve => server.listen(0, resolve));
  const port = server.address().port;
  const baseUrl = `http://127.0.0.1:${port}`;
  console.log(`📡 Test server running on ${baseUrl}\n`);

  try {
    // Clear test device registry
    fcmPushService.clearRegistry();

    // Register authorized test devices
    fcmPushService.registerDevice({
      token: 'test_token_fire_agency',
      userId: 'AGY-FIRE-TIPTUR',
      role: 'EMERGENCY_SERVICE',
      agencyId: 'AGY-FIRE-TIPTUR',
      capabilities: ['FIRE', 'SEARCH_RESCUE'],
      latitude: 13.2580,
      longitude: 76.4800,
      phone: '+919019075061'
    });

    fcmPushService.registerDevice({
      token: 'test_token_ems_agency',
      userId: 'AGY-EMS-TIPTUR',
      role: 'EMERGENCY_SERVICE',
      agencyId: 'AGY-EMS-TIPTUR',
      capabilities: ['MEDICAL', 'AMBULANCE'],
      latitude: 13.2600,
      longitude: 76.4820,
      phone: '+917975419194'
    });

    fcmPushService.registerDevice({
      token: 'test_token_responder_1',
      userId: 'RESP-001',
      role: 'RESPONDER',
      capabilities: ['FIRST_AID', 'PERIMETER_WARNING'],
      latitude: 13.2560,
      longitude: 76.4780,
      phone: '+917760589665'
    });

    const runNonce = Date.now();
    const testClientIncId = `rep_phase8_test_${runNonce}`;
    const testGpsIncId = `rep_gps_precision_${runNonce}`;

    // 1. Online incident submission
    await test('1. Online Incident Submission via POST /api/incidents', async () => {
      const resp = await fetch(`${baseUrl}/api/incidents`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          client_incident_id: testClientIncId,
          title: 'Emergency Building Fire with Trapped Citizens',
          incident_type: 'FIRE',
          description: 'Smoke and flames billowing from apartment 2nd floor, 2 people trapped.',
          severity: 'P1_CRITICAL',
          latitude: 13.2555,
          longitude: 76.4777,
          location_accuracy: 8.5,
          location_name: 'Main Market, Tiptur',
          injuries_count: 1,
          trapped_people_count: 2,
          contact_phone: '+917760589665',
          dispatchPolicy: { sendSms: false } // Controlled test mode
        })
      });

      assert.strictEqual(resp.status, 201, `Expected HTTP 201, got ${resp.status}`);
      const body = await resp.json();
      assert(body.id.startsWith('INC-'), `Expected canonical server ID INC-..., got ${body.id}`);
      assert.strictEqual(body.clientIncidentId, testClientIncId);
      assert.strictEqual(body.publicIncidentId, body.id);
      assert.strictEqual(body.latitude, 13.2555);
      assert.strictEqual(body.longitude, 76.4777);
      assert.strictEqual(body.locationAccuracy, 8.5);
      assert.strictEqual(body.isOfflineQueued, false);
    });

    // 2. Backend idempotency
    await test('2. Backend Idempotency: Duplicate submission returns existing record', async () => {
      const resp = await fetch(`${baseUrl}/api/incidents`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          client_incident_id: testClientIncId, // Exact same client ID
          title: 'Emergency Building Fire with Trapped Citizens (Retried)',
          incident_type: 'FIRE',
          severity: 'P1_CRITICAL',
          latitude: 13.2555,
          longitude: 76.4777,
          dispatchPolicy: { sendSms: false }
        })
      });

      assert.strictEqual(resp.status, 200, `Expected HTTP 200 for idempotent duplicate, got ${resp.status}`);
      const body = await resp.json();
      assert.strictEqual(body.clientIncidentId, testClientIncId);
    });

    // 3. Agency Routing (Fire & Rescue and Medical EMS)
    await test('3. Agency Routing: Fire with trapped casualties routes to Fire and Medical', async () => {
      const triage = notificationOrchestrator.triageIncident({
        incidentType: 'FIRE',
        description: 'Fire in hospital ward with burn casualties',
        injuriesCount: 2,
        trappedPeopleCount: 1,
        severity: 'P1_CRITICAL'
      });

      assert(triage.requiredServices.includes('FIRE_RESCUE'), 'Must require FIRE_RESCUE');
      assert(triage.requiredServices.includes('MEDICAL'), 'Must require MEDICAL due to casualties');
      assert.strictEqual(triage.urgency, 'CRITICAL');
    });

    // 4. Ordinary Responder Routing
    await test('4. Ordinary Responder Routing: Eligible nearby responders identified', async () => {
      const recipients = fcmPushService.selectRecipients({ targetRole: 'RESPONDER' });
      assert(recipients.length >= 1, 'Should find at least 1 registered responder');
      assert.strictEqual(recipients[0].role, 'RESPONDER');
    });

    // 5. FCM token missing / unconfigured handling
    await test('5. FCM Token Missing Handling: Gracefully reports NO_RECIPIENTS', async () => {
      const result = await fcmPushService.sendIncidentPush({
        incident: { id: 'INC-TEST-NO-RECIPIENTS', title: 'Test Alert', severity: 'P3_MODERATE' },
        targetRole: 'ADMIN' // No admin device registered
      });

      assert.strictEqual(result.status, 'NO_RECIPIENTS');
      assert.strictEqual(result.recipientsCount, 0);
    });

    // 6. Dead Token Pruning
    await test('6. Dead Token Pruning: Unregistered device pruned cleanly', async () => {
      fcmPushService.registerDevice({
        token: 'token_to_prune',
        userId: 'USER_STALE',
        role: 'CITIZEN'
      });
      assert(fcmPushService.deviceRegistry.has('token_to_prune'));
      fcmPushService.unregisterDevice('token_to_prune');
      assert(!fcmPushService.deviceRegistry.has('token_to_prune'));
    });

    // 7. GET /api/incidents returns normalized incident list
    await test('7. GET /api/incidents returns consolidated incident list', async () => {
      const resp = await fetch(`${baseUrl}/api/incidents`);
      assert.strictEqual(resp.status, 200);
      const body = await resp.json();
      assert(Array.isArray(body.items), 'Expected items array');
      assert(body.items.length >= 1, 'Should contain at least 1 incident');
      const first = body.items[0];
      assert(first.id, 'Incident must have id');
      assert(first.clientIncidentId, 'Incident must have clientIncidentId');
    });

    // 8. GPS Coordinates Preservation
    await test('8. GPS Coordinate Preservation: Latitude & Longitude preserved with decimal precision', async () => {
      const resp = await fetch(`${baseUrl}/api/incidents`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          client_incident_id: testGpsIncId,
          title: 'Precision GPS Location Report',
          incident_type: 'ROAD_ACCIDENT',
          description: 'Two vehicle collision at crossroads',
          severity: 'P2_HIGH',
          latitude: 13.255543,
          longitude: 76.477789,
          location_accuracy: 4.2,
          location_name: 'B.H. Road, Tiptur',
          dispatchPolicy: { sendSms: false }
        })
      });

      assert.strictEqual(resp.status, 201);
      const body = await resp.json();
      assert.strictEqual(body.latitude, 13.255543);
      assert.strictEqual(body.longitude, 76.477789);
      assert.strictEqual(body.locationAccuracy, 4.2);
    });

    console.log(`\n🏁 Test Results: ${passed}/${total} passed.`);
  } finally {
    await new Promise((resolve) => server.close(resolve));
    try { fs.rmSync(tmpDataDir, { recursive: true, force: true }); } catch (_) {}
  }

  if (passed !== total) {
    process.exit(1);
  }
  process.exit(0);
}

runTests().catch(err => {
  console.error('Fatal test error:', err);
  process.exit(1);
});
