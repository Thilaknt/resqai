const assert = require('assert');
const routingService = require('./services/routingService');
const whatsappService = require('./services/whatsappService');
const notificationOrchestrator = require('./services/notificationOrchestrator');
const recipientRegistry = require('./config/recipientRegistry');

async function runTests() {
  console.log('====================================================');
  console.log('🧪 RESQ AI — PHASE 6.0 BACKEND VERIFICATION SUITE');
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
  // 1. WHATSAPP CONFIGURATION GAP & SECURITY AUDIT
  // ====================================================
  console.log('--- 1. WhatsApp Configuration Gap & Meta Cloud API Audit ---');

  test('Missing WhatsApp credentials return exact missing keys', () => {
    const missing = whatsappService.getMissingConfigurations();
    assert(Array.isArray(missing), 'Should return array of missing keys');
    assert(missing.includes('WHATSAPP_API_TOKEN'), 'Should report missing WHATSAPP_API_TOKEN');
    assert(missing.includes('WHATSAPP_PHONE_NUMBER_ID'), 'Should report missing WHATSAPP_PHONE_NUMBER_ID');
    assert.strictEqual(whatsappService.isConfigured(), false, 'isConfigured should be false when keys absent');
  });

  await asyncTest('Unconfigured WhatsApp returns explicitly BLOCKED status (never fake simulation)', async () => {
    const result = await whatsappService.dispatchWhatsApp({
      to: '+917760589665',
      message: 'Test alert',
      incidentId: 'inc_test_101'
    });

    assert.strictEqual(result.status, 'BLOCKED', 'Unconfigured WhatsApp must be strictly BLOCKED');
    assert(result.error.includes('BLOCKED'), 'Error message must clearly identify BLOCKED state');
    assert(Array.isArray(result.activationSteps), 'Must provide exact activation steps');
    assert.strictEqual(result.toMasked, '+91-XXXXX-XX665', 'Must mask recipient phone');
  });

  await asyncTest('WhatsApp strictly blocks emergency shortcodes (112, 100, 911)', async () => {
    const result = await whatsappService.dispatchWhatsApp({
      to: '112',
      message: 'Test alert to 112'
    });
    assert(['FAILED', 'BLOCKED'].includes(result.status), 'Emergency shortcode must be blocked or failed');
    assert(result.error.includes('Safety policy violation'), 'Must state safety policy violation');
  });

  test('WhatsApp webhook challenge verification returns challenge on valid token', () => {
    const challenge = whatsappService.verifyWebhook('subscribe', whatsappService.webhookVerifyToken, 'challenge_code_999');
    assert.strictEqual(challenge, 'challenge_code_999', 'Should return challenge on match');

    const invalid = whatsappService.verifyWebhook('subscribe', 'wrong_token', 'challenge_code_999');
    assert.strictEqual(invalid, null, 'Should return null on mismatch');
  });

  test('WhatsApp webhook delivery receipt advances status to DELIVERED', () => {
    // Manually register an accepted message in ledger for DLR test
    const testWamid = 'wamid.HBgLM...TEST_DLR';
    whatsappService.deliveryLedger.set('test_dlr_key', {
      channel: 'WHATSAPP',
      idempotencyKey: 'test_dlr_key',
      messageId: testWamid,
      status: 'PROVIDER_ACCEPTED',
      toMasked: '+91-XXXXX-XX665'
    });

    const webhookBody = {
      entry: [{
        changes: [{
          value: {
            statuses: [{
              id: testWamid,
              status: 'delivered',
              timestamp: `${Math.floor(Date.now() / 1000)}`
            }]
          }
        }]
      }]
    };

    const webhookResult = whatsappService.processWebhookEvent(webhookBody);
    assert.strictEqual(webhookResult.handled, true, 'Webhook event should be handled');
    assert.strictEqual(webhookResult.processedCount, 1, 'Should have processed 1 status update');

    const updated = whatsappService.deliveryLedger.get('test_dlr_key');
    assert.strictEqual(updated.status, 'DELIVERED', 'Status must advance to DELIVERED upon webhook receipt');
    assert(updated.deliveredAt != null, 'deliveredAt timestamp must be recorded');
  });

  // ====================================================
  // 2. VERIFIED ROAD ROUTING & GIS ADAPTER
  // ====================================================
  console.log('\n--- 2. Verified Road Routing & Geospatial Metrics ---');

  test('Haversine straight-line distance calculates accurately', () => {
    // Distance between Tiptur Fire Station (13.2550, 76.4750) and Tiptur Hospital (13.2600, 76.4900)
    const dist = routingService.calculateHaversineKm(13.2550, 76.4750, 13.2600, 76.4900);
    assert(dist != null, 'Distance should not be null');
    assert(dist > 1.5 && dist < 2.0, `Expected distance ~1.71 km, got ${dist} km`);
  });

  await asyncTest('Invalid coordinates return LOCATION_UNAVAILABLE', async () => {
    const route = await routingService.calculateRoadRoute({
      startLat: 0.0,
      startLng: 0.0,
      destLat: 13.2550,
      destLng: 76.4750
    });
    assert.strictEqual(route.status, 'LOCATION_UNAVAILABLE');
    assert.strictEqual(route.roadDistanceKm, null);
    assert.strictEqual(route.formattedEta, 'LOCATION_UNAVAILABLE');
  });

  await asyncTest('OSRM road route calculates with road distance, ETA, and geometry', async () => {
    // Calculate route between Tiptur stations
    const route = await routingService.calculateRoadRoute({
      startLat: 13.2550,
      startLng: 76.4750,
      destLat: 13.2600,
      destLng: 76.4900
    });

    if (route.status === 'OK') {
      assert(route.roadDistanceKm > 0, 'Road distance should be positive');
      assert(route.durationMinutes > 0, 'Duration should be positive');
      assert(route.formattedEta.includes('min'), 'Formatted ETA should contain minutes');
      assert(route.provider === 'OSRM_DRIVING', 'Provider should be OSRM_DRIVING');
      console.log(`   ℹ️ OSRM Route: ${route.roadDistanceKm} km, ETA: ${route.formattedEta}`);
    } else {
      // In offline/isolated network environments, must report ROUTING_UNAVAILABLE gracefully
      assert.strictEqual(route.status, 'ROUTING_UNAVAILABLE');
      console.log(`   ℹ️ OSRM offline fallback correctly handled: ${route.status} (${route.error})`);
    }
  });

  await asyncTest('All station routes return separate routes and straight-line distances', async () => {
    const incidentLat = 13.2580;
    const incidentLng = 76.4820;

    const stationRoutes = await routingService.calculateAllStationRoutes(incidentLat, incidentLng);
    assert.strictEqual(stationRoutes.length, 4, 'Should compute routes for all 4 emergency stations');

    for (const s of stationRoutes) {
      assert(s.agencyId != null, 'Station agencyId required');
      assert(s.straightLineDistance.distanceKm != null, 'Straight-line distance required');
      assert.strictEqual(s.straightLineDistance.measurement, 'STRAIGHT_LINE_HAVERSINE');
      assert(s.roadRoute != null, 'Road route object required');
      assert(['OK', 'ROUTING_UNAVAILABLE'].includes(s.roadRoute.status), `Invalid road route status: ${s.roadRoute.status}`);
      assert(s.contactPhoneMasked.includes('XXXXX'), 'Phone number must be masked');
    }
  });

  // ====================================================
  // 3. OPERATIONAL DISPATCH & LIFECYCLE SEPARATION
  // ====================================================
  console.log('\n--- 3. Operational Dispatch Lifecycle & Escalation ---');

  const testIncident = {
    id: `inc_phase6_${Date.now()}`,
    clientIncidentId: `cli_p6_${Date.now()}`,
    incidentType: 'FIRE',
    severity: 'P1_CRITICAL',
    description: 'Commercial complex fire with smoke and 2 trapped people',
    locationName: 'Tiptur Market Square',
    latitude: 13.2570,
    longitude: 76.4780,
    trappedPeopleCount: 2,
    injuriesCount: 1
  };

  let distRecord;

  await asyncTest('Incident distribution initializes lifecycle to NOTIFIED with separated assignment', async () => {
    distRecord = await notificationOrchestrator.distributeIncident({
      incident: testIncident,
      contactPhone: '+917760589665'
    });

    assert.strictEqual(distRecord.lifecycleState, 'NOTIFIED');
    assert.strictEqual(distRecord.assignment.status, 'UNASSIGNED', 'Notification must NOT automatically assign responder');
    assert.strictEqual(distRecord.assignment.assignedResponderId, null);
    assert(distRecord.lifecycleHistory.length >= 3, 'Must have recorded INCIDENT_REPORTED, TRIAGED, NOTIFIED');
    assert.strictEqual(distRecord.channels.whatsapp.status, 'BLOCKED', 'WhatsApp must be BLOCKED due to unconfigured keys');
  });

  test('Responder acknowledgment transitions lifecycle to ACKNOWLEDGED', () => {
    const ackRecord = notificationOrchestrator.acknowledgeIncident(testIncident.id, 'RESP_TIPTUR_01');
    assert.strictEqual(ackRecord.responderAcknowledgment.status, 'ACKNOWLEDGED');
    assert.strictEqual(ackRecord.responderAcknowledgment.acknowledgedBy, 'RESP_TIPTUR_01');
    assert.strictEqual(ackRecord.lifecycleState, 'ACKNOWLEDGED');
  });

  test('Explicit responder assignment transitions state to ASSIGNED', () => {
    const assignedRecord = notificationOrchestrator.assignResponder(testIncident.id, 'RESP_TIPTUR_01');
    assert.strictEqual(assignedRecord.assignment.status, 'ASSIGNED');
    assert.strictEqual(assignedRecord.assignment.assignedResponderId, 'RESP_TIPTUR_01');
    assert.strictEqual(assignedRecord.lifecycleState, 'ASSIGNED');
  });

  test('Responder decline records decline reason and escalates to admin', () => {
    const incidentId2 = `inc_decline_${Date.now()}`;
    // Initialize record
    notificationOrchestrator.orchestratorLedger.set(incidentId2, {
      incidentId: incidentId2,
      triage: { incidentType: 'FIRE', triageRationale: 'Fire emergency' },
      lifecycleState: 'NOTIFIED',
      assignment: { status: 'UNASSIGNED', assignedResponderId: null, declinedResponders: [] },
      responderAcknowledgment: { status: 'AWAITING_ACKNOWLEDGMENT', escalated: false },
      guidance: null
    });

    const declinedRecord = notificationOrchestrator.declineIncident(incidentId2, 'RESP_BUSY_02', 'Vehicle breakdown en route');
    assert.strictEqual(declinedRecord.assignment.status, 'DECLINED');
    assert.strictEqual(declinedRecord.responderAcknowledgment.status, 'DECLINED_ESCALATED');
    assert.strictEqual(declinedRecord.responderAcknowledgment.escalated, true);
    assert(declinedRecord.responderAcknowledgment.escalationReason.includes('Vehicle breakdown'));
    assert(declinedRecord.guidance != null, 'Must attach emergency safety guidance upon decline escalation');
  });

  test('Lifecycle progression advances through EN_ROUTE, ARRIVED, RESPONDING, RESOLVED', () => {
    const incId = testIncident.id;

    const r1 = notificationOrchestrator.updateLifecycleState(incId, 'EN_ROUTE', { actor: 'RESP_TIPTUR_01' });
    assert.strictEqual(r1.lifecycleState, 'EN_ROUTE');

    const r2 = notificationOrchestrator.updateLifecycleState(incId, 'ARRIVED', { actor: 'RESP_TIPTUR_01' });
    assert.strictEqual(r2.lifecycleState, 'ARRIVED');

    const r3 = notificationOrchestrator.updateLifecycleState(incId, 'RESPONDING', { actor: 'RESP_TIPTUR_01' });
    assert.strictEqual(r3.lifecycleState, 'RESPONDING');

    const r4 = notificationOrchestrator.updateLifecycleState(incId, 'RESOLVED', { actor: 'ADMIN', notes: 'Fire extinguished' });
    assert.strictEqual(r4.lifecycleState, 'RESOLVED');

    assert.throws(() => {
      notificationOrchestrator.updateLifecycleState(incId, 'NON_EXISTENT_STATE');
    }, /Invalid lifecycle state/);
  });

  test('Timeout escalation attaches immediate life-safety guidance', () => {
    const timeoutIncId = `inc_timeout_${Date.now()}`;
    notificationOrchestrator.orchestratorLedger.set(timeoutIncId, {
      incidentId: timeoutIncId,
      triage: { incidentType: 'FIRE', triageRationale: 'Structural fire' },
      lifecycleState: 'NOTIFIED',
      responderAcknowledgment: { status: 'AWAITING_ACKNOWLEDGMENT', escalated: false },
      guidance: null
    });

    const escalated = notificationOrchestrator.escalateIncident(timeoutIncId, '60-second responder acknowledgment timeout');
    assert.strictEqual(escalated.responderAcknowledgment.status, 'TIMEOUT_ESCALATED');
    assert.strictEqual(escalated.responderAcknowledgment.escalated, true);
    assert(escalated.guidance != null, 'Guidance must be attached on escalation');
    assert.strictEqual(escalated.guidance.matchedProtocol, 'FIRE');
  });

  // ====================================================
  // 4. SECURITY & LOG MASKING AUDIT
  // ====================================================
  console.log('\n--- 4. Security & Privacy Audit ---');

  test('Phone numbers are masked in logs and records', () => {
    assert.strictEqual(recipientRegistry.maskPhone('+917760589665'), '+91-XXXXX-XX665');
    assert.strictEqual(recipientRegistry.maskPhone('9876543210'), '+91-XXXXX-XX210');
  });

  test('Emergency shortcodes are strictly identified as disallowed', () => {
    assert(recipientRegistry.isEmergencyShortcode('112'));
    assert(recipientRegistry.isEmergencyShortcode('100'));
    assert(recipientRegistry.isEmergencyShortcode('101'));
    assert(recipientRegistry.isEmergencyShortcode('911'));
    assert(!recipientRegistry.isEmergencyShortcode('+917760589665'));
  });

  console.log('\n====================================================');
  console.log(`🏁 RESULT: ${passed}/${total} TESTS PASSED`);
  console.log('====================================================\n');

  if (passed !== total) {
    process.exit(1);
  }
}

runTests();
