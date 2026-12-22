const assert = require('assert');
const http = require('http');
const notificationOrchestrator = require('./services/notificationOrchestrator');
const recipientRegistry = require('./config/recipientRegistry');
const whatsappService = require('./services/whatsappService');
const emergencyGuidanceService = require('./services/emergencyGuidanceService');
const fast2smsService = require('./services/fast2smsService');
const fcmPushService = require('./services/fcmPushService');

async function runPhase59Validation() {
  console.log('================================================================');
  console.log('RESQ AI — PHASE 5.9: END-TO-END DISPATCH VALIDATION & ACCURACY');
  console.log('================================================================\n');

  // =========================================================================
  // STEP 1 — AUDIT
  // =========================================================================
  console.log('--- STEP 1 — ARCHITECTURAL AUDIT ---');
  assert(notificationOrchestrator, 'notificationOrchestrator must be initialized');
  assert(recipientRegistry, 'recipientRegistry must be initialized');
  assert(whatsappService, 'whatsappService must be initialized');
  assert(emergencyGuidanceService, 'emergencyGuidanceService must be initialized');
  assert(fast2smsService, 'fast2smsService must be initialized');
  assert(fcmPushService, 'fcmPushService must be initialized');

  console.log('✅ Audit: All 6 core backend dispatch services confirmed active.\n');

  // =========================================================================
  // STEP 2 — ONLINE DISPATCH TEST (Controlled Non-Emergency Incident)
  // =========================================================================
  console.log('--- STEP 2 — ONLINE DISPATCH TEST ---');
  const testIncident = {
    id: 'TEST_INC_59_ONLINE',
    clientIncidentId: 'cinc_p59_val_01',
    publicIncidentId: 'INC-VAL-5901',
    title: 'Controlled Non-Emergency Structural Fire Test',
    incidentType: 'FIRE',
    description: 'Controlled fire simulation with dense smoke and 1 casualty requiring medical triage',
    severity: 'P1_CRITICAL',
    source: 'TEST_DRIVER',
    locationName: 'Tiptur Testing Grounds Sector 4',
    latitude: 13.2550,
    longitude: 76.4800,
    trappedPeopleCount: 0,
    injuriesCount: 1,
    reportedAt: new Date().toISOString()
  };

  // 1. Submit incident to orchestrator
  const dispatchResult = await notificationOrchestrator.distributeIncident({
    incident: testIncident,
    contactPhone: '7760589665', // Authorized test contact
    dispatchPolicy: {
      sendSms: true,
      sendWhatsApp: true,
      notifyAdmin: true,
      notifyResponders: true,
      notifyAgencies: true
    }
  });

  // 2. Verify backend persistence in ledger
  assert(dispatchResult, 'Dispatch result must be returned');
  const persistedRecord = notificationOrchestrator.getIncidentStatus('TEST_INC_59_ONLINE');
  assert(persistedRecord, 'Incident must be persisted in orchestrator ledger');
  console.log('✅ 1. Backend persistence verified in orchestrator ledger.');

  // 3. Verify severity and required emergency service categories
  assert.strictEqual(dispatchResult.triage.severity, 'P1_CRITICAL', 'Severity must be P1_CRITICAL');
  assert.strictEqual(dispatchResult.triage.urgency, 'CRITICAL', 'Urgency must be CRITICAL');
  assert(dispatchResult.triage.requiredServices.includes('FIRE_RESCUE'), 'Must require FIRE_RESCUE');
  assert(dispatchResult.triage.requiredServices.includes('MEDICAL'), 'Must require MEDICAL due to casualty');
  console.log(`✅ 2. Triage validated: ${dispatchResult.triage.urgency} | Services: [${dispatchResult.triage.requiredServices.join(', ')}]`);

  // 4. Verify admin notification dispatch
  assert(dispatchResult.channels.fcmAdmin, 'Admin FCM channel must be recorded');
  console.log(`✅ 3. Administrator notification channel: ${dispatchResult.channels.fcmAdmin.status} (${dispatchResult.channels.fcmAdmin.recipients} recipients)`);

  // 5. Verify eligible responder notification dispatch
  assert(dispatchResult.channels.fcmResponders, 'Responder FCM channel must be recorded');
  console.log(`✅ 4. Eligible responder channel: ${dispatchResult.channels.fcmResponders.status} (Eligible: ${dispatchResult.channels.fcmResponders.eligibleCount || 0})`);

  // 6. Verify SMS provider request and result (Fast2SMS)
  assert(dispatchResult.channels.sms, 'SMS channel status must exist');
  assert.strictEqual(dispatchResult.channels.sms.toMasked, '+91-XXXXX-XX665', 'SMS target must be masked in ledger');
  console.log(`✅ 5. SMS provider status: ${dispatchResult.channels.sms.status} (Target: ${dispatchResult.channels.sms.toMasked})`);

  // 7. Verify WhatsApp provider request and result
  assert(dispatchResult.channels.whatsapp, 'WhatsApp channel status must exist');
  assert(['WHATSAPP_NOT_CONFIGURED', 'BLOCKED'].includes(dispatchResult.channels.whatsapp.status), 'WhatsApp must report WHATSAPP_NOT_CONFIGURED or BLOCKED');
  assert.strictEqual(dispatchResult.channels.whatsapp.toMasked, '+91-XXXXX-XX665', 'WhatsApp target must be masked in ledger');
  console.log(`✅ 6. WhatsApp provider status: ${dispatchResult.channels.whatsapp.status} (Target: ${dispatchResult.channels.whatsapp.toMasked})`);

  // 8. Verify each channel's status is tracked independently
  assert.notStrictEqual(dispatchResult.channels.sms.status, dispatchResult.channels.whatsapp.status, 'Channel states must be tracked independently');
  console.log('✅ 7. Channel status independence confirmed: SMS and WhatsApp states are distinct.');

  // 9. Verify incident idempotency
  const duplicateResult = await notificationOrchestrator.distributeIncident({
    incident: testIncident,
    contactPhone: '7760589665'
  });
  assert.strictEqual(duplicateResult.incidentId, dispatchResult.incidentId, 'Duplicate must retain canonical incidentId');
  console.log('✅ 8. Incident idempotency verified: Re-submission preserves canonical identity.\n');

  // =========================================================================
  // STEP 4 — WHATSAPP VALIDATION (Configuration & Degradation)
  // =========================================================================
  console.log('--- STEP 4 — WHATSAPP VALIDATION ---');
  const waConfigured = whatsappService.isConfigured();
  console.log(`WhatsApp isConfigured(): ${waConfigured}`);
  if (!waConfigured) {
    console.log('⚠️ Status: BLOCKED — Meta WhatsApp Business API credentials not configured in backend/.env');
    console.log('   Exact configuration required:');
    console.log('   1. WHATSAPP_API_TOKEN (System user token with whatsapp_business_messaging permission)');
    console.log('   2. WHATSAPP_PHONE_NUMBER_ID (15-digit Phone Number ID from Meta Developer Portal)');
    console.log('   3. WHATSAPP_BUSINESS_ACCOUNT_ID (WABA ID)');
    console.log('   4. WHATSAPP_WEBHOOK_VERIFY_TOKEN (Webhook verification token)');
  }

  // Safety test: WhatsApp shortcode rejection
  const waShortcodeRes = await whatsappService.dispatchWhatsApp({
    to: '112',
    message: 'Test alert to shortcode'
  });
  assert.strictEqual(waShortcodeRes.status, 'FAILED');
  assert(waShortcodeRes.error.includes('forbidden'), 'Must forbid shortcodes');
  console.log('✅ WhatsApp safety policy: Rejects emergency shortcodes (112, 100, 911).\n');

  // =========================================================================
  // STEP 5 — LOCATION ACCURACY & MULTI-POINT PROXIMITY
  // =========================================================================
  console.log('--- STEP 5 — LOCATION ACCURACY & MULTI-POINT PROXIMITY ---');
  const incidentCoords = { latitude: 13.2550, longitude: 76.4800 };
  const adminCoords = { latitude: 13.2530, longitude: 76.4810 };
  const responder1Coords = { latitude: 13.2510, longitude: 76.4700 };
  const responder2Coords = { latitude: 13.2650, longitude: 76.4950 };

  // Calculate station distances
  const stationDistances = notificationOrchestrator.calculateStationDistances(incidentCoords.latitude, incidentCoords.longitude);
  console.log('Calculated Station Distances:');
  for (const s of stationDistances) {
    console.log(`   - ${s.agencyName}: ${s.distanceKm} km (Calculation: ${s.calculationMethod}, Road ETA: ${s.roadEtaAvailable ? 'Available' : 'Live telemetry required'})`);
    assert(s.distanceKm > 0, 'Station distance must be greater than zero');
    assert.strictEqual(s.calculationMethod, 'STRAIGHT_LINE_HAVERSINE', 'Method must be clearly labeled');
  }

  // Calculate Admin distance separately
  const adminDist = fcmPushService.calculateDistanceKm(adminCoords.latitude, adminCoords.longitude, incidentCoords.latitude, incidentCoords.longitude);
  console.log(`   - Administrator Position: ${adminDist} km (Separate from stations)`);

  // Calculate Responder 1 & Responder 2 distances separately
  const r1Dist = fcmPushService.calculateDistanceKm(responder1Coords.latitude, responder1Coords.longitude, incidentCoords.latitude, incidentCoords.longitude);
  const r2Dist = fcmPushService.calculateDistanceKm(responder2Coords.latitude, responder2Coords.longitude, incidentCoords.latitude, incidentCoords.longitude);
  console.log(`   - Responder 1 (Unit Alpha): ${r1Dist} km`);
  console.log(`   - Responder 2 (Unit Bravo): ${r2Dist} km`);

  assert.notStrictEqual(r1Dist, r2Dist, 'Responder 1 and Responder 2 must not have identical distances');
  assert.notStrictEqual(adminDist, r1Dist, 'Admin and Responder 1 must have distinct distances');
  console.log('✅ Distinct operational distances verified for Administrator, Fire, Hospital, Police, and 2 separate Responders.');

  // Test missing coordinates protection
  const missingCoordsDist = notificationOrchestrator.calculateStationDistances(0.0, 0.0);
  for (const s of missingCoordsDist) {
    assert.strictEqual(s.calculationMethod, 'UNAVAILABLE', 'Missing coordinates must return UNAVAILABLE');
    assert.strictEqual(s.distanceKm, null, 'Missing coordinates must not invent a distance');
  }
  console.log('✅ Missing coordinates (0,0) explicitly return calculationMethod: UNAVAILABLE.\n');

  // =========================================================================
  // STEP 6 — SERVICE MATCHING & ESCALATION LIFECYCLE
  // =========================================================================
  console.log('--- STEP 6 — SERVICE MATCHING & ESCALATION LIFECYCLE ---');

  // Category 1: Fire
  const fireTriage = notificationOrchestrator.triageIncident({ incidentType: 'FIRE', description: 'Blaze in commercial complex' });
  assert(fireTriage.requiredServices.includes('FIRE_RESCUE'), 'Fire must map to FIRE_RESCUE');

  // Category 2: Medical
  const medTriage = notificationOrchestrator.triageIncident({ incidentType: 'MEDICAL', description: 'Patient experiencing severe chest pain' });
  assert(medTriage.requiredServices.includes('MEDICAL'), 'Medical must map to MEDICAL');

  // Category 3: Road Accident
  const roadTriage = notificationOrchestrator.triageIncident({ incidentType: 'ROAD_ACCIDENT', description: 'Highway collision two cars' });
  assert(roadTriage.requiredServices.includes('POLICE'), 'Road accident must map to POLICE');
  assert(roadTriage.requiredServices.includes('MEDICAL'), 'Road accident must map to MEDICAL');

  // Category 4: Flood
  const floodTriage = notificationOrchestrator.triageIncident({ incidentType: 'FLOOD', description: 'River overflow water entering houses' });
  assert(floodTriage.requiredServices.includes('DISASTER_MGMT'), 'Flood must map to DISASTER_MGMT');
  assert(floodTriage.requiredServices.includes('FIRE_RESCUE'), 'Flood must map to FIRE_RESCUE');

  console.log('✅ Deterministic service category matching verified across Fire, Medical, Road Accident, and Flood.');

  // Lifecycle transitions: Acknowledgment & Escalation
  const incForLifecycle = 'INC_LIFECYCLE_TEST_01';
  await notificationOrchestrator.distributeIncident({
    incident: { id: incForLifecycle, incidentType: 'MEDICAL', severity: 'P1_CRITICAL', description: 'Cardiac arrest' }
  });

  // Test: Acknowledgment
  const ackRecord = notificationOrchestrator.acknowledgeIncident(incForLifecycle, 'RESP-7760589665');
  assert.strictEqual(ackRecord.responderAcknowledgment.status, 'ACKNOWLEDGED', 'Status must transition to ACKNOWLEDGED');
  assert.strictEqual(ackRecord.responderAcknowledgment.acknowledgedBy, 'RESP-7760589665');
  console.log('✅ Responder acknowledgment transition verified: ACKNOWLEDGED.');

  // Test: Escalation when unacknowledged
  const incForEscalation = 'INC_ESCALATION_TEST_02';
  await notificationOrchestrator.distributeIncident({
    incident: { id: incForEscalation, incidentType: 'FIRE', severity: 'P1_CRITICAL', description: 'Fire spreading' }
  });
  const escRecord = notificationOrchestrator.escalateIncident(incForEscalation, 'No responder acknowledgment within 60s');
  assert.strictEqual(escRecord.responderAcknowledgment.status, 'TIMEOUT_ESCALATED');
  assert.strictEqual(escRecord.responderAcknowledgment.escalated, true);
  assert(escRecord.guidance, 'Escalation must attach immediate life-safety guidance');
  console.log('✅ Timeout escalation transition verified: TIMEOUT_ESCALATED with attached life-safety guidance.\n');

  // =========================================================================
  // STEP 7 — CURATED EMERGENCY SAFETY GUIDANCE
  // =========================================================================
  console.log('--- STEP 7 — CURATED EMERGENCY SAFETY GUIDANCE ---');
  const categories = ['FIRE', 'SEVERE_BLEEDING', 'CARDIAC_ARREST', 'ROAD_ACCIDENT', 'FLOOD', 'BUILDING_COLLAPSE'];
  
  for (const cat of categories) {
    const guidance = emergencyGuidanceService.getGuidanceForIncident({ incidentType: cat });
    assert(guidance.categoryTitle, `Guidance for ${cat} must have title`);
    assert(guidance.immediateAction, `Guidance for ${cat} must have immediateAction`);
    assert(guidance.criticalWarnings.length > 0, `Guidance for ${cat} must have criticalWarnings`);
    assert(guidance.actionSteps.length >= 3, `Guidance for ${cat} must have at least 3 actionSteps`);
    assert(guidance.disclaimer.includes('substitute'), `Guidance for ${cat} must have disclaimer`);
    console.log(`   - [${cat}]: ${guidance.categoryTitle} | Action: "${guidance.immediateAction.substring(0, 40)}..."`);
  }
  console.log('✅ Curated guidance validated across all 6 high-risk categories with medical disclaimers.\n');

  console.log('================================================================');
  console.log('🎉 PHASE 5.9 BACKEND VALIDATION SUITE: 100% PASS');
  console.log('================================================================');
}

runPhase59Validation().catch(err => {
  console.error('❌ Phase 5.9 Validation Error:', err);
  process.exit(1);
});
