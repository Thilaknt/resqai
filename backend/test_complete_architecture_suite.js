const path = require('path');
require('dotenv').config({ path: path.join(__dirname, '.env') });

const notificationOrchestrator = require('./services/notificationOrchestrator');
const fcmPushService = require('./services/fcmPushService');
const predictiveService = require('./services/predictiveIntelligenceService');

let passed = 0;
let failed = 0;

function assert(condition, name, details = '') {
  if (condition) {
    console.log(`  ✅ PASS: ${name} ${details ? '(' + details + ')' : ''}`);
    passed++;
  } else {
    console.error(`  ❌ FAIL: ${name} ${details ? '(' + details + ')' : ''}`);
    failed++;
  }
}

async function runTests() {
  console.log('================================================================');
  console.log('🧪 RESQ AI — ARCHITECTURAL COMPLETION ACCEPTANCE TEST SUITE');
  console.log('================================================================\n');

  // Test 1: Predictive Disaster Intelligence
  console.log('[TEST 1] Predictive Disaster Intelligence Pipeline');
  const riskAssessment = await predictiveService.evaluatePredictiveRisk({ latitude: 13.2555, longitude: 76.4777 });
  assert(riskAssessment && riskAssessment.success === true, 'Predictive evaluation succeeds');
  assert(riskAssessment.telemetry && typeof riskAssessment.telemetry.temperatureC === 'number', 'Telemetry contains authentic environmental data');
  assert(riskAssessment.prediction && riskAssessment.prediction.category, 'Prediction includes risk category', riskAssessment.prediction.category);
  assert(riskAssessment.prediction.isOfficialWarning === false, 'Explicitly marked isOfficialWarning: false');
  assert(riskAssessment.prediction.isModelGenerated === true, 'Explicitly marked isModelGenerated: true');
  assert(Array.isArray(riskAssessment.spatialRiskZones) && riskAssessment.spatialRiskZones.length > 0, 'Spatial hazard zones provided for map layer', `${riskAssessment.spatialRiskZones.length} zones`);

  // Test 2: Separation of Official Emergency Services vs Community Responders
  console.log('\n[TEST 2] Official Services vs Community Responders Evaluation');
  // Register an official responder and a community volunteer
  fcmPushService.registerDevice({
    token: 'tok_prof_fire_unit',
    userId: 'user_prof_fire_01',
    role: 'RESPONDER',
    agencyId: 'AGY-FIRE-TIPTUR',
    capabilities: ['FIRE', 'SEARCH_RESCUE'],
    latitude: 13.2550,
    longitude: 76.4750,
    availability: 'AVAILABLE'
  });

  fcmPushService.registerDevice({
    token: 'tok_comm_volunteer',
    userId: 'user_comm_volunteer_01',
    name: 'Nearby Community Responder',
    role: 'RESPONDER',
    capabilities: ['FIRST_AID', 'PERIMETER_WARNING'],
    latitude: 13.2560,
    longitude: 76.4760,
    availability: 'AVAILABLE'
  });

  // Dangerous fire incident
  const fireIncident = {
    id: `fire_inc_${Date.now()}`,
    clientIncidentId: `cinc_fire_${Date.now()}`,
    title: 'Severe Commercial Building Fire with Entrapment',
    description: 'Raging flames and heavy black smoke. Civilians trapped on upper floors.',
    incidentType: 'STRUCTURE_FIRE',
    severity: 'P1_CRITICAL',
    latitude: 13.2570,
    longitude: 76.4770,
    locationName: 'Tiptur Market Square'
  };

  const distRecord = await notificationOrchestrator.distributeIncident({
    incident: fireIncident,
    dispatchPolicy: { sendSms: false, sendWhatsApp: false }
  });

  assert(distRecord.officialServices && distRecord.officialServices.length > 0, 'Official emergency services mapped');
  const fireService = distRecord.officialServices.find(s => s.serviceType === 'FIRE_RESCUE');
  assert(fireService && fireService.isRecommended === true, 'Official Fire Service marked RECOMMENDED');
  assert(distRecord.communityResponders && distRecord.communityResponders.eligibleCount > 0, 'Community responders evaluated separately');
  assert(distRecord.communityResponders.safetyRestriction === 'DANGER_ZONE_ENTRY_PROHIBITED', 'DANGER ZONE ENTRY PROHIBITED for civilians on fire incident', distRecord.communityResponders.safetyRestriction);
  assert(distRecord.communityResponders.isDangerousScene === true, 'Scene flagged as dangerous');
  assert(distRecord.communityResponders.allowedTasks.includes('PERIMETER_WARNING'), 'Allowed safe perimeter tasks assigned', distRecord.communityResponders.allowedTasks.join(', '));
  assert(!distRecord.communityResponders.allowedTasks.includes('FIRE_SUPPRESSION'), 'Civilians NOT assigned fire suppression');

  // Test 3: Independent Acknowledgment Integrity
  console.log('\n[TEST 3] Separate Acknowledgment Tracking');
  notificationOrchestrator.acknowledgeCommunityTask(fireIncident.id, 'user_comm_volunteer_01', 'PERIMETER_WARNING');
  const afterCommAck = notificationOrchestrator.getIncidentStatus(fireIncident.id);
  assert(afterCommAck.communityAcknowledgment && afterCommAck.communityAcknowledgment.acknowledgedCount === 1, 'Community acknowledgment recorded');
  assert(afterCommAck.responderAcknowledgment.status === 'AWAITING_ACKNOWLEDGMENT', 'Professional service acknowledgment remains AWAITING_ACKNOWLEDGMENT (community ack does not satisfy official ack)');

  // Official Agency Acknowledgment
  notificationOrchestrator.recordOfficialServiceAcknowledgment(fireIncident.id, 'AGY-FIRE-TIPTUR', 'Unit 1 en route with hydraulic cutters');
  const afterAgencyAck = notificationOrchestrator.getIncidentStatus(fireIncident.id);
  assert(afterAgencyAck.officialServices.find(s => s.agencyId === 'AGY-FIRE-TIPTUR').acknowledged === true, 'Official Agency acknowledgment recorded independently');

  // Test 4: Live Responder Location Updates & Tracking
  console.log('\n[TEST 4] Live Responder Location Updates & Validation');
  // First assign the professional responder
  notificationOrchestrator.assignResponder(fireIncident.id, 'user_prof_fire_01');
  
  // Send invalid coordinates
  try {
    notificationOrchestrator.updateResponderLocation({
      responderId: 'user_prof_fire_01',
      latitude: 0,
      longitude: 0
    });
    assert(false, 'Should reject (0,0) coordinates');
  } catch (err) {
    assert(err.code === 'INVALID_COORDINATES', 'Rejects (0,0) coordinates as invalid', err.code);
  }

  // Send valid live location update with isEnRoute
  const locUpdate = notificationOrchestrator.updateResponderLocation({
    responderId: 'user_prof_fire_01',
    latitude: 13.2562,
    longitude: 76.4755,
    accuracy: 4.2,
    isEnRoute: true
  });
  assert(locUpdate.success === true, 'Valid location update accepted');
  const incAfterLoc = notificationOrchestrator.getIncidentStatus(fireIncident.id);
  assert(incAfterLoc.lifecycleState === 'EN_ROUTE', 'Lifecycle state advanced to EN_ROUTE upon active responder location transmission');
  assert(incAfterLoc.assignment.responderLiveLocation && incAfterLoc.assignment.responderLiveLocation.latitude === 13.2562, 'Live responder location persisted against active assignment');

  console.log('\n================================================================');
  console.log(`🏁 SUITE RESULTS: ${passed} PASSED, ${failed} FAILED`);
  console.log('================================================================\n');

  if (failed > 0) process.exit(1);
}

runTests().catch(err => {
  console.error('Test execution fatal error:', err);
  process.exit(1);
});
