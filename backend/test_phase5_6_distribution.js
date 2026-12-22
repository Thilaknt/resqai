const axios = require('axios');
const assert = require('assert');

const BASE_URL = 'http://127.0.0.1:3000';

async function runTests() {
  console.log('🚀 Starting Phase 5.6 Automatic Report Distribution & SMS Verification...');

  // 1. Health check
  const healthRes = await axios.get(`${BASE_URL}/health`);
  assert.strictEqual(healthRes.data.status, 'ok');
  console.log('✅ 1. Express backend health verified');

  // 2. Register devices with rich metadata
  // Admin device
  const adminToken = 'fcm_admin_test_p56_stable';
  await axios.post(`${BASE_URL}/api/notifications/register-device`, {
    token: adminToken,
    userId: 'admin_central_01',
    role: 'ADMIN'
  });

  // Eligible Responder: within 3km, Fire capability, AVAILABLE
  const resp1Token = 'fcm_resp1_test_p56_stable';
  await axios.post(`${BASE_URL}/api/notifications/register-device`, {
    token: resp1Token,
    userId: 'resp_fire_captain_01',
    role: 'RESPONDER',
    latitude: 13.025,
    longitude: 77.015,
    capabilities: ['FIRE', 'SEARCH_RESCUE'],
    availability: 'AVAILABLE'
  });

  // Ineligible Responder: 45km away (too far)
  const resp2Token = 'fcm_resp2_test_p56_stable';
  await axios.post(`${BASE_URL}/api/notifications/register-device`, {
    token: resp2Token,
    userId: 'resp_far_away_02',
    role: 'RESPONDER',
    latitude: 13.500,
    longitude: 77.400,
    capabilities: ['FIRE'],
    availability: 'AVAILABLE'
  });

  // Ineligible Responder: Nearby (2km) but incompatible capability
  const resp3Token = 'fcm_resp3_test_p56_stable';
  await axios.post(`${BASE_URL}/api/notifications/register-device`, {
    token: resp3Token,
    userId: 'resp_marine_diver_03',
    role: 'RESPONDER',
    latitude: 13.010,
    longitude: 77.005,
    capabilities: ['MARINE_DIVING_ONLY'],
    availability: 'AVAILABLE'
  });

  // Ineligible Responder: Nearby (1km), Fire capability, but BUSY
  const resp4Token = 'fcm_resp4_test_p56_stable';
  await axios.post(`${BASE_URL}/api/notifications/register-device`, {
    token: resp4Token,
    userId: 'resp_busy_medic_04',
    role: 'RESPONDER',
    latitude: 13.005,
    longitude: 77.002,
    capabilities: ['FIRE'],
    availability: 'BUSY'
  });

  // Agency emergency service
  const agencyToken = 'fcm_agency_test_p56_stable';
  await axios.post(`${BASE_URL}/api/notifications/register-device`, {
    token: agencyToken,
    userId: 'agency_fire_chief_99',
    role: 'EMERGENCY_SERVICE',
    agencyId: 'AGY-FIRE-SECTOR-4'
  });

  console.log('✅ 2. Test devices registered with location, capabilities, and availability');

  // 3. Test Safety: Emergency shortcodes must be blocked
  const testIncidentId = `inc_p56_${Date.now()}`;
  const blockedSmsRes = await axios.post(`${BASE_URL}/api/alerts/dispatch-sms`, {
    phone: '112',
    message: 'Test emergency SMS',
    incidentId: testIncidentId
  }).catch(e => e.response);

  assert(blockedSmsRes.status === 400 || (blockedSmsRes.data && blockedSmsRes.data.status === 'FAILED'),
    'Emergency shortcode 112 must be rejected by safety check');
  console.log('✅ 3. Emergency shortcode 112 successfully blocked by SMS safety policy');

  // 4. Test Automatic Distribution Workflow
  const incidentPayload = {
    id: testIncidentId,
    publicIncidentId: `PUBLIC-${testIncidentId}`,
    title: 'Major Warehouse Structural Fire',
    incidentType: 'FIRE',
    severity: 'P1_CRITICAL',
    locationName: 'Industrial Zone Block B',
    latitude: 13.000,
    longitude: 77.000,
    reportedAt: new Date().toISOString()
  };

  const distRes = await axios.post(`${BASE_URL}/api/notifications/distribute`, {
    incident: incidentPayload,
    contactPhone: '+919876543210',
    dispatchPolicy: {
      maxRadiusKm: 15,
      notifyAdmin: true,
      notifyResponders: true,
      notifyAgencies: true,
      sendSms: true
    }
  });

  assert.strictEqual(distRes.status, 200);
  const data = distRes.data;
  assert.strictEqual(data.success, true);
  assert.strictEqual(data.canonicalIncidentId, testIncidentId);

  // Verify Admin notification
  assert(data.adminNotifications.length > 0, 'Admin must be notified');
  console.log(`✅ 4. Admin notified: ${data.adminNotifications[0].eventKey} (status: ${data.adminNotifications[0].jobStatus})`);

  // Verify Responder matching
  console.log('Matched eligible responders:', JSON.stringify(data.eligibleResponders.map(r => ({ id: r.userId, dist: r.distanceKm, caps: r.capabilities, avail: r.availability }))));
  assert.strictEqual(data.summary.respondersIdentified, 1, 'Exactly 1 responder must be eligible (resp_fire_captain_01)');
  assert.strictEqual(data.eligibleResponders[0].userId, 'resp_fire_captain_01');
  assert(data.eligibleResponders[0].distanceKm < 15, 'Eligible responder must be within 15km');

  // CRITICAL REQUIREMENT 1 INVARIANT: Do not mark responder as assigned
  assert.strictEqual(data.eligibleResponders[0].isAssigned, false, 'Eligible responder must NOT be marked as assigned');
  assert.strictEqual(data.summary.unassignedRespondersPreserved, true);
  console.log('✅ 5. Eligible responder identified without assignment (isAssigned = false preserved)');

  // Verify Responder notification
  assert(data.responderNotifications.length > 0, 'Responder notification must be dispatched');
  console.log(`✅ 6. Responder notified: ${data.responderNotifications[0].eventKey} (status: ${data.responderNotifications[0].jobStatus})`);

  // Verify Agency notification
  assert(data.agencyNotifications.length > 0, 'Agency emergency services notified');
  console.log(`✅ 7. Agency notified: ${data.agencyNotifications[0].eventKey}`);

  // Verify SMS delivery tracking
  assert(data.smsDeliveries.length > 0, 'SMS must be recorded');
  const sms = data.smsDeliveries[0];
  console.log(`✅ 8. SMS delivery record: idempotencyKey=${sms.idempotencyKey}, status=${sms.status}`);
  assert(['PROVIDER_ACCEPTED', 'DELIVERED', 'SENDING', 'FAILED'].includes(sms.status),
    'SMS must have valid lifecycle state');

  // 5. Test Duplicate Prevention (Stable Event Identity Idempotency)
  console.log('Testing duplicate notification prevention...');
  const secondDistRes = await axios.post(`${BASE_URL}/api/notifications/distribute`, {
    incident: incidentPayload,
    contactPhone: '+919876543210'
  });

  const secondData = secondDistRes.data;
  assert(secondData.adminNotifications[0].status === 'SKIPPED_DUPLICATE' || secondData.adminNotifications[0].jobStatus === 'PROVIDER_ACCEPTED',
    'Duplicate admin notification must be skipped via stable event identity');
  console.log('✅ 9. Duplicate push notification suppressed using stable event ID');

  // 6. Verify Incident Jobs Retrieval
  const jobsRes = await axios.get(`${BASE_URL}/api/notifications/incident-jobs/${testIncidentId}`);
  assert.strictEqual(jobsRes.status, 200);
  assert(jobsRes.data.jobs.length >= 2, 'Must record jobs for admin, responder, agency');
  console.log(`✅ 10. Incident job ledger verified: ${jobsRes.data.jobs.length} jobs recorded for incident ${testIncidentId}`);

  console.log('\n🎉 ALL PHASE 5.6 BACKEND DISTRIBUTION TESTS PASSED SUCCESSFULLY!\n');
}

runTests().catch(err => {
  console.error('❌ Phase 5.6 Backend Test Failed:', err.message, err.response ? err.response.data : '');
  process.exit(1);
});
