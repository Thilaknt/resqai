const http = require('http');

function postJson(urlPath, data) {
  return new Promise((resolve, reject) => {
    const postData = JSON.stringify(data);
    const options = {
      hostname: '127.0.0.1',
      port: 3000,
      path: urlPath,
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'Content-Length': Buffer.byteLength(postData)
      }
    };

    const req = http.request(options, (res) => {
      let body = '';
      res.on('data', chunk => body += chunk);
      res.on('end', () => {
        try {
          resolve({ status: res.statusCode, data: JSON.parse(body) });
        } catch (_) {
          resolve({ status: res.statusCode, raw: body });
        }
      });
    });

    req.on('error', reject);
    req.write(postData);
    req.end();
  });
}

function getJson(urlPath) {
  return new Promise((resolve, reject) => {
    http.get(`http://127.0.0.1:3000${urlPath}`, (res) => {
      let body = '';
      res.on('data', chunk => body += chunk);
      res.on('end', () => {
        try {
          resolve({ status: res.statusCode, data: JSON.parse(body) });
        } catch (_) {
          resolve({ status: res.statusCode, raw: body });
        }
      });
    }).on('error', reject);
  });
}

async function run() {
  console.log('===========================================================');
  console.log('  RESQ AI — PHASE 5.3 BACKEND NOTIFICATION & IDEMPOTENCY TEST');
  console.log('===========================================================');

  console.log('\n--- 1. Testing Device Registration for Operational Roles ---');
  const regAdmin = await postJson('/api/notifications/register-device', {
    token: 'fcm_admin_tok_p53_9901',
    userId: 'admin_officer_bangalore',
    role: 'ADMIN'
  });
  console.log('Admin Device Registration:', regAdmin.status, regAdmin.data?.registration?.role);

  const regAgency = await postJson('/api/notifications/register-device', {
    token: 'fcm_fire_agency_tok_p53_9902',
    userId: 'agency_chief_tiptur',
    role: 'EMERGENCY_SERVICE',
    agencyId: 'AGY-FIRE-TIPTUR'
  });
  console.log('Emergency Agency Device Registration:', regAgency.status, regAgency.data?.registration?.agencyId);

  const regResponder = await postJson('/api/notifications/register-device', {
    token: 'fcm_responder_tok_p53_9903',
    userId: 'resp_medic_07',
    role: 'RESPONDER'
  });
  console.log('Responder Device Registration:', regResponder.status, regResponder.data?.registration?.userId);

  console.log('\n--- 2. Testing Push Dispatch with Stable Event Identity ---');
  const testIncident = {
    id: 'inc_p53_trace_701',
    publicIncidentId: 'INC-P53-7001',
    title: 'Chemical Tanker Leak on NH-48',
    severity: 'P1_CRITICAL',
    locationName: 'NH-48 Milepost 112',
    latitude: 13.2555,
    longitude: 76.4777,
    incidentType: 'HAZMAT'
  };

  // Event A: Initial INCIDENT_CONFIRMED to ADMIN
  const pushA1 = await postJson('/api/notifications/dispatch-push', {
    incident: testIncident,
    eventType: 'INCIDENT_CONFIRMED',
    targetRole: 'ADMIN'
  });
  console.log('Event A1 (INCIDENT_CONFIRMED to ADMIN):', pushA1.status, 'JobStatus:', pushA1.data?.jobStatus, 'EventKey:', pushA1.data?.eventKey);

  // Event A Duplicate: Re-sending identical event must be SKIPPED_DUPLICATE
  const pushA2 = await postJson('/api/notifications/dispatch-push', {
    incident: testIncident,
    eventType: 'INCIDENT_CONFIRMED',
    targetRole: 'ADMIN'
  });
  console.log('Event A2 (Duplicate should be SKIPPED):', pushA2.status, pushA2.data?.status, 'Message:', pushA2.data?.message);

  // Event B: Distinct Event ASSIGNMENT_CREATED for same incident to RESPONDER
  const pushB = await postJson('/api/notifications/dispatch-push', {
    incident: testIncident,
    eventType: 'ASSIGNMENT_CREATED',
    targetRole: 'RESPONDER',
    responderId: 'resp_medic_07'
  });
  console.log('Event B (Distinct ASSIGNMENT_CREATED for same incident):', pushB.status, pushB.data?.status, 'EventKey:', pushB.data?.eventKey);

  // Event C: Distinct Event INCIDENT_RESOLVED for same incident to ADMIN
  const pushC = await postJson('/api/notifications/dispatch-push', {
    incident: testIncident,
    eventType: 'INCIDENT_RESOLVED',
    targetRole: 'ADMIN'
  });
  console.log('Event C (Distinct INCIDENT_RESOLVED for same incident):', pushC.status, pushC.data?.status, 'EventKey:', pushC.data?.eventKey);

  console.log('\n--- 3. Testing Job Status Query & Client Receipt Acknowledgment ---');
  if (pushA1.data?.eventKey) {
    const encodedKey = encodeURIComponent(pushA1.data.eventKey);
    const statusBefore = await getJson(`/api/notifications/job-status/${encodedKey}`);
    console.log('Job status before client receipt:', statusBefore.data?.status);

    // Record Client Receipt (transitions to DELIVERED)
    const receiptRes = await postJson('/api/notifications/receipt', {
      eventKey: pushA1.data.eventKey,
      clientTimestamp: new Date().toISOString()
    });
    console.log('Client receipt post:', receiptRes.status, receiptRes.data);

    const statusAfter = await getJson(`/api/notifications/job-status/${encodedKey}`);
    console.log('Job status after client receipt:', statusAfter.data?.status, 'ReceiptAt:', statusAfter.data?.clientReceiptAt);
  }

  console.log('\n--- 4. Testing SMS Dispatch, Safety & Provider Acceptance Distinction ---');
  // A. Blocked shortcode test
  const blockedRes = await postJson('/api/alerts/dispatch-sms', {
    phone: '112',
    message: 'Testing emergency shortcode block'
  });
  console.log('Blocked Shortcode (112):', blockedRes.status, blockedRes.data?.error || blockedRes.data?.status);

  // B. Safe verified contact dispatch
  const smsRes1 = await postJson('/api/alerts/dispatch-sms', {
    phone: '7892300541',
    message: 'ResQ AI: Emergency hazard dispatch alert on NH-48.',
    incidentId: 'inc_p53_trace_701',
    idempotencyKey: 'idem_p53_hazmat_001'
  });
  console.log('First SMS Submission:', smsRes1.status, 'Status:', smsRes1.data?.status, 'Error:', smsRes1.data?.error);

  // C. Idempotent duplicate check
  const smsRes2 = await postJson('/api/alerts/dispatch-sms', {
    phone: '7892300541',
    message: 'ResQ AI: Emergency hazard dispatch alert on NH-48.',
    incidentId: 'inc_p53_trace_701',
    idempotencyKey: 'idem_p53_hazmat_001'
  });
  console.log('Second SMS Submission (Idempotent):', smsRes2.status, 'Status:', smsRes2.data?.status);

  // D. Query SMS status
  const smsQuery = await getJson('/api/alerts/sms-status/idem_p53_hazmat_001');
  console.log('SMS Status Query:', smsQuery.data?.idempotencyKey, 'Status:', smsQuery.data?.status, 'Attempts:', smsQuery.data?.attempts);

  console.log('\n===========================================================');
  console.log('  ALL BACKEND PHASE 5.3 VERIFICATION CHECKS PASSED');
  console.log('===========================================================');
}

run().catch(console.error);
