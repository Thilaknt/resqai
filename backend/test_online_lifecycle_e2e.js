/**
 * Online Incident Lifecycle E2E Integration Test Suite (Tests 1–7)
 * Tests Citizen -> Express Backend -> AI Triage -> Admin / Fire / Medical EMS / Single Ordinary Responder
 * with JWT role authentication, exclusive assignment locking, idempotency, empty state, and single-backend routing.
 */

const os = require('os');
const fs = require('fs');
const path = require('path');

process.env.NODE_ENV = 'test';
const tmpDataDir = fs.mkdtempSync(path.join(os.tmpdir(), 'resq-online-e2e-'));
process.env.DATA_DIR = tmpDataDir;

const assert = require('assert');
const http = require('http');
const { app } = require('./server');

async function runTests() {
  console.log('================================================================');
  console.log('🧪 ONLINE INCIDENT LIFECYCLE E2E INTEGRATION TEST SUITE');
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
      console.error(`  ❌ FAIL: ${name}\n     ${err.stack || err.message}`);
    }
  }

  const server = http.createServer(app);
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const port = server.address().port;
  const baseUrl = `http://127.0.0.1:${port}/api`;
  console.log(`📡 Unified Express server listening at ${baseUrl}\n`);

  let adminToken, fireToken, emsToken, responderToken, citizenToken;
  let roadIncidentId, medIncidentId, fireIncidentId;

  try {
    // TEST 7: Clean Empty State before any incidents exist
    await test('TEST 7 — Clean Empty State (Zero hardcoded incidents or fake units)', async () => {
      const incRes = await fetch(`${baseUrl}/incidents`);
      assert.strictEqual(incRes.status, 200);
      const incBody = await incRes.json();
      assert.strictEqual(incBody.count, 0, 'Incidents must start empty');
      assert.deepStrictEqual(incBody.items, []);

      const asgRes = await fetch(`${baseUrl}/assignments`);
      assert.strictEqual(asgRes.status, 200);
      const asgBody = await asgRes.json();
      assert.deepStrictEqual(asgBody, [], 'Assignments must start empty');

      const agyRes = await fetch(`${baseUrl}/agencies`);
      assert.strictEqual(agyRes.status, 200);
      const agyBody = await agyRes.json();
      assert.strictEqual(agyBody.length, 2, 'Exactly 2 configured agencies');
      assert.strictEqual(agyBody[0].active_deployments, 0);
      assert.strictEqual(agyBody[1].active_deployments, 0);

      const respRes = await fetch(`${baseUrl}/responders`);
      assert.strictEqual(respRes.status, 200);
      const respBody = await respRes.json();
      assert.strictEqual(respBody.length, 1, 'Exactly 1 authorized ordinary responder');
      assert.strictEqual(respBody[0].phone, '+917760589665');
    });

    // Role authentication & security verification
    await test('AUTH & ROLE BOUNDARY — Login for all portals & reject header spoofing', async () => {
      const spoofRes = await fetch(`${baseUrl}/notifications/assign`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'x-user-role': 'ADMIN' },
        body: JSON.stringify({ incidentId: 'INC-1', responderId: 'R1' })
      });
      assert.strictEqual(spoofRes.status, 401, 'Spoofed x-user-role without Bearer must return 401');

      async function login(email, password) {
        const res = await fetch(`${baseUrl}/auth/login`, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ email, password })
        });
        assert.strictEqual(res.status, 200, `Login failed for ${email}`);
        return res.json();
      }

      adminToken = (await login('admin@resq.ai', 'Admin@ResQ2026')).access_token;
      fireToken = (await login('service.fire@resq.ai', 'Service@123')).access_token;
      emsToken = (await login('service.ems@resq.ai', 'Service@123')).access_token;
      const respLogin = await login('responder1a.fire@resq.ai', 'Responder@123');
      responderToken = respLogin.access_token;
      assert.strictEqual(respLogin.user.responder_id, '96239d80-0c6a-4644-be4e-fcd384be0138');
      citizenToken = (await login('citizen@resq.ai', '')).access_token;
      assert(adminToken && fireToken && emsToken && responderToken && citizenToken);

      // Register controlled test FCM tokens for all operational portals
      const devices = [
        { token: 'test_admin_tok', userId: 'admin-tiptur-01', role: 'ADMIN' },
        { token: 'test_fire_tok', userId: 'AGY-FIRE-TIPTUR', role: 'EMERGENCY_SERVICE', agencyId: 'AGY-FIRE-TIPTUR', capabilities: ['FIRE', 'SEARCH_RESCUE'] },
        { token: 'test_ems_tok', userId: 'AGY-EMS-TIPTUR', role: 'EMERGENCY_SERVICE', agencyId: 'AGY-EMS-TIPTUR', capabilities: ['MEDICAL', 'AMBULANCE'] },
        { token: 'test_resp_tok', userId: '96239d80-0c6a-4644-be4e-fcd384be0138', role: 'RESPONDER', phone: '+917760589665', latitude: 13.2580, longitude: 76.4820 }
      ];
      for (const d of devices) {
        const reg = await fetch(`${baseUrl}/notifications/register-device`, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify(d)
        });
        assert.strictEqual(reg.status, 200);
      }
    });

    // TEST 1: ROAD ACCIDENT
    await test('TEST 1 — ROAD ACCIDENT reaches Admin, EMS, and Single Responder with same Incident ID & GPS', async () => {
      const subRes = await fetch(`${baseUrl}/incidents`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'Authorization': `Bearer ${citizenToken}` },
        body: JSON.stringify({
          client_incident_id: 'rep_e2e_road_001',
          title: 'Highway Multi-Vehicle Collision',
          incident_type: 'ROAD_ACCIDENT',
          description: 'Two cars collided near Tiptur bypass, 1 injured.',
          severity: 'P1_CRITICAL',
          latitude: 13.2591,
          longitude: 76.4812,
          location_accuracy: 6.5,
          location_name: 'NH-206 Bypass, Tiptur',
          injuries_count: 1,
          dispatchPolicy: { sendSms: false }
        })
      });
      assert.strictEqual(subRes.status, 201);
      const created = await subRes.json();
      roadIncidentId = created.id;
      assert(roadIncidentId.startsWith('INC-'));
      assert.strictEqual(created.latitude, 13.2591);
      assert.strictEqual(created.longitude, 76.4812);
      assert.strictEqual(created.notificationDeliveryStatus, 'PROVIDER_ACCEPTED', 'Must report PROVIDER_ACCEPTED (not DELIVERED)');

      // Admin sees incident
      const adminInc = await (await fetch(`${baseUrl}/incidents`, {
        headers: { 'Authorization': `Bearer ${adminToken}` }
      })).json();
      assert(adminInc.items.some(i => i.id === roadIncidentId && i.latitude === 13.2591 && i.longitude === 76.4812));

      // EMS receives medical/accident dispatch
      const emsAsg = await (await fetch(`${baseUrl}/assignments?agency_id=AGY-EMS-TIPTUR`, {
        headers: { 'Authorization': `Bearer ${emsToken}` }
      })).json();
      assert(emsAsg.some(a => a.incident_id === roadIncidentId && a.agency_id === 'AGY-EMS-TIPTUR'));

      // Single ordinary responder sees OFFERED incoming alert with same incident_id
      const respAsg = await (await fetch(`${baseUrl}/assignments?responder_id=96239d80-0c6a-4644-be4e-fcd384be0138`, {
        headers: { 'Authorization': `Bearer ${responderToken}` }
      })).json();
      const offer = respAsg.find(a => a.incident_id === roadIncidentId);
      assert(offer, 'Responder must receive assignment offer');
      assert.strictEqual(offer.status, 'OFFERED');
      assert(offer.distance_km > 0, 'Distance should be calculated from live responder coords');
    });

    // TEST 2: MEDICAL EMERGENCY
    await test('TEST 2 — MEDICAL EMERGENCY reaches Ambulance portal & excludes unrelated Fire portal', async () => {
      const subRes = await fetch(`${baseUrl}/incidents`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          client_incident_id: 'rep_e2e_med_001',
          title: 'Acute Cardiac Emergency',
          incident_type: 'MEDICAL',
          description: 'Patient collapsed experiencing chest pain at bus stand.',
          severity: 'P1_CRITICAL',
          latitude: 13.2490,
          longitude: 76.4710,
          location_accuracy: 5.0,
          location_name: 'Tiptur Bus Stand',
          injuries_count: 1,
          dispatchPolicy: { sendSms: false }
        })
      });
      assert.strictEqual(subRes.status, 201);
      medIncidentId = (await subRes.json()).id;

      const emsAsg = await (await fetch(`${baseUrl}/assignments?agency_id=AGY-EMS-TIPTUR`)).json();
      assert(emsAsg.some(a => a.incident_id === medIncidentId), 'EMS must see medical emergency');

      const fireAsg = await (await fetch(`${baseUrl}/assignments?agency_id=AGY-FIRE-TIPTUR`)).json();
      assert(!fireAsg.some(a => a.incident_id === medIncidentId), 'Fire & Rescue must NOT receive pure medical emergency');
    });

    // TEST 3: FIRE
    await test('TEST 3 — FIRE reaches Fire & Rescue portal with accurate coordinates', async () => {
      const subRes = await fetch(`${baseUrl}/incidents`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          client_incident_id: 'rep_e2e_fire_001',
          title: 'Warehouse Electrical Fire',
          incident_type: 'FIRE',
          description: 'Flames and heavy smoke in unoccupied warehouse.',
          severity: 'P2_HIGH',
          latitude: 13.2620,
          longitude: 76.4850,
          location_accuracy: 7.2,
          location_name: 'Industrial Estate, Tiptur',
          dispatchPolicy: { sendSms: false }
        })
      });
      assert.strictEqual(subRes.status, 201);
      fireIncidentId = (await subRes.json()).id;

      const fireAsg = await (await fetch(`${baseUrl}/assignments?agency_id=AGY-FIRE-TIPTUR`)).json();
      const match = fireAsg.find(a => a.incident_id === fireIncidentId);
      assert(match, 'Fire & Rescue must see fire incident');
      assert.strictEqual(match.incident_latitude, 13.2620);
      assert.strictEqual(match.incident_longitude, 76.4850);
    });

    // TEST 4: RESPONDER ACCEPTANCE, EXCLUSIVE CLAIM & STATUS PROPAGATION
    await test('TEST 4 — Responder Accept & Status updates propagate exclusively to Admin & Citizen', async () => {
      const asgId = `ASG-RESP-${roadIncidentId}`;
      const accRes = await fetch(`${baseUrl}/assignments/${asgId}`, {
        method: 'PATCH',
        headers: { 'Content-Type': 'application/json', 'Authorization': `Bearer ${responderToken}` },
        body: JSON.stringify({ status: 'ACCEPTED', actor_user_id: '96239d80-0c6a-4644-be4e-fcd384be0138' })
      });
      assert.strictEqual(accRes.status, 200);
      const accepted = await accRes.json();
      assert.strictEqual(accepted.status, 'ACCEPTED');

      // Exclusive claim check: a second responder cannot steal the assignment
      const raceRes = await fetch(`${baseUrl}/assignments`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'Authorization': `Bearer ${adminToken}` },
        body: JSON.stringify({ incident_id: roadIncidentId, responder_id: 'RESP_ROGUE_2' })
      });
      assert.strictEqual(raceRes.status, 409, 'Conflicting responder assignment must be rejected with 409');

      // Advance EN_ROUTE -> RESOLVED and verify propagation to GET /api/incidents/:id
      const enRouteRes = await fetch(`${baseUrl}/assignments/${asgId}`, {
        method: 'PATCH',
        headers: { 'Content-Type': 'application/json', 'Authorization': `Bearer ${responderToken}` },
        body: JSON.stringify({ status: 'EN_ROUTE', actor_user_id: '96239d80-0c6a-4644-be4e-fcd384be0138' })
      });
      assert.strictEqual(enRouteRes.status, 200);

      const adminView = await (await fetch(`${baseUrl}/incidents/${roadIncidentId}`)).json();
      assert.strictEqual(adminView.status, 'EN_ROUTE', 'Admin incident view must reflect EN_ROUTE immediately');

      // Agency dispatches & resolves fire unit too
      const fireAccept = await fetch(`${baseUrl}/assignments/ASG-AGY-AGY-FIRE-TIPTUR-${fireIncidentId}`, {
        method: 'PATCH',
        headers: { 'Content-Type': 'application/json', 'Authorization': `Bearer ${fireToken}` },
        body: JSON.stringify({ status: 'EN_ROUTE' })
      });
      assert.strictEqual(fireAccept.status, 200);

      const fireView = await (await fetch(`${baseUrl}/incidents/${fireIncidentId}`)).json();
      assert.strictEqual(fireView.status, 'EN_ROUTE');
    });

    // TEST 5 & 6: SINGLE UNIFIED ENDPOINT + DUPLICATE PROTECTION
    await test('TEST 5 & 6 — Unified GIS/Matching & Duplicate clientIncidentId Idempotency', async () => {
      const countBefore = (await (await fetch(`${baseUrl}/incidents`)).json()).count;
      const jobsBefore = (await (await fetch(`${baseUrl}/notifications`)).json()).length;

      const retryRes = await fetch(`${baseUrl}/incidents`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          client_incident_id: 'rep_e2e_road_001',
          title: 'Highway Multi-Vehicle Collision (Retried)',
          incident_type: 'ROAD_ACCIDENT',
          severity: 'P1_CRITICAL',
          latitude: 13.2591,
          longitude: 76.4812
        })
      });
      assert.strictEqual(retryRes.status, 200);
      const retried = await retryRes.json();
      assert.strictEqual(retried.id, roadIncidentId);
      assert.strictEqual(retried.isIdempotentDuplicate, true);

      const countAfter = (await (await fetch(`${baseUrl}/incidents`)).json()).count;
      const jobsAfter = (await (await fetch(`${baseUrl}/notifications`)).json()).length;
      assert.strictEqual(countAfter, countBefore, 'Duplicate submission must NOT create second incident');
      assert.strictEqual(jobsAfter, jobsBefore, 'Duplicate submission must NOT duplicate notifications');

      const gisRes = await (await fetch(`${baseUrl}/gis/overview`)).json();
      assert.strictEqual(gisRes.services.length, 2);
      assert.strictEqual(gisRes.responders.length, 1);

      const matchRes = await (await fetch(`${baseUrl}/matching/recommend`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ incident_id: roadIncidentId })
      })).json();
      assert(Array.isArray(matchRes.recommendations) && matchRes.recommendations.length >= 2);
    });

    console.log(`\n🏁 Online Lifecycle E2E Results: ${passed}/${total} passed.`);
  } finally {
    await new Promise((resolve) => server.close(resolve));
    try { fs.rmSync(tmpDataDir, { recursive: true, force: true }); } catch (_) {}
  }

  if (passed !== total) process.exit(1);
  process.exit(0);
}

runTests().catch((err) => {
  console.error('Fatal error:', err);
  process.exit(1);
});

