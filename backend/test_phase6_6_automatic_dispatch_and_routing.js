const http = require('http');
const path = require('path');
const fs = require('fs');
require('dotenv').config({ path: path.join(__dirname, '.env') });

const notificationOrchestrator = require('./services/notificationOrchestrator');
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

async function runPhase66Suite() {
  console.log('================================================================');
  console.log('🧪 RESQ AI PHASE 6.6 — AUTOMATIC DISPATCH & RECIPIENT ROUTING');
  console.log('================================================================\n');

  // Register two test responders with distinct geographical coordinates
  fcmPushService.registerDevice({
    token: 'token_responder_alpha_p66',
    userId: 'resp_alpha_p66',
    role: 'RESPONDER',
    agencyId: 'AGY-FIRE-TIPTUR',
    latitude: 13.2500,
    longitude: 76.4700,
    capabilities: ['FIRE', 'SEARCH_RESCUE'],
    availability: 'AVAILABLE',
    phone: '9876543201'
  });

  fcmPushService.registerDevice({
    token: 'token_responder_beta_p66',
    userId: 'resp_beta_p66',
    role: 'RESPONDER',
    agencyId: 'AGY-EMS-TIPTUR',
    latitude: 13.2700,
    longitude: 76.4950,
    capabilities: ['MEDICAL', 'FIRST_AID', 'TRAUMA_CARE'],
    availability: 'AVAILABLE',
    phone: '9876543202'
  });

  // [TEST 1] Single-Action Incident Distribution
  console.log('[TEST 1] Single-Action Incident Distribution Pipeline');
  const incidentId1 = `p66_inc_${Date.now()}_1`;
  const distResult1 = await notificationOrchestrator.distributeIncident({
    incident: {
      id: incidentId1,
      publicIncidentId: 'INC-P66-001',
      title: 'Commercial Fire with Trapped Occupants',
      description: 'Major fire on 2nd floor of market complex, smoke and 2 people trapped',
      incidentType: 'FIRE',
      severity: 'P1_CRITICAL',
      locationName: 'Tiptur Market Square',
      latitude: 13.2580,
      longitude: 76.4820,
      locationAccuracy: 8.5,
      reportedAt: new Date().toISOString()
    },
    contactPhone: '7760589665',
    dispatchPolicy: { sendSms: true }
  });

  assert(distResult1 !== null, 'Distribution ledger created');
  assert(distResult1.incidentId === incidentId1, 'Canonical incident ID preserved', distResult1.incidentId);
  assert(distResult1.lifecycleState === 'NOTIFIED', 'Initial lifecycle is NOTIFIED', distResult1.lifecycleState);
  assert(distResult1.assignment.status === 'UNASSIGNED', 'Initial assignment is UNASSIGNED (not prematurely assigned)');
  assert(distResult1.channels.fcmAdmin.status !== 'QUEUED', 'FCM Admin dispatch initiated', distResult1.channels.fcmAdmin.status);
  assert(distResult1.channels.sms.status !== 'QUEUED', 'SMS dispatch initiated without secondary prompt', distResult1.channels.sms.status);

  // [TEST 2] Deterministic AI Triage & Targeted Service Routing
  console.log('\n[TEST 2] Deterministic AI Triage & Targeted Service Routing');
  const triage = distResult1.triage;
  assert(triage.urgency === 'CRITICAL', 'Urgency triaged as CRITICAL for trapped fire', triage.urgency);
  assert(triage.requiredServices.includes('FIRE_RESCUE'), 'Fire & Rescue service required', triage.requiredServices.join(', '));
  assert(triage.requiredServices.includes('MEDICAL'), 'Medical service required for trapped/casualties', triage.requiredServices.join(', '));
  assert(triage.triageRationale.length > 0, 'Triage rationale recorded', triage.triageRationale);

  // Verify exactly TWO official stations are configured and tagged
  assert(distResult1.emergencyStations.length === 2, 'Exactly TWO official emergency stations configured');
  const fireStation = distResult1.emergencyStations.find(s => s.serviceType === 'FIRE_RESCUE');
  const emsStation = distResult1.emergencyStations.find(s => s.serviceType === 'MEDICAL');
  assert(fireStation && fireStation.isRecommended === true, 'FIRE_RESCUE station marked as RECOMMENDED');
  assert(emsStation && emsStation.isRecommended === true, 'MEDICAL station marked as RECOMMENDED');

  // [TEST 3] Recipient-Specific Distance Calculations (Mandatory)
  console.log('\n[TEST 3] Recipient-Specific Distance Calculations (Independent Coordinates)');
  const stations = distResult1.emergencyStations;
  const fireDist = stations.find(s => s.agencyId === 'AGY-FIRE-TIPTUR')?.straightLineDistance?.distanceKm;
  const emsDist = stations.find(s => s.agencyId === 'AGY-EMS-TIPTUR')?.straightLineDistance?.distanceKm;

  assert(fireDist != null && emsDist != null, 'All official stations have straight-line distance computed');
  assert(fireDist !== emsDist, 'Station 1 distance differs from Station 2', `Fire: ${fireDist} km vs EMS: ${emsDist} km`);

  // Verify individual responders have distinct distances
  const responders = distResult1.channels.fcmResponders.eligibleResponders;
  assert(responders.length >= 2, 'Eligible responders identified', `count: ${responders.length}`);
  const respAlpha = responders.find(r => r.userId === 'resp_alpha_p66');
  const respBeta = responders.find(r => r.userId === 'resp_beta_p66');

  assert(respAlpha != null && respBeta != null, 'Both test responders resolved in eligible list');
  const distAlpha = respAlpha?.straightLineDistance?.distanceKm;
  const distBeta = respBeta?.straightLineDistance?.distanceKm;
  assert(distAlpha != null && distBeta != null, 'Both responders have straight-line distances');
  assert(distAlpha !== distBeta, 'Responder Alpha and Beta have independently calculated distances', `Alpha: ${distAlpha} km vs Beta: ${distBeta} km`);
  assert(distAlpha !== fireDist, 'Responder Alpha distance is distinct from station distance', `Responder: ${distAlpha} km vs Station: ${fireDist} km`);

  // [TEST 4] Missing / Invalid Coordinates and Zero Route Fabrication
  console.log('\n[TEST 4] Missing Coordinates & Zero Route Fabrication Protection');
  const missingCoordIncId = `p66_inc_${Date.now()}_missing`;
  const distMissingCoords = await notificationOrchestrator.distributeIncident({
    incident: {
      id: missingCoordIncId,
      title: 'Incident With Zero Coordinates',
      latitude: 0.0,
      longitude: 0.0,
      incidentType: 'MEDICAL',
      reportedAt: new Date().toISOString()
    },
    dispatchPolicy: { sendSms: false }
  });

  const missingStation = distMissingCoords.emergencyStations[0];
  assert(missingStation.straightLineDistance.distanceKm === null, 'Missing coordinates straight-line distance is null');
  assert(missingStation.straightLineDistance.formatted === 'LOCATION_UNAVAILABLE', 'Missing coordinates labelled LOCATION_UNAVAILABLE');
  assert(missingStation.roadRoute.status === 'LOCATION_UNAVAILABLE', 'Missing coordinates road route status is LOCATION_UNAVAILABLE');
  assert(missingStation.straightLineDistance.distanceKm !== 0.0, 'Never displays 0.0 km for missing coordinates');

  // [TEST 5] Routing Unavailability Preserves Straight-Line Haversine
  console.log('\n[TEST 5] Routing Fallback Preserves Straight-Line Haversine');
  // Query a road route with routing disabled
  const origEnabled = routingService.isEnabled;
  routingService.isEnabled = false;
  const disabledRoute = await routingService.calculateRoadRoute({
    startLat: 13.2500,
    startLng: 76.4700,
    destLat: 13.2580,
    destLng: 76.4820
  });
  routingService.isEnabled = origEnabled;

  assert(disabledRoute.status === 'ROUTING_NOT_CONFIGURED', 'Disabled routing reports ROUTING_NOT_CONFIGURED', disabledRoute.status);
  assert(disabledRoute.roadDistanceKm === null, 'Road distance is null when routing disabled');
  assert(disabledRoute.formattedEta === 'ROUTING_NOT_CONFIGURED', 'Road ETA is explicitly marked unconfigured');

  // [TEST 6] Independent Channel Statuses
  console.log('\n[TEST 6] Independent Multi-Channel Status Tracking');
  assert(distResult1.channels.whatsapp.status === 'BLOCKED' || distResult1.channels.whatsapp.status === 'SKIPPED',
    'WhatsApp channel accurately reports status without simulation', distResult1.channels.whatsapp.status);
  assert(['PROVIDER_ACCEPTED', 'SENT_TO_MODEM', 'FAILED', 'BLOCKED'].includes(distResult1.channels.sms.status),
    'SMS channel status accurately recorded', distResult1.channels.sms.status);
  assert(['SENT', 'SKIPPED', 'NO_ADMIN_DEVICES'].includes(distResult1.channels.fcmAdmin.status),
    'FCM status is independent and not erased by WhatsApp', distResult1.channels.fcmAdmin.status);

  // [TEST 7] Offline Sync Deduplication
  console.log('\n[TEST 7] Offline Sync Deduplication (smsAttemptedLocally)');
  const syncIncidentId = `p66_sync_${Date.now()}`;
  const syncResult = await notificationOrchestrator.distributeIncident({
    incident: {
      id: syncIncidentId,
      title: 'Synced Offline Report',
      latitude: 13.2550,
      longitude: 76.4750,
      smsAttemptedLocally: true
    },
    contactPhone: '7760589665',
    dispatchPolicy: { sendSms: false } // Passed as false when smsAttemptedLocally
  });

  assert(syncResult.channels.sms.status === 'SKIPPED_ALREADY_DISPATCHED_LOCALLY',
    'Duplicate SMS skipped when already attempted locally', syncResult.channels.sms.status);

  // [TEST 8] Idempotent Duplicate Distribution Request
  console.log('\n[TEST 8] Idempotent Duplicate Distribution Request');
  const duplicateResult = await notificationOrchestrator.distributeIncident({
    incident: {
      id: syncIncidentId,
      title: 'Synced Offline Report Re-sent'
    }
  });

  assert(duplicateResult.isIdempotentDuplicate === true, 'Duplicate request recognized as idempotent duplicate');
  assert(duplicateResult.incidentId === syncIncidentId, 'Preserved canonical incident ID');

  // [TEST 9] Recipient-Specific Operational View (GET /incident-view/:id)
  console.log('\n[TEST 9] Recipient-Specific Incident View (Role-based & Location-aware)');
  // 9A: Admin View
  const adminView = await notificationOrchestrator.getRecipientSpecificIncidentView(incidentId1, {
    role: 'ADMIN'
  });
  assert(adminView.viewRole === 'ADMIN', 'Admin view identified as ADMIN');
  assert(adminView.emergencyStations.length > 0, 'Admin receives all emergency stations list');
  assert(adminView.eligibleResponders.length > 0, 'Admin receives all eligible responders list');
  assert(adminView.channels.sms != null, 'Admin receives per-channel status ledger');

  // 9B: Responder View with Own Coordinates
  const respView = await notificationOrchestrator.getRecipientSpecificIncidentView(incidentId1, {
    role: 'RESPONDER',
    recipientId: 'resp_alpha_p66',
    agencyId: 'AGY-FIRE-TIPTUR',
    latitude: 13.2500,
    longitude: 76.4700
  });

  assert(respView.viewRole === 'RESPONDER', 'Responder view identified as RESPONDER');
  assert(respView.recipientId === 'resp_alpha_p66', 'Recipient ID preserved');
  assert(respView.isRecommendedForMe === true, 'Responder in FIRE_RESCUE agency sees isRecommendedForMe: true');
  assert(respView.straightLineDistance.distanceKm != null, 'Responder gets their own recipient-specific distance');
  assert(respView.straightLineDistance.formatted.includes('km (Straight-line)'), 'Distance labelled (Straight-line)');
  assert(respView.assignment.status === 'UNASSIGNED', 'Assignment status is UNASSIGNED');
  assert(respView.emergencyStations === undefined, 'Admin station list not leaked into individual responder view');

  // [TEST 10] Lifecycle & Assignment Concurrency Protection
  console.log('\n[TEST 10] Concurrency & Terminal State Protection');
  const assigned = notificationOrchestrator.assignResponder(incidentId1, 'resp_alpha_p66');
  assert(assigned.assignment.status === 'ASSIGNED', 'First responder assignment succeeds');
  assert(assigned.assignment.assignedResponderId === 'resp_alpha_p66', 'Assigned to resp_alpha_p66');

  // Attempt concurrent assignment to resp_beta_p66
  let conflictCaught = false;
  try {
    notificationOrchestrator.assignResponder(incidentId1, 'resp_beta_p66');
  } catch (err) {
    conflictCaught = true;
    assert(err.code === 'INCIDENT_ALREADY_ASSIGNED', 'Conflict error code matches INCIDENT_ALREADY_ASSIGNED', err.code);
  }
  assert(conflictCaught, 'Conflicting assignment to second responder is rejected with HTTP 409 Conflict');

  // Resolve incident
  const resolved = notificationOrchestrator.updateLifecycleState(incidentId1, 'RESOLVED', { actor: 'resp_alpha_p66' });
  assert(resolved.lifecycleState === 'RESOLVED', 'Lifecycle advanced to terminal state RESOLVED');

  // Attempt state modification after resolved
  let resolvedBlocked = false;
  try {
    notificationOrchestrator.updateLifecycleState(incidentId1, 'EN_ROUTE', { actor: 'resp_alpha_p66' });
  } catch (err) {
    resolvedBlocked = true;
    assert(err.code === 'INCIDENT_ALREADY_RESOLVED', 'Cannot reopen RESOLVED incident', err.code);
  }
  assert(resolvedBlocked, 'Terminal state protection blocks modifications after resolution');

  console.log('\n================================================================');
  console.log(`🏁 PHASE 6.6 BACKEND SUITE: ${passedTests} PASSED, ${failedTests} FAILED`);
  console.log('================================================================');

  if (failedTests > 0) {
    process.exit(1);
  }
}

runPhase66Suite().catch(err => {
  console.error('💥 Unhandled error in Phase 6.6 test suite:', err);
  process.exit(1);
});
