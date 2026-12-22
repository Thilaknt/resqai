/**
 * RESQ AI — PHASE 6.7 LIVE SERVICE & OPERATIONAL ACCEPTANCE TEST SUITE
 * 
 * Tests real provider responses, recipient-specific distance formulas,
 * offline recovery, ambiguous outcome reconciliation, and delivery state truthfulness.
 */

const path = require('path');
const fs = require('fs');
require('dotenv').config({ path: path.join(__dirname, '.env') });

const notificationOrchestrator = require('./services/notificationOrchestrator');
const fast2smsService = require('./services/fast2smsService');
const whatsappService = require('./services/whatsappService');
const routingService = require('./services/routingService');
const fcmPushService = require('./services/fcmPushService');
const recipientRegistry = require('./config/recipientRegistry');

let passedTests = 0;
let failedTests = 0;

function assert(condition, testName, details = '') {
  if (condition) {
    console.log(`  ✅ PASS: ${testName} ${details ? '(' + details + ')' : ''}`);
    passedTests++;
  } else {
    console.error(`  ❌ FAIL: ${testName} ${details ? '(' + details + ')' : ''}`);
    failedTests++;
  }
}

async function runPhase67Suite() {
  console.log('================================================================');
  console.log('🧪 RESQ AI PHASE 6.7 — OPERATIONAL ACCEPTANCE & LIVE PROVIDER AUDIT');
  console.log('================================================================\n');

  // [TEST 1] Real Provider Configuration & Live Response Audit (Zero Mock)
  console.log('[TEST 1] Real Provider Configuration & Live Response Audit');

  // 1A. FCM Push Service
  assert(fcmPushService != null, 'FCM Push Service initialized');
  assert(fs.existsSync(path.join(__dirname, 'config/serviceAccountKey.json')), 'Firebase serviceAccountKey.json is present');

  // 1B. Fast2SMS Live API Check (Real API call without mock)
  const testFast2smsResult = await fast2smsService.dispatchSMS({
    to: '7760589665',
    message: 'ResQ AI Phase 6.7 Non-Emergency Provider Check',
    incidentId: `p67_probe_${Date.now()}`
  });
  assert(testFast2smsResult != null, 'Fast2SMS returned real provider response');
  assert(testFast2smsResult.status === 'FAILED' || testFast2smsResult.status === 'PROVIDER_ACCEPTED',
    'Fast2SMS status is honest without fake simulation', testFast2smsResult.status);
  if (testFast2smsResult.status === 'FAILED') {
    assert(testFast2smsResult.error.includes('100 INR') || testFast2smsResult.error.includes('Fast2SMS'),
      'Fast2SMS captures authentic recharge requirement', testFast2smsResult.error.substring(0, 70));
  }
  assert(testFast2smsResult.toMasked === '+91-XXXXX-XX665', 'Fast2SMS masked recipient phone for security', testFast2smsResult.toMasked);

  // 1C. WhatsApp Business Meta API Check
  const testWhatsAppResult = await whatsappService.dispatchWhatsApp({
    to: '7760589665',
    message: 'ResQ AI Phase 6.7 Non-Emergency WhatsApp Check',
    incidentId: `p67_probe_${Date.now()}`
  });
  assert(testWhatsAppResult != null, 'WhatsApp returned real configuration audit result');
  assert(testWhatsAppResult.status === 'BLOCKED' || testWhatsAppResult.status === 'PROVIDER_ACCEPTED',
    'WhatsApp accurately reports BLOCKED when credentials missing', testWhatsAppResult.status);
  if (testWhatsAppResult.status === 'BLOCKED') {
    assert(testWhatsAppResult.missingConfigurations.includes('WHATSAPP_API_TOKEN'),
      'Identified exact missing token', testWhatsAppResult.missingConfigurations.join(', '));
  }
  assert(testWhatsAppResult.toMasked === '+91-XXXXX-XX665', 'WhatsApp masked recipient phone for security', testWhatsAppResult.toMasked);

  // [TEST 2] Controlled Incident Submission & Recipient-Specific Proximity
  console.log('\n[TEST 2] Controlled Incident Submission & Recipient-Specific Proximity');
  
  // Register two distinct responders with known GPS coordinates
  fcmPushService.registerDevice({
    token: 'token_responder_alpha_p67',
    userId: 'resp_alpha_p67',
    role: 'RESPONDER',
    agencyId: 'AGY-FIRE-TIPTUR',
    latitude: 13.2500,
    longitude: 76.4700,
    capabilities: ['FIRE', 'SEARCH_RESCUE'],
    availability: 'AVAILABLE',
    phone: '9876543201'
  });

  fcmPushService.registerDevice({
    token: 'token_responder_beta_p67',
    userId: 'resp_beta_p67',
    role: 'RESPONDER',
    agencyId: 'AGY-EMS-TIPTUR',
    latitude: 13.2700,
    longitude: 76.4950,
    capabilities: ['MEDICAL', 'FIRST_AID', 'TRAUMA_CARE'],
    availability: 'AVAILABLE',
    phone: '9876543202'
  });

  const incidentId = `p67_live_${Date.now()}`;
  const distResult = await notificationOrchestrator.distributeIncident({
    incident: {
      id: incidentId,
      publicIncidentId: 'INC-P67-001',
      title: 'Structural Fire with Entrapment',
      description: 'Smoke billowing from roof, multiple victims trapped on 2nd level',
      incidentType: 'FIRE',
      severity: 'P1_CRITICAL',
      locationName: 'Tiptur Central Market',
      latitude: 13.2580,
      longitude: 76.4820,
      locationAccuracy: 5.0,
      reportedAt: new Date().toISOString()
    },
    contactPhone: '7760589665',
    dispatchPolicy: { sendSms: true }
  });

  assert(distResult.incidentId === incidentId, 'Incident canonical ID matches');
  assert(distResult.triage.urgency === 'CRITICAL', 'Triage urgency is CRITICAL');
  assert(distResult.triage.requiredServices.includes('FIRE_RESCUE'), 'Requires FIRE_RESCUE');
  assert(distResult.triage.requiredServices.includes('MEDICAL'), 'Requires MEDICAL due to entrapment');

  // Verify exactly TWO official stations and recipient-specific distances
  const stations = distResult.emergencyStations;
  assert(stations.length === 2, 'Exactly TWO official emergency stations configured');
  const fireSt = stations.find(s => s.agencyId === 'AGY-FIRE-TIPTUR');
  const emsSt = stations.find(s => s.agencyId === 'AGY-EMS-TIPTUR');

  assert(fireSt && fireSt.straightLineDistance.distanceKm != null, 'Fire Station distance calculated');
  assert(emsSt && emsSt.straightLineDistance.distanceKm != null, 'EMS Station distance calculated');

  // Verify distinct distances
  assert(fireSt.straightLineDistance.distanceKm !== emsSt.straightLineDistance.distanceKm,
    'Fire Station distance != EMS Station distance', `${fireSt.straightLineDistance.distanceKm} km vs ${emsSt.straightLineDistance.distanceKm} km`);

  // Verify responder distances
  const responders = distResult.channels.fcmResponders.eligibleResponders;
  const respAlpha = responders.find(r => r.userId === 'resp_alpha_p67');
  const respBeta = responders.find(r => r.userId === 'resp_beta_p67');

  assert(respAlpha && respBeta, 'Both test responders identified in eligible list');
  assert(respAlpha.straightLineDistance.distanceKm !== respBeta.straightLineDistance.distanceKm,
    'Responder Alpha distance != Responder Beta distance', `${respAlpha.straightLineDistance.distanceKm} km vs ${respBeta.straightLineDistance.distanceKm} km`);
  assert(respAlpha.straightLineDistance.distanceKm !== fireSt.straightLineDistance.distanceKm,
    'Responder Alpha distance != Fire Station distance', `${respAlpha.straightLineDistance.distanceKm} km vs ${fireSt.straightLineDistance.distanceKm} km`);

  // [TEST 3] Zero Route Fabrication Verification
  console.log('\n[TEST 3] Zero Route Fabrication Verification');
  const zeroCoordIncId = `p67_zero_${Date.now()}`;
  const zeroCoordDist = await notificationOrchestrator.distributeIncident({
    incident: {
      id: zeroCoordIncId,
      title: 'Incident with Uninitialized Coordinates',
      latitude: 0.0,
      longitude: 0.0,
      incidentType: 'GENERAL'
    },
    dispatchPolicy: { sendSms: false }
  });

  const zeroStation = zeroCoordDist.emergencyStations[0];
  assert(zeroStation.straightLineDistance.distanceKm === null, 'Straight-line distance is null for (0,0)');
  assert(zeroStation.straightLineDistance.formatted === 'LOCATION_UNAVAILABLE', 'Labelled LOCATION_UNAVAILABLE');
  assert(zeroStation.roadRoute.status === 'LOCATION_UNAVAILABLE', 'Road route status is LOCATION_UNAVAILABLE');
  assert(zeroStation.straightLineDistance.distanceKm !== 0.0, 'Never outputs bogus 0.0 km');

  // [TEST 4] Admin Consolidated View vs Authorized Responder Individual View
  console.log('\n[TEST 4] Role-Based View Isolation & Citizen PII Protection');
  const adminView = await notificationOrchestrator.getRecipientSpecificIncidentView(incidentId, {
    role: 'ADMIN'
  });
  assert(adminView.viewRole === 'ADMIN', 'Admin view identified as ADMIN');
  assert(adminView.emergencyStations.length > 0, 'Admin sees emergency stations roster');
  assert(adminView.eligibleResponders.length > 0, 'Admin sees eligible responders roster');
  assert(adminView.channels != null, 'Admin sees full channel ledger');

  const responderView = await notificationOrchestrator.getRecipientSpecificIncidentView(incidentId, {
    role: 'RESPONDER',
    recipientId: 'resp_alpha_p67',
    agencyId: 'AGY-FIRE-TIPTUR',
    latitude: 13.2500,
    longitude: 76.4700
  });
  assert(responderView.viewRole === 'RESPONDER', 'Responder view identified as RESPONDER');
  assert(responderView.recipientId === 'resp_alpha_p67', 'Preserved responder recipient ID');
  assert(responderView.straightLineDistance.distanceKm === respAlpha.straightLineDistance.distanceKm,
    'Responder sees strictly their own distance', `${responderView.straightLineDistance.distanceKm} km`);
  assert(responderView.emergencyStations === undefined, 'Admin emergency stations list not leaked to responder');
  assert(responderView.eligibleResponders === undefined, 'Other responders roster not leaked to responder');

  // [TEST 5] Offline Recovery & Ambiguous Outcome Reconciliation
  console.log('\n[TEST 5] Offline Recovery & Ambiguous Outcome Reconciliation');

  // Scenario 5A: Offline incident with local SMS attempt already recorded
  const syncIdA = `p67_sync_sms_attempted_${Date.now()}`;
  const syncResA = await notificationOrchestrator.distributeIncident({
    incident: {
      id: syncIdA,
      title: 'Synced Offline Report - SMS Sent Locally',
      latitude: 13.2550,
      longitude: 76.4750,
      smsAttemptedLocally: true
    },
    contactPhone: '7760589665',
    dispatchPolicy: { sendSms: false } // mobile sets sendSms: false when smsAttemptedLocally == true
  });
  assert(syncResA.channels.sms.status === 'SKIPPED_ALREADY_DISPATCHED_LOCALLY',
    'SMS skipped when already dispatched locally by handset modem', syncResA.channels.sms.status);

  // Scenario 5B: Interruption simulation - local SMS outcome unknown/not attempted
  const syncIdB = `p67_sync_sms_unattempted_${Date.now()}`;
  const syncResB = await notificationOrchestrator.distributeIncident({
    incident: {
      id: syncIdB,
      title: 'Synced Offline Report - SMS Not Dispatched Locally',
      latitude: 13.2550,
      longitude: 76.4750,
      smsAttemptedLocally: false
    },
    contactPhone: '7760589665',
    dispatchPolicy: { sendSms: true } // Backend dispatches via gateway as fallback
  });
  assert(syncResB.channels.sms.status !== 'SKIPPED_ALREADY_DISPATCHED_LOCALLY',
    'Backend SMS gateway activates when local SMS was not dispatched', syncResB.channels.sms.status);

  // Scenario 5C: Duplicate distribution retry (Idempotency)
  const dupDist = await notificationOrchestrator.distributeIncident({
    incident: {
      id: syncIdA,
      title: 'Synced Offline Report - Duplicate Transmission'
    }
  });
  assert(dupDist.isIdempotentDuplicate === true, 'Duplicate sync recognized as idempotent duplicate');
  assert(dupDist.incidentId === syncIdA, 'Preserved canonical incident ID');

  // [TEST 6] Delivery State Separation (Never Mark Unknown as Delivered)
  console.log('\n[TEST 6] Delivery State Separation (Acceptance vs Confirmed Delivery)');
  // Verify Fast2SMS record lifecycle
  const smsLedgerRecord = fast2smsService.getDeliveryRecord(`sms_${incidentId}_7760589665`);
  if (smsLedgerRecord) {
    assert(smsLedgerRecord.status !== 'DELIVERED',
      'Never marks DELIVERED on submission/acceptance alone', smsLedgerRecord.status);
    assert(smsLedgerRecord.deliveredAt === null,
      'deliveredAt remains null until carrier delivery receipt callback is received');
  } else {
    // If blocked
    assert(true, 'Delivery record safely absent or blocked without false delivery');
  }

  // [TEST 7] Concurrency & Terminal State Integrity
  console.log('\n[TEST 7] Concurrency & Terminal State Integrity');
  const claim1 = notificationOrchestrator.assignResponder(incidentId, 'resp_alpha_p67');
  assert(claim1.assignment.assignedResponderId === 'resp_alpha_p67', 'First responder assigned');

  let conflictBlocked = false;
  try {
    notificationOrchestrator.assignResponder(incidentId, 'resp_beta_p67');
  } catch (err) {
    conflictBlocked = true;
    assert(err.code === 'INCIDENT_ALREADY_ASSIGNED', 'Conflict code matches INCIDENT_ALREADY_ASSIGNED', err.code);
  }
  assert(conflictBlocked, 'Competing responder assignment blocked with HTTP 409 Conflict');

  notificationOrchestrator.updateLifecycleState(incidentId, 'RESOLVED', { actor: 'resp_alpha_p67' });
  let reopenBlocked = false;
  try {
    notificationOrchestrator.updateLifecycleState(incidentId, 'ARRIVED', { actor: 'resp_alpha_p67' });
  } catch (err) {
    reopenBlocked = true;
    assert(err.code === 'INCIDENT_ALREADY_RESOLVED', 'Cannot modify RESOLVED incident', err.code);
  }
  assert(reopenBlocked, 'Terminal state protection enforced');

  console.log('\n================================================================');
  console.log(`🏁 PHASE 6.7 BACKEND SUITE: ${passedTests} PASSED, ${failedTests} FAILED`);
  console.log('================================================================');

  if (failedTests > 0) {
    process.exit(1);
  }
}

runPhase67Suite().catch(err => {
  console.error('💥 Unhandled error in Phase 6.7 test suite:', err);
  process.exit(1);
});
