process.env.NODE_ENV = 'test';

const http = require('http');
const { app } = require('./server');

async function runAudit() {
  console.log('================================================================');
  console.log('🔍 RESQ AI — EXPRESS API CONFIGURATION & ROUTE AUDIT');
  console.log('================================================================');

  let passed = 0;
  let total = 0;

  const server = http.createServer(app);
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const port = server.address().port;
  const baseUrl = `http://127.0.0.1:${port}`;
  console.log(`📡 Ephemeral audit test server running on ${baseUrl}`);

  function assert(title, condition, extra = '') {
    total++;
    if (condition) {
      console.log(`  ✅ PASS: ${title} ${extra ? `(${extra})` : ''}`);
      passed++;
    } else {
      console.error(`  ❌ FAIL: ${title} ${extra ? `(${extra})` : ''}`);
    }
  }

  try {
    // 1. Verify GET /health
    const healthRes = await fetch(`${baseUrl}/health`);
    const healthData = await healthRes.json();
    assert(
      'GET /health returns HTTP 200 with status "ok"',
      healthRes.status === 200 && healthData.status === 'ok',
      `uptime=${healthData.uptime}s`
    );

    // 2. Verify GET /api/health
    const apiHealthRes = await fetch(`${baseUrl}/api/health`);
    const apiHealthData = await apiHealthRes.json();
    assert(
      'GET /api/health returns HTTP 200 with status "ok"',
      apiHealthRes.status === 200 && apiHealthData.status === 'ok'
    );

    // 3. Verify GET /api/incidents
    const getIncidentsRes = await fetch(`${baseUrl}/api/incidents`);
    const getIncidentsData = await getIncidentsRes.json();
    assert(
      'GET /api/incidents returns HTTP 200 with normalized array',
      getIncidentsRes.status === 200 && Array.isArray(getIncidentsData.incidents),
      `count=${getIncidentsData.count}`
    );

    // 4. Verify POST /api/incidents
    const testClientIncidentId = `audit_client_${Date.now()}_994821`;
    const postPayload = {
      client_incident_id: testClientIncidentId,
      incident_type: 'FIRE',
      title: 'Physical Device Audit Test Incident',
      description: 'Controlled audit verification for physical device readiness',
      severity: 'P2_HIGH',
      latitude: 13.256420,
      longitude: 76.478910,
      location_name: 'Tiptur Market Square',
      location_accuracy: 5.0,
      reporter_name: 'Auditor Phone',
      hazards: ['SMOKE']
    };

    console.log('⏳ Submitting POST /api/incidents...');
    const postRes = await fetch(`${baseUrl}/api/incidents`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-Idempotency-Key': testClientIncidentId
      },
      body: JSON.stringify(postPayload)
    });
    const postData = await postRes.json();

    assert(
      'POST /api/incidents returns HTTP 201 with server canonical ID',
      postRes.status === 201 && typeof postData.id === 'string' && postData.id.startsWith('INC-'),
      `id=${postData.id}, client=${postData.clientIncidentId}`
    );

    assert(
      'POST /api/incidents preserves high-precision GPS coordinates',
      postData.latitude === 13.256420 && postData.longitude === 76.478910,
      `lat=${postData.latitude}, lng=${postData.longitude}`
    );

    assert(
      'POST /api/incidents triggers AI triage & dispatch status',
      postData.dispatchStatus !== undefined && postData.aiAnalysis !== undefined,
      `status=${postData.status}, dispatchStatus=${postData.dispatchStatus}`
    );

    // 5. Verify Idempotent POST /api/incidents
    const dupRes = await fetch(`${baseUrl}/api/incidents`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-Idempotency-Key': testClientIncidentId
      },
      body: JSON.stringify(postPayload)
    });
    const dupData = await dupRes.json();
    assert(
      'Duplicate POST /api/incidents returns HTTP 200 without creating duplicate',
      dupRes.status === 200 && dupData.id === postData.id,
      `returned existing id=${dupData.id}`
    );

    // 6. Verify GET /api/incidents/:id
    const singleRes = await fetch(`${baseUrl}/api/incidents/${postData.id}`);
    const singleData = await singleRes.json();
    assert(
      'GET /api/incidents/:id returns single incident details',
      singleRes.status === 200 && singleData.id === postData.id && singleData.clientIncidentId === testClientIncidentId,
      `id=${singleData.id}`
    );

    // 7. Verify PATCH /api/incidents/:id
    const patchRes = await fetch(`${baseUrl}/api/incidents/${postData.id}`, {
      method: 'PATCH',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ description: 'Updated during configuration audit', severity: 'P1_CRITICAL' })
    });
    const patchData = await patchRes.json();
    assert(
      'PATCH /api/incidents/:id updates incident details without error',
      patchRes.status === 200 && patchData.success === true,
      `updatedSeverity=${patchData.record?.incidentDetails?.severity}`
    );

  } catch (err) {
    console.error('Audit execution error:', err);
    assert('Execution completed without uncaught exception', false, err.message);
  } finally {
    await new Promise((resolve) => server.close(resolve));
    console.log('================================================================');
    console.log(`🏁 AUDIT RESULTS: ${passed}/${total} PASSED`);
    console.log('================================================================');
    process.exit(passed === total ? 0 : 1);
  }
}

runAudit();
