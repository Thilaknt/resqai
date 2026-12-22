const fs = require('fs');
const path = require('path');
const axios = require('axios');

/**
 * Fast2SMS Provider Abstraction & Dispatch Engine — Phase 5.3 Upgraded
 * Features:
 * - Persistent delivery ledger surviving server restarts (`backend/data/sms_ledger.json`)
 * - Lifecycle states: QUEUED -> SENDING -> PROVIDER_ACCEPTED -> DELIVERED (only with provider receipt) | FAILED | UNKNOWN
 * - Never marks DELIVERED on provider acceptance alone
 * - Idempotency key tracking (prevents duplicate SMS transmissions for the same incident/alert)
 * - Retry handling with exponential backoff (max 3 attempts)
 * - Recipient safety checks (strictly prohibits dispatch to emergency shortcodes 112, 100, 101, 108, 911, 999)
 * - Safe test mode fallback for local test suites
 * - Complete security: never prints raw API keys or secrets in logs or responses
 */
class Fast2SMSService {
  constructor() {
    this.apiKey = process.env.FAST2SMS_API_KEY || null;
    this.baseUrl = 'https://www.fast2sms.com/dev/bulkV2';
    this.maxRetries = 3;
    this.backoffDelays = [1000, 2000, 4000]; // ms

    // Persistence path for SMS ledger (supports DATA_DIR isolation for tests)
    this.dataPath = process.env.DATA_DIR ? path.resolve(process.env.DATA_DIR) : path.join(__dirname, '../data');
    this.ledgerFilePath = path.join(this.dataPath, 'sms_ledger.json');

    // In-memory delivery ledger: idempotencyKey -> DeliveryRecord
    this.deliveryLedger = new Map();

    // Emergency shortcodes that must never be sent automated SMS alerts
    this.blockedShortcodes = new Set(['112', '100', '101', '108', '911', '999', '102']);

    this._loadLedger();
  }

  _loadLedger() {
    try {
      if (fs.existsSync(this.ledgerFilePath)) {
        const raw = fs.readFileSync(this.ledgerFilePath, 'utf8');
        const parsed = JSON.parse(raw);
        if (typeof parsed === 'object') {
          for (const [key, record] of Object.entries(parsed)) {
            this.deliveryLedger.set(key, record);
          }
          console.log(`📂 Loaded ${this.deliveryLedger.size} SMS delivery record(s) from persistent storage.`);
        }
      }
    } catch (err) {
      console.warn('⚠️ Could not load persisted SMS ledger:', err.message);
    }
  }

  _saveLedger() {
    try {
      if (!fs.existsSync(this.dataPath)) {
        fs.mkdirSync(this.dataPath, { recursive: true });
      }
      const ledgerObj = {};
      for (const [key, record] of this.deliveryLedger.entries()) {
        ledgerObj[key] = record;
      }
      // Atomic write pattern: write to temporary file then rename with fallback for Windows locking
      const tempPath = `${this.ledgerFilePath}.${Date.now()}.tmp`;
      fs.writeFileSync(tempPath, JSON.stringify(ledgerObj, null, 2), 'utf8');
      try {
        fs.renameSync(tempPath, this.ledgerFilePath);
      } catch (renameErr) {
        fs.copyFileSync(tempPath, this.ledgerFilePath);
        try { fs.unlinkSync(tempPath); } catch (_) {}
      }
    } catch (err) {
      console.warn('⚠️ Could not persist SMS ledger:', err.message);
    }
  }

  /**
   * Sanitize phone number (strip spaces, dashes, + prefix)
   */
  _cleanNumber(phone) {
    if (!phone) return '';
    return String(phone).replace(/[\s\-\+\(\)]/g, '');
  }

  /**
   * Mask phone number for safe logging (e.g., +91-XXXXX-XX541)
   */
  _maskPhone(phone) {
    const clean = this._cleanNumber(phone);
    if (clean.length < 5) return '***';
    const last3 = clean.slice(-3);
    return `+91-XXXXX-XX${last3}`;
  }

