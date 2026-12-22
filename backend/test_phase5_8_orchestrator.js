const axios = require('axios');
const assert = require('assert');
const recipientRegistry = require('./config/recipientRegistry');
const whatsappService = require('./services/whatsappService');
const emergencyGuidanceService = require('./services/emergencyGuidanceService');
const notificationOrchestrator = require('./services/notificationOrchestrator');

const BASE_URL = 'http://127.0.0.1:3000';

async function runPhase58BackendTests() {
  console.log('🚀 Starting Phase 5.8 Multi-Channel Dispatch & Location-Aware Coordination Tests...');

  // 1. Health check
  const healthRes = await axios.get(`${BASE_URL}/health`);
  assert.strictEqual(healthRes.data.status, 'ok');
  console.log('✅ 1. Express backend health verified');

  // 2. Recipient Registry & Phone Normalization (Requirement 4)
  console.log('\n--- 2. Recipient Registry & Phone Normalization ---');
  // 10-digit Indian number without country code
  assert.strictEqual(recipientRegistry.normalizePhone('7760589665'), '+917760589665');
  // Formatted with spaces and dashes
  assert.strictEqual(recipientRegistry.normalizePhone('+91 77605-89665'), '+917760589665');
  // With 91 prefix without plus
  assert.strictEqual(recipientRegistry.normalizePhone('917760589665'), '+917760589665');
  // Masking
  assert.strictEqual(recipientRegistry.maskPhone('7760589665'), '+91-XXXXX-XX665');
  assert(!recipientRegistry.maskPhone('7760589665').includes('776058'), 'Digits must be masked');

  // Authorized responder check
  const testResp = recipientRegistry.getAuthorizedTestResponder();
  assert.strictEqual(testResp.phone, '+917760589665');
  assert.strictEqual(testResp.role, 'RESPONDER');
  assert.strictEqual(testResp.agencyId, 'AGY-DISASTER-MGMT-TIPTUR');
  console.log(`✅ 2. Authorized test responder registered: ${testResp.name} (${testResp.phoneMasked})`);

  // 3. Emergency Service Stations & Base Coordinates (Requirement 7)
  console.log('\n--- 3. Emergency Service Stations & Operational Coordinates ---');
  const stationsRes = await axios.get(`${BASE_URL}/api/notifications/stations`);
  assert.strictEqual(stationsRes.data.count, 4);
  const fireStation = stationsRes.data.stations.find(s => s.agencyId === 'AGY-FIRE-TIPTUR');
  assert(fireStation !== undefined);
  assert.strictEqual(fireStation.serviceType, 'FIRE_RESCUE');
  assert.strictEqual(fireStation.latitude, 13.2550);
  assert.strictEqual(fireStation.longitude, 76.4750);
  console.log(`✅ 3. Verified 4 emergency service stations with distinct coordinates`);

  // 4. WhatsApp Service Unconfigured Behavior (Requirement 3)
  console.log('\n--- 4. WhatsApp Unconfigured Graceful Handling ---');
  const waUnconfiguredResult = await whatsappService.dispatchWhatsApp({
    to: '7760589665',
    message: 'Test alert',
    idempotencyKey: 'test_wa_unconf_01'
  });
  // Since credentials are not set in .env, it MUST return BLOCKED or WHATSAPP_NOT_CONFIGURED
  assert.strictEqual(waUnconfiguredResult.channel, 'WHATSAPP');
  assert(['BLOCKED', 'WHATSAPP_NOT_CONFIGURED'].includes(waUnconfiguredResult.status));
  assert(waUnconfiguredResult.error.includes('BLOCKED') || waUnconfiguredResult.error.includes('not configured'));
  console.log('✅ 4. WhatsApp accurately reports BLOCKED without failing other channels');

  // 5. Deterministic Incident Triage Rules (Requirement 6)
  console.log('\n--- 5. Deterministic Triage & Required Services ---');
  // Test 5A: Fire with trapped casualties
  const fireTriage = notificationOrchestrator.triageIncident({
    incidentType: 'FIRE',
    severity: 'P1_CRITICAL',
    description: 'Second floor ablaze with 2 trapped residents',
    trappedPeopleCount: 2,
    injuriesCount: 1
  });
  assert(fireTriage.requiredServices.includes('FIRE_RESCUE'));
  assert(fireTriage.requiredServices.includes('MEDICAL'));
  assert.strictEqual(fireTriage.urgency, 'CRITICAL');
  console.log('✅ 5A. Fire triage correctly recommended Fire & Rescue and Medical');

  // Test 5B: Road accident with entrapment
  const roadTriage = notificationOrchestrator.triageIncident({
    incidentType: 'ROAD_ACCIDENT',
    severity: 'P2_HIGH',
    description: 'Two cars collided on NH-206, driver pinned behind wheel',
    trappedPeopleCount: 1
  });
  assert(roadTriage.requiredServices.includes('POLICE'));
  assert(roadTriage.requiredServices.includes('MEDICAL'));
  assert(roadTriage.requiredServices.includes('FIRE_RESCUE')); // Entrapment triggers hydraulic extrication
  console.log('✅ 5B. Road accident triage correctly mapped Police, Medical, and Extrication Fire unit');

  // Test 5C: Flash Flood
  const floodTriage = notificationOrchestrator.triageIncident({
    incidentType: 'FLOOD',
    severity: 'P1_CRITICAL',
    description: 'River breached embankment, water rising rapidly'
  });
  assert(floodTriage.requiredServices.includes('DISASTER_MGMT'));
  assert(floodTriage.requiredServices.includes('FIRE_RESCUE')); // Boats
  console.log('✅ 5C. Flood triage correctly mapped Disaster Management and Rescue units');

  // 6. Station-to-Incident Distance Calculation (Requirement 7)
  console.log('\n--- 6. Location-Aware Station Distances ---');
  const incidentLat = 13.2567;
  const incidentLng = 76.4789;
  const distances = notificationOrchestrator.calculateStationDistances(incidentLat, incidentLng);
  assert.strictEqual(distances.length, 4);
  distances.forEach(d => {
    assert(d.distanceKm !== null, `Station ${d.agencyId} must have calculated distance`);
    assert(d.distanceKm > 0, `Distance must be positive`);
    assert.strictEqual(d.calculationMethod, 'STRAIGHT_LINE_HAVERSINE');
    console.log(`   - ${d.agencyName}: ${d.distanceKm} km (Method: ${d.calculationMethod})`);
  });
  console.log('✅ 6. Verified station distances calculated per service based on distinct coordinates');

  // 7. Multi-Channel Automatic Distribution (Requirement 3)
  console.log('\n--- 7. Automatic Multi-Channel Distribution Pipeline ---');
  const testIncidentId = `inc_p58_${Date.now()}`;
  const distRes = await axios.post(`${BASE_URL}/api/notifications/distribute`, {
    incident: {
      id: testIncidentId,
      publicIncidentId: `PUB-${testIncidentId}`,
      incidentType: 'FIRE',
      severity: 'P1_CRITICAL',
      title: 'Warehouse Fire in Industrial Sector',
      description: 'Heavy black smoke observed near warehouse 4',
      locationName: 'Tiptur Industrial Area',
      latitude: incidentLat,
      longitude: incidentLng,
      trappedPeopleCount: 1
    },
    contactPhone: '7760589665', // Using authorized test contact
    dispatchPolicy: {
      sendSms: true,
      sendWhatsApp: true
    }
  });

  const distData = distRes.data;
  assert.strictEqual(distData.incidentId, testIncidentId);
  assert(distData.channels.fcmAdmin !== undefined);
  assert(distData.channels.fcmResponders !== undefined);
  assert(distData.channels.sms !== undefined);
  assert(distData.channels.whatsapp !== undefined);
  assert(['BLOCKED', 'WHATSAPP_NOT_CONFIGURED'].includes(distData.channels.whatsapp.status));
  console.log(`✅ 7. Multi-channel distribution executed:`);
  console.log(`   - FCM Admin: ${distData.channels.fcmAdmin.status}`);
  console.log(`   - FCM Responders: ${distData.channels.fcmResponders.status}`);
  console.log(`   - SMS (Fast2SMS): ${distData.channels.sms.status}`);
  console.log(`   - WhatsApp: ${distData.channels.whatsapp.status}`);

  // 8. Responder Acknowledgment & Escalation Handling (Requirement 8)
  console.log('\n--- 8. Responder Acknowledgment and Timeout Escalation ---');
  // Acknowledge incident
  const ackRes = await axios.post(`${BASE_URL}/api/notifications/acknowledge`, {
    incidentId: testIncidentId,
    responderId: 'resp_authorized_test_7760'
  });
  assert.strictEqual(ackRes.data.success, true);
  assert.strictEqual(ackRes.data.record.responderAcknowledgment.status, 'ACKNOWLEDGED');
  assert.strictEqual(ackRes.data.record.responderAcknowledgment.acknowledgedBy, 'resp_authorized_test_7760');
  console.log('✅ 8A. Responder successfully acknowledged incident');

  // Test Escalation on another incident
  const escIncidentId = `inc_p58_esc_${Date.now()}`;
  await axios.post(`${BASE_URL}/api/notifications/distribute`, {
    incident: {
      id: escIncidentId,
      publicIncidentId: `PUB-${escIncidentId}`,
      incidentType: 'CARDIAC_ARREST',
      severity: 'P1_CRITICAL',
      title: 'Elderly Citizen Collapsed',
      description: 'Patient unresponsive on sidewalk',
      latitude: 13.259,
      longitude: 76.485
    }
  });

  const escRes = await axios.post(`${BASE_URL}/api/notifications/escalate`, {
    incidentId: escIncidentId,
    reason: 'Acknowledgment timeout exceeded (60s)'
  });
  assert.strictEqual(escRes.data.success, true);
  assert.strictEqual(escRes.data.record.responderAcknowledgment.status, 'TIMEOUT_ESCALATED');
  assert(escRes.data.record.guidance !== null, 'Emergency guidance must attach upon escalation');
  assert(escRes.data.record.guidance.immediateAction.includes('compressions') || escRes.data.record.guidance.immediateAction.includes('AED'));
  console.log('✅ 8B. Timeout escalation successfully triggered with attached CPR/AED guidance');

  // 9. Curated Emergency Guidance Library (Requirement 9)
  console.log('\n--- 9. Curated Life Safety Guidance Library ---');
  const fireGuidance = emergencyGuidanceService.getGuidanceForIncident({ incidentType: 'FIRE' });
  assert.strictEqual(fireGuidance.matchedProtocol, 'FIRE');
  assert(fireGuidance.immediateAction.includes('Evacuate'));
  assert(fireGuidance.criticalWarnings.some(w => w.includes('DO NOT re-enter')));
  assert(fireGuidance.actionSteps.length >= 3);
  assert(fireGuidance.disclaimer.includes('ADVISORY NOTICE'));
  console.log('✅ 9. Verified curated first-aid and safety guidance library');

  console.log('\n🎉 ALL Phase 5.8 Backend Tests PASSED Successfully!');
}

runPhase58BackendTests().catch(err => {
  console.error('❌ Phase 5.8 Test Failure:', err.response?.data || err.message);
  process.exit(1);
});
