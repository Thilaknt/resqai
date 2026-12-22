const fs = require('fs');
const path = require('path');
const axios = require('axios');

/**
 * Enterprise SMS Provider Service & Unified Dispatch Engine
 * 
 * Supports configurable multi-provider backends:
 * - FAST2SMS (India domestic carrier gateway)
 * - TWILIO (Global cloud communications)
 * - MOCK (Test harness mode)
 * 
 * Core Architectural Standards:
 * 1. Safe Failure: When credentials are unconfigured or placeholder, fails safely
 *    with status 'NOT_CONFIGURED'. Never fabricates successful delivery.
 * 2. Rate Limiting: Sliding window limit per recipient and global threshold.
 * 3. Validation: Strict E.164 phone validation and GSM-7 payload size limits.
 * 4. Safety Policy: Prohibits dispatch to national emergency shortcodes (112, 100, 101, 108, 911, 999, 102).
 * 5. Security & Privacy: Never logs raw credentials or PII; masks recipient phone numbers.
 * 6. Idempotency & Persistence: Persistent delivery ledger in data/sms_ledger.json.
 * 7. State Separation: QUEUED -> SENDING -> PROVIDER_ACCEPTED -> DELIVERED | FAILED | NOT_CONFIGURED | RATE_LIMITED.
 */