  /**
   * Safety check: reject national emergency shortcodes
   */
  _isEmergencyShortcode(phone) {
    const clean = this._cleanNumber(phone);
    return this.blockedShortcodes.has(clean);
  }

  /**
   * Get existing delivery record by idempotency key
   */
  getDeliveryRecord(idempotencyKey) {
    return this.deliveryLedger.get(idempotencyKey) || null;
  }

  /**
   * Clear ledger (used for test isolation)
   */
  clearLedger() {
    this.deliveryLedger.clear();
    this._saveLedger();
  }

  /**
   * Dispatch an authoritative emergency SMS with idempotency and retry handling
   * @param {Object} params
   * @param {string} params.to - Recipient phone number
   * @param {string} params.message - SMS text body
   * @param {string} [params.incidentId] - Incident ID for operational tracking
   * @param {string} [params.idempotencyKey] - Unique key to guarantee single delivery
   * @returns {Promise<Object>} Tracking record
   */
  async dispatchSMS({ to, message, incidentId = null, idempotencyKey = null }) {
    const cleanPhone = this._cleanNumber(to);
    const maskedPhone = this._maskPhone(to);

    // Validate phone number presence
    if (!cleanPhone) {
      return {
        status: 'FAILED',
        error: 'Recipient phone number is missing or invalid',
        idempotencyKey: idempotencyKey || 'none'
      };
    }

    // Safety check: Never spam or test against emergency service shortcodes
    if (this._isEmergencyShortcode(cleanPhone)) {
      console.warn(`🛑 BLOCKED: Attempt to send automated SMS to emergency service number ${cleanPhone}`);
      return {
        status: 'FAILED',
        error: `Safety policy violation: Dispatch to emergency shortcode ${cleanPhone} is strictly forbidden.`,
        idempotencyKey: idempotencyKey || 'none'
      };
    }

    // Idempotency check: if this alert was already submitted/accepted, return existing record
    const key = idempotencyKey || (incidentId ? `sms_${incidentId}_${cleanPhone}` : `sms_${Date.now()}_${cleanPhone}`);
    if (this.deliveryLedger.has(key)) {
      const existing = this.deliveryLedger.get(key);
      if (existing.status === 'PROVIDER_ACCEPTED' || existing.status === 'DELIVERED' || existing.status === 'SENDING') {
        console.log(`⏭️ Idempotent SMS request detected. Returning existing record for ${key}`);
        return existing;
      }
    }

    // Initialize tracking record in ledger with QUEUED status
    const record = {
      idempotencyKey: key,
      incidentId,
      toMasked: maskedPhone,
      status: 'QUEUED',
      attempts: 0,
      requestId: null,
      submittedAt: new Date().toISOString(),
      updatedAt: new Date().toISOString(),
      providerAcceptedAt: null,
      deliveredAt: null,
      error: null
    };
    this.deliveryLedger.set(key, record);
    this._saveLedger();

    // Execute with retry loop
    return await this._executeWithRetry(record, cleanPhone, message);
  }

