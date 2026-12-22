const assert = require('assert');
const smsProviderService = require('./services/smsProviderService');
const fast2smsService = require('./services/fast2smsService');
const notificationOrchestrator = require('./services/notificationOrchestrator');

async function runSmsProviderTests() {
  console.log('================================================================');
  console.log('RESQ AI — BACKEND SMS PROVIDER ARCHITECTURE TEST SUITE');
  console.log('================================================================');

  smsProviderService.clearLedger();

  // TEST 1: Shortcode Safety Policy Check
  console.log('\n[TEST 1] National Emergency Shortcode Blocking');
  const shortcodes = ['112', '100', '101', '108', '911', '999', '102'];
  for (const code of shortcodes) {
    const res = await smsProviderService.dispatchSMS({
      to: code,
      message: 'Automated test alert',
      idempotencyKey: `safety_test_${code}`
    });
    assert.strictEqual(res.status, 'FAILED');
    assert(res.error.includes('Safety policy violation'), `Shortcode ${code} must be blocked by safety policy`);
  }
  console.log('  ✅ All national emergency shortcodes strictly blocked from automated SMS dispatch.');

  // TEST 2: Phone Masking & Privacy (No PII Leakage)
  console.log('\n[TEST 2] Privacy & Phone Masking');
  const testPhone = '+919876543210';
  const masked = smsProviderService._maskPhone(testPhone);
  assert.strictEqual(masked, '+91-XXXXX-XX210');
  assert(!masked.includes('98765'), 'Raw phone digits must never be exposed');
  console.log(`  ✅ Recipient phone masked securely: ${masked}`);

  // TEST 3: Safe Failure When Provider is Unconfigured (Never Fabricate Success)
  console.log('\n[TEST 3] Safe Failure When Unconfigured');
  const origKey = smsProviderService.fast2smsApiKey;
  smsProviderService.fast2smsApiKey = null; // simulate missing credentials

  const unconfiguredRes = await smsProviderService.dispatchSMS({
    to: '9019075061',
    message: 'Test distress notification',
    idempotencyKey: `unconfigured_test_${Date.now()}`
  });
  assert.strictEqual(unconfiguredRes.status, 'NOT_CONFIGURED', 'Must return NOT_CONFIGURED when API credentials missing');
  assert.notStrictEqual(unconfiguredRes.status, 'PROVIDER_ACCEPTED', 'Must NEVER fabricate PROVIDER_ACCEPTED when credentials missing');
  assert(unconfiguredRes.error.includes('not configured'), 'Error message must clearly document unconfigured state');
  console.log('  ✅ Unconfigured provider safely reports NOT_CONFIGURED without fabricating success.');
  smsProviderService.fast2smsApiKey = origKey; // restore

  // TEST 4: Recipient Rate Limiting (Abuse Protection)
  console.log('\n[TEST 4] Recipient Rate Limiting');
  smsProviderService.rateLimits.clear();
  const rateLimitPhone = '917975419194';

  // Dispatch 3 allowed messages in mock mode
  for (let i = 1; i <= 3; i++) {
    const res = await smsProviderService.dispatchSMS({
      to: rateLimitPhone,
      message: `Test alert sequence #${i}`,
      idempotencyKey: `rate_seq_${i}_${Date.now()}`,
      providerOverride: 'MOCK'
    });
    assert.strictEqual(res.status, 'PROVIDER_ACCEPTED');
  }

  // 4th dispatch within 5 minutes must trigger RATE_LIMITED
  const rateLimitedRes = await smsProviderService.dispatchSMS({
    to: rateLimitPhone,
    message: 'Test alert sequence #4 (exceeds limit)',
    idempotencyKey: `rate_seq_4_${Date.now()}`,
    providerOverride: 'MOCK'
  });
  assert.strictEqual(rateLimitedRes.status, 'RATE_LIMITED');
  assert(rateLimitedRes.error.includes('Recipient rate limit exceeded'), 'Expected recipient rate limit error');
  console.log('  ✅ Rate limiting prevents SMS spam/flooding to individual emergency lines.');

  // TEST 5: Idempotency Tracking (Prevents Duplicate SMS)
  console.log('\n[TEST 5] Idempotency & Duplicate Prevention');
  const sharedKey = `idemp_test_${Date.now()}`;
  const firstSend = await smsProviderService.dispatchSMS({
    to: '9019075061',
    message: 'Original emergency alert',
    idempotencyKey: sharedKey,
    providerOverride: 'MOCK'
  });
  assert.strictEqual(firstSend.status, 'PROVIDER_ACCEPTED');

  // Re-sending with identical idempotencyKey must return existing record
  const secondSend = await smsProviderService.dispatchSMS({
    to: '9019075061',
    message: 'Original emergency alert (duplicate submission)',
    idempotencyKey: sharedKey,
    providerOverride: 'MOCK'
  });
  assert.strictEqual(secondSend.idempotencyKey, sharedKey);
  assert.strictEqual(secondSend.requestId, firstSend.requestId, 'Duplicate request must reuse original requestId');
  console.log('  ✅ Idempotency key verified: identical incident retries suppress duplicate SMS dispatches.');

  // TEST 6: Delivery Receipt Confirmation (Separate from Provider Acceptance)
  console.log('\n[TEST 6] Delivery Receipt Tracking');
  assert.strictEqual(firstSend.status, 'PROVIDER_ACCEPTED');
  assert.strictEqual(firstSend.deliveredAt, null, 'Must NOT be marked DELIVERED upon acceptance alone');

  const receiptRecorded = smsProviderService.recordDeliveryReceipt(sharedKey, '2026-10-28T07:45:00.000Z');
  assert.strictEqual(receiptRecorded, true, 'Receipt must update ledger');

  const updatedRecord = smsProviderService.getDeliveryRecord(sharedKey);
  assert.strictEqual(updatedRecord.status, 'DELIVERED');
  assert.strictEqual(updatedRecord.deliveredAt, '2026-10-28T07:45:00.000Z');
  console.log('  ✅ DLR confirmed: status transitions from PROVIDER_ACCEPTED to DELIVERED only upon provider callback.');

  // TEST 7: Payload Sanitization & Token Scrubbing
  console.log('\n[TEST 7] Payload Sanitization & Token Scrubbing');
  const sensitiveMsg = 'Fire at sector 4. Token: eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.password: secret123';
  const sanitized = smsProviderService._sanitizePayload(sensitiveMsg);
  assert(!sanitized.includes('eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9'), 'JWT/tokens must be scrubbed from SMS body');
  assert(!sanitized.includes('secret123'), 'Passwords must be scrubbed from SMS body');
  console.log('  ✅ Payload sanitization removes sensitive credentials and PII from outgoing SMS text.');

  // TEST 8: Official Emergency Services Separation (Fire & Rescue vs Medical vs Responder)
  console.log('\n[TEST 8] Operational Roles Verification');
  const recipientRegistry = require('./config/recipientRegistry');
  const stations = recipientRegistry.emergencyStations;
  assert(stations['AGY-FIRE-TIPTUR'], 'Fire & Rescue agency must be present');
  assert(stations['AGY-EMS-TIPTUR'], 'Medical emergency agency must be present');
  assert.strictEqual(stations['AGY-FIRE-TIPTUR'].contactPhone, '+919019075061');
  assert.strictEqual(stations['AGY-EMS-TIPTUR'].contactPhone, '+917975419194');
  assert.strictEqual(stations['AGY-VOLUNTEER-TIPTUR'], undefined, 'Volunteer role must remain purged');
  console.log('  ✅ Exactly two official agencies verified (Fire & Rescue + Medical EMS). Volunteer role purged.');

  console.log('\n================================================================');
  console.log('🎯 ALL 8 BACKEND SMS ARCHITECTURE TESTS PASSED SUCCESSFULLY');
  console.log('================================================================');
}

runSmsProviderTests().catch(err => {
  console.error('❌ Test failed with error:', err);
  process.exit(1);
});