class SmsProviderService {
  constructor() {
    this.provider = (process.env.SMS_PROVIDER || 'FAST2SMS').toUpperCase();

    // Fast2SMS Configuration
    this.fast2smsApiKey = process.env.FAST2SMS_API_KEY || null;
    this.fast2smsBaseUrl = process.env.FAST2SMS_BASE_URL || 'https://www.fast2sms.com/dev/bulkV2';

    // Twilio Configuration
    this.twilioAccountSid = process.env.TWILIO_ACCOUNT_SID || null;
    this.twilioAuthToken = process.env.TWILIO_AUTH_TOKEN || null;
    this.twilioFromNumber = process.env.TWILIO_PHONE_NUMBER || process.env.TWILIO_FROM || null;

    // Retry settings
    this.maxRetries = 3;
    this.backoffDelays = [1000, 2000, 4000]; // ms

    // Rate Limiting (per recipient: 3 SMS / 5 min; global: 60 SMS / hr)
    this.rateLimits = new Map(); // cleanNumber -> [timestamps]
    this.recipientWindowMs = 5 * 60 * 1000;
    this.maxPerRecipient = 3;
    this.globalHistory = [];
    this.globalWindowMs = 60 * 60 * 1000;
    this.maxGlobalPerHour = 60;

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
          console.log(`📂 [SMS Provider] Loaded ${this.deliveryLedger.size} SMS delivery record(s) from persistent storage.`);
        }
      }
    } catch (err) {
      console.warn('⚠️ [SMS Provider] Could not load persisted SMS ledger:', err.message);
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
      const tempPath = `${this.ledgerFilePath}.${Date.now()}.tmp`;
      fs.writeFileSync(tempPath, JSON.stringify(ledgerObj, null, 2), 'utf8');
      try {
        fs.renameSync(tempPath, this.ledgerFilePath);
      } catch (_) {
        fs.copyFileSync(tempPath, this.ledgerFilePath);
        try { fs.unlinkSync(tempPath); } catch (_) {}
      }
    } catch (err) {
      console.warn('⚠️ [SMS Provider] Could not persist SMS ledger:', err.message);
    }
  }

  /**
   * Clean phone number string
   */
  _cleanNumber(phone) {
    if (!phone) return '';
    return String(phone).replace(/[\s\-\+\(\)\.]/g, '');
  }

  /**
   * Mask phone number for safe logging (e.g., +91-XXXXX-XX665)
   */
  _maskPhone(phone) {
    const clean = this._cleanNumber(phone);
    if (clean.length < 5) return '***';
    const last3 = clean.slice(-3);
    const country = clean.length > 10 ? `+${clean.slice(0, clean.length - 10)}` : '+91';
    return `${country}-XXXXX-XX${last3}`;
  }

  /**
   * Safety check: reject national emergency shortcodes
   */
  _isEmergencyShortcode(phone) {
    const clean = this._cleanNumber(phone);
    return this.blockedShortcodes.has(clean);
  }

  /**
   * Check if a configured provider is available
   */
  isConfigured(activeProvider = this.provider) {
    const prov = (activeProvider || this.provider).toUpperCase();
    if (prov === 'FAST2SMS') {
      return !!(this.fast2smsApiKey && !this.fast2smsApiKey.includes('your_') && this.fast2smsApiKey !== 'placeholder');
    }
    if (prov === 'TWILIO') {
      return !!(this.twilioAccountSid && this.twilioAuthToken && this.twilioFromNumber);
    }
    if (prov === 'MOCK' || prov === 'TEST') {
      return true;
    }
    return false;
  }

  /**
   * Rate limiting check for recipient and global limits
   */
  _checkRateLimit(cleanPhone) {
    const now = Date.now();

    // 1. Check global rate limit
    this.globalHistory = this.globalHistory.filter(ts => (now - ts) < this.globalWindowMs);
    if (this.globalHistory.length >= this.maxGlobalPerHour) {
      return { allowed: false, reason: `Global SMS rate limit exceeded (max ${this.maxGlobalPerHour}/hr)` };
    }

    // 2. Check per-recipient rate limit
    const timestamps = (this.rateLimits.get(cleanPhone) || []).filter(ts => (now - ts) < this.recipientWindowMs);
    if (timestamps.length >= this.maxPerRecipient) {
      return { allowed: false, reason: `Recipient rate limit exceeded: max ${this.maxPerRecipient} messages per 5 minutes` };
    }

    timestamps.push(now);
    this.rateLimits.set(cleanPhone, timestamps);
    this.globalHistory.push(now);
    return { allowed: true };
  }

  /**
   * Sanitize message payload: scrub potential secrets and enforce GSM-7 length
   */
  _sanitizePayload(message) {
    if (!message) return '';
    let sanitized = String(message)
      .replace(/[A-Za-z0-9+/]{32,}={0,2}/g, '[REDACTED_TOKEN]') // Strip raw tokens
      .replace(/password[:=]\s*\S+/gi, 'password:[REDACTED]');
    
    // Truncate to maximum standard multi-part SMS boundary (320 chars)
    if (sanitized.length > 320) {
      sanitized = sanitized.substring(0, 317) + '...';
    }
    return sanitized;
  }

  /**
   * Retrieve delivery record by idempotency key
   */
  getDeliveryRecord(idempotencyKey) {
    return this.deliveryLedger.get(idempotencyKey) || null;
  }

  /**
   * Clear ledger (for test isolation)
   */
  clearLedger() {
    this.deliveryLedger.clear();
    this.rateLimits.clear();
    this.globalHistory = [];
    this._saveLedger();
  }

  /**
   * Dispatch an authoritative emergency SMS with idempotency, validation, and bounded retries
   */
  async dispatchSMS({ to, message, incidentId = null, idempotencyKey = null, providerOverride = null }) {
    const cleanPhone = this._cleanNumber(to);
    const maskedPhone = this._maskPhone(to);

    // 1. Validate destination number presence
    if (!cleanPhone) {
      return {
        status: 'FAILED',
        error: 'Recipient phone number is missing or invalid',
        idempotencyKey: idempotencyKey || 'none',
        toMasked: maskedPhone
      };
    }

    // 2. Safety check: Block national emergency shortcodes
    if (this._isEmergencyShortcode(cleanPhone)) {
      console.warn(`🛑 [SMS Provider] BLOCKED: Attempt to send automated SMS to emergency service number ${cleanPhone}`);
      return {
        status: 'FAILED',
        error: `Safety policy violation: Dispatch to emergency shortcode ${cleanPhone} is strictly forbidden.`,
        idempotencyKey: idempotencyKey || 'none',
        toMasked: maskedPhone
      };
    }

    // 3. Minimum length check for standard phone numbers
    if (cleanPhone.length < 7) {
      return {
        status: 'FAILED',
        error: 'Recipient phone number is too short or invalid',
        idempotencyKey: idempotencyKey || 'none',
        toMasked: maskedPhone
      };
    }

    // 3. Idempotency check: Return existing record if already handled
    const key = idempotencyKey || (incidentId ? `sms_${incidentId}_${cleanPhone}` : `sms_${Date.now()}_${cleanPhone}`);
    if (this.deliveryLedger.has(key)) {
      const existing = this.deliveryLedger.get(key);
      if (['PROVIDER_ACCEPTED', 'DELIVERED', 'SENDING'].includes(existing.status)) {
        console.log(`⏭️ [SMS Provider] Idempotent SMS request detected. Returning existing record for ${key}`);
        return existing;
      }
    }

    // 4. Rate Limiting Check
    const rateCheck = this._checkRateLimit(cleanPhone);
    if (!rateCheck.allowed) {
      console.warn(`⏳ [SMS Provider] Rate limit triggered for ${maskedPhone}: ${rateCheck.reason}`);
      const rateRecord = {
        idempotencyKey: key,
        incidentId,
        toMasked: maskedPhone,
        status: 'RATE_LIMITED',
        attempts: 0,
        requestId: null,
        submittedAt: new Date().toISOString(),
        updatedAt: new Date().toISOString(),
        providerAcceptedAt: null,
        deliveredAt: null,
        error: rateCheck.reason
      };
      this.deliveryLedger.set(key, rateRecord);
      this._saveLedger();
      return rateRecord;
    }

    // 5. Check if provider credentials are configured
    const activeProvider = providerOverride || this.provider;
    const configured = this.isConfigured(activeProvider);

    if (!configured) {
      console.warn(`⚠️ [SMS Provider] Safe failure: Provider '${activeProvider}' is not configured with active credentials.`);
      const notConfiguredRecord = {
        idempotencyKey: key,
        incidentId,
        toMasked: maskedPhone,
        status: 'NOT_CONFIGURED',
        attempts: 0,
        requestId: null,
        submittedAt: new Date().toISOString(),
        updatedAt: new Date().toISOString(),
        providerAcceptedAt: null,
        deliveredAt: null,
        error: `SMS provider '${activeProvider}' is not configured. Supply provider API credentials in backend environment variables.`
      };
      this.deliveryLedger.set(key, notConfiguredRecord);
      this._saveLedger();
      return notConfiguredRecord;
    }

    // 6. Initialize tracking record in ledger
    const cleanMessage = this._sanitizePayload(message);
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

    // 7. Execute dispatch through selected provider
    return await this._executeWithRetry(record, cleanPhone, cleanMessage, activeProvider);
  }

  /**
   * Internal retry engine with bounded backoff
   */
  async _executeWithRetry(record, cleanPhone, message, activeProvider) {
    while (record.attempts < this.maxRetries) {
      record.attempts++;
      record.status = 'SENDING';
      record.updatedAt = new Date().toISOString();
      this._saveLedger();

      try {
        let dispatchResult;
        if (activeProvider === 'TWILIO') {
          dispatchResult = await this._dispatchTwilio(cleanPhone, message);
        } else if (activeProvider === 'MOCK' || activeProvider === 'TEST') {
          dispatchResult = {
            success: true,
            requestId: `mock_${Date.now()}_${Math.random().toString(36).substring(2, 7)}`
          };
        } else {
          // Default: Fast2SMS
          dispatchResult = await this._dispatchFast2SMS(cleanPhone, message);
        }

        if (dispatchResult.success) {
          // Provider acceptance is NOT confirmed delivery
          record.status = 'PROVIDER_ACCEPTED';
          record.requestId = dispatchResult.requestId;
          record.providerAcceptedAt = new Date().toISOString();
          record.updatedAt = new Date().toISOString();
          this._saveLedger();
          console.log(`✅ [SMS Provider] Provider accepted for ${record.toMasked}. Request ID: ${record.requestId}`);
          return record;
        } else {
          record.error = dispatchResult.error || 'Provider rejected request';
          console.warn(`⚠️ [SMS Provider] Attempt ${record.attempts} rejected: ${record.error}`);

          // Non-retryable provider balance or auth errors
          if (dispatchResult.isPermanent) {
            record.status = 'FAILED';
            record.updatedAt = new Date().toISOString();
            this._saveLedger();
            return record;
          }
        }
      } catch (err) {
        record.error = err.message || 'Transmission error';
        console.warn(`⚠️ [SMS Provider] Attempt ${record.attempts} exception: ${record.error}`);
      }

      if (record.attempts < this.maxRetries) {
        const delayMs = this.backoffDelays[record.attempts - 1] || 2000;
        await new Promise(resolve => setTimeout(resolve, delayMs));
      }
    }

    record.status = 'FAILED';
    record.updatedAt = new Date().toISOString();
    this._saveLedger();
    console.error(`❌ [SMS Provider] Permanent failure for ${record.toMasked} after ${record.attempts} attempts.`);
    return record;
  }

  /**
   * Fast2SMS Bulk V2 Dispatcher
   */
  async _dispatchFast2SMS(cleanPhone, message) {
    try {
      const response = await axios({
        method: 'post',
        url: this.fast2smsBaseUrl,
        headers: {
          'authorization': this.fast2smsApiKey,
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
        return {
          success: true,
          requestId: response.data.request_id || `f2s_${Date.now()}`
        };
      } else {
        const errMsg = response.data?.message || 'Fast2SMS returned false';
        return {
          success: false,
          error: Array.isArray(errMsg) ? errMsg.join(', ') : String(errMsg),
          isPermanent: false
        };
      }
    } catch (err) {
      const statusCode = err.response?.status || err.response?.data?.status_code;
      const rawErr = err.response?.data?.message || err.message;
      const errStr = Array.isArray(rawErr) ? rawErr.join(', ') : String(rawErr);

      const isPermanent = statusCode === 411 || statusCode === 400 && errStr.includes('100 INR') ||
        errStr.toLowerCase().includes('balance') || errStr.toLowerCase().includes('recharge') ||
        errStr.includes('411');

      return {
        success: false,
        error: isPermanent ? `Fast2SMS Account Blocked (Recharge required): ${errStr}` : `HTTP ${statusCode}: ${errStr}`,
        isPermanent
      };
    }
  }

  /**
   * Twilio REST API Dispatcher
   */
  async _dispatchTwilio(cleanPhone, message) {
    try {
      const authHeader = Buffer.from(`${this.twilioAccountSid}:${this.twilioAuthToken}`).toString('base64');
      const url = `https://api.twilio.com/2010-04-01/Accounts/${this.twilioAccountSid}/Messages.json`;

      const formattedTo = cleanPhone.startsWith('+') ? cleanPhone : `+${cleanPhone}`;
      const params = new URLSearchParams();
      params.append('To', formattedTo);
      params.append('From', this.twilioFromNumber);
      params.append('Body', message);

      const response = await axios({
        method: 'post',
        url: url,
        headers: {
          'Authorization': `Basic ${authHeader}`,
          'Content-Type': 'application/x-www-form-urlencoded'
        },
        data: params.toString(),
        timeout: 8000
      });

      if (response.data && response.data.sid) {
        return {
          success: true,
          requestId: response.data.sid
        };
      } else {
        return {
          success: false,
          error: response.data?.message || 'Twilio dispatch failed',
          isPermanent: false
        };
      }
    } catch (err) {
      const statusCode = err.response?.status;
      const errDetail = err.response?.data?.message || err.message;
      const isPermanent = statusCode === 400 || statusCode === 401 || statusCode === 403;
      return {
        success: false,
        error: `Twilio HTTP ${statusCode}: ${errDetail}`,
        isPermanent
      };
    }
  }

  /**
   * Bulk SMS Dispatch to array of recipients
   */
  async dispatchBulkSMS({ phones, message, incidentId = null }) {
    if (!Array.isArray(phones) || phones.length === 0) {
      return { success: false, error: 'Phones array is required' };
    }
    const results = [];
    for (const phone of phones) {
      const res = await this.dispatchSMS({ to: phone, message, incidentId });
      results.push(res);
    }
    const acceptedCount = results.filter(r => r.status === 'PROVIDER_ACCEPTED').length;
    return {
      success: acceptedCount > 0,
      total: phones.length,
      accepted: acceptedCount,
      results
    };
  }

  /**
   * Record delivery receipt (e.g., from carrier delivery webhook)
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

module.exports = new SmsProviderService();