  /**
   * Internal retry engine with exponential backoff
   */
  async _executeWithRetry(record, cleanPhone, message) {
    while (record.attempts < this.maxRetries) {
      record.attempts++;
      record.status = 'SENDING';
      record.updatedAt = new Date().toISOString();
      this._saveLedger();

      try {
        if (!this.apiKey || this.apiKey.includes('your_') || this.apiKey === 'placeholder') {
          // Safe failure when live credentials are not provided - never fabricate successful delivery
          if (process.env.ALLOW_TEST_SMS_MOCK === 'true') {
            record.status = 'PROVIDER_ACCEPTED';
            record.requestId = `test_req_${Date.now()}_${Math.random().toString(36).substring(2, 7)}`;
            record.providerAcceptedAt = new Date().toISOString();
            record.updatedAt = new Date().toISOString();
            this._saveLedger();
            console.log(`ℹ️ Test-mode SMS mock accepted for ${record.toMasked}. Request ID: ${record.requestId}`);
            return record;
          }
          record.status = 'NOT_CONFIGURED';
          record.error = 'SMS delivery not configured: FAST2SMS_API_KEY environment variable is missing or placeholder.';
          record.updatedAt = new Date().toISOString();
          this._saveLedger();
          console.warn(`⚠️ [Fast2SMS] Provider not configured for ${record.toMasked}: ${record.error}`);
          return record;
        }

        // Live Fast2SMS Bulk V2 Quick SMS API
        const response = await axios({
          method: 'post',
          url: this.baseUrl,
          headers: {
            'authorization': this.apiKey,
            'Content-Type': 'application/json'
          },
          data: {
            route: 'q',
            message: message,
            language: 'english',
            flash: 0,
            numbers: cleanPhone
          },
          timeout: 8000
        });

        if (response.data && response.data.return === true) {
          // Note: Provider acceptance is not equivalent to handset delivery.
          // Set status to PROVIDER_ACCEPTED, NOT DELIVERED.
          record.status = 'PROVIDER_ACCEPTED';
          record.requestId = response.data.request_id || `f2s_${Date.now()}`;
          record.providerAcceptedAt = new Date().toISOString();
          record.updatedAt = new Date().toISOString();
          this._saveLedger();
          console.log(`✅ Real SMS provider accepted for ${record.toMasked}. Request ID: ${record.requestId}`);
          return record;
        } else {
          const errMsg = response.data?.message || 'Fast2SMS returned false without specific error';
          record.error = Array.isArray(errMsg) ? errMsg.join(', ') : String(errMsg);
          console.warn(`⚠️ SMS attempt ${record.attempts} provider reject: ${record.error}`);
        }
      } catch (err) {
        const statusCode = err.response?.status || err.response?.data?.status_code;
        const rawErr = err.response?.data?.message || err.message;
        record.error = Array.isArray(rawErr) ? rawErr.join(', ') : String(rawErr);
        
        // Fast2SMS Error 411, 400 wallet block, or unactivated account: requires minimum qualifying transaction of 100 INR
        if (statusCode === 411 || statusCode === 400 && String(record.error).includes('100 INR') || 
            String(record.error).includes('411') || String(record.error).toLowerCase().includes('balance') || 
            String(record.error).toLowerCase().includes('recharge') || String(record.error).includes('100 INR')) {
          record.status = 'FAILED';
          record.error = `Provider Blocked (Action Required): Fast2SMS requires account owner to complete a qualifying wallet recharge of 100 INR or more before activating API route. Provider error: ${record.error}`;
          record.updatedAt = new Date().toISOString();
          this._saveLedger();
          console.warn(`🛑 Fast2SMS provider blocked for ${record.toMasked}: ${record.error}`);
          return record; // Exit early without burning retries
        }
        console.warn(`⚠️ SMS attempt ${record.attempts} error (HTTP ${statusCode}): ${record.error}`);
      }

      // If attempts remain, schedule backoff delay
      if (record.attempts < this.maxRetries) {
        const delayMs = this.backoffDelays[record.attempts - 1] || 2000;
        await new Promise(resolve => setTimeout(resolve, delayMs));
      }
    }

    // Max retries exceeded
    record.status = 'FAILED';
    record.updatedAt = new Date().toISOString();
    this._saveLedger();
    console.error(`❌ Permanent SMS delivery failure for ${record.toMasked} after ${record.attempts} attempts.`);
    return record;
  }

  /**
   * Record handset delivery receipt if provider callback is received
   */
  recordDeliveryReceipt(idempotencyKey, deliveryTimestamp = new Date().toISOString()) {
    const record = this.deliveryLedger.get(idempotencyKey);
    if (!record) return false;

    record.status = 'DELIVERED';
    record.deliveredAt = deliveryTimestamp;
    record.updatedAt = new Date().toISOString();
    this._saveLedger();
    return true;
  }
}

module.exports = new Fast2SMSService();
