const fs = require('fs');
const path = require('path');
const axios = require('axios');
const recipientRegistry = require('../config/recipientRegistry');

/**
 * WhatsApp Business API Integration Service — Phase 6.0 / 6.4 Hardened
 * 
 * Provides automated WhatsApp alert dispatch for ResQ AI emergencies via Meta Cloud API.
 * Follows strict delivery governance:
 * - When credentials (token, phone number ID) are missing: returns status 'BLOCKED'.
 * - NEVER simulates successful WhatsApp delivery when credentials are missing or invalid.
 * - Never fails other notification channels when WhatsApp is unconfigured or encounters an error.
 * - Distinguishes PROVIDER_ACCEPTED vs DELIVERED (DELIVERED only occurs via authenticated webhook callback).
 * - Enforces idempotency per incident and recipient.
 * - Persistent delivery ledger surviving server restarts (`backend/data/whatsapp_ledger.json`).
 * - Replay-safe webhook processing.
 * - Strictly blocks emergency shortcodes (112, 100, 911, etc.).
 * - Masks phone numbers in logs.
 * - Handles rate limits (HTTP 429), timeouts, and invalid credentials (HTTP 401/403).
 */
class WhatsAppService {
  constructor() {
    this.apiToken = process.env.WHATSAPP_API_TOKEN || null;
    this.phoneNumberId = process.env.WHATSAPP_PHONE_NUMBER_ID || null;
    this.businessAccountId = process.env.WHATSAPP_BUSINESS_ACCOUNT_ID || null;
    this.webhookVerifyToken = process.env.WHATSAPP_WEBHOOK_VERIFY_TOKEN || 'resq_ai_webhook_verify_secret';

    this.dataPath = process.env.DATA_DIR ? path.resolve(process.env.DATA_DIR) : path.join(__dirname, '../data');
    this.ledgerFilePath = path.join(this.dataPath, 'whatsapp_ledger.json');

    // In-memory tracking ledger: idempotencyKey -> DeliveryRecord
    this.deliveryLedger = new Map();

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
          console.log(`📂 Loaded ${this.deliveryLedger.size} WhatsApp delivery record(s) from persistent storage.`);
        }
      }
    } catch (err) {
      console.warn('⚠️ Could not load persisted WhatsApp ledger:', err.message);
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
      console.warn('⚠️ Could not persist WhatsApp ledger:', err.message);
    }
  }

  /**
   * Determine exact missing configuration keys
   * @returns {string[]} List of missing environment variable names
   */
  getMissingConfigurations() {
    const missing = [];
    if (!this.apiToken || this.apiToken.includes('placeholder') || this.apiToken.includes('your_')) {
      missing.push('WHATSAPP_API_TOKEN');
    }
    if (!this.phoneNumberId || this.phoneNumberId.includes('placeholder')) {
      missing.push('WHATSAPP_PHONE_NUMBER_ID');
    }
    return missing;
  }

  /**
   * Check whether WhatsApp Business API is fully configured with live credentials
   */
  isConfigured() {
    return this.getMissingConfigurations().length === 0;
  }

  /**
   * Dispatch an authoritative emergency WhatsApp notification
   * @param {Object} params
   * @param {string} params.to - Recipient phone number
   * @param {string} params.message - Emergency alert text
   * @param {string} [params.incidentId] - Incident ID
   * @param {string} [params.idempotencyKey] - Unique idempotency key
   * @returns {Promise<Object>} Tracking record
   */
  async dispatchWhatsApp({ to, message, incidentId = null, idempotencyKey = null }) {
    const normalizedPhone = recipientRegistry.normalizePhone(to);
    const maskedPhone = recipientRegistry.maskPhone(to);

    // 1. Phone number presence check
    if (!normalizedPhone) {
      return {
        channel: 'WHATSAPP',
        status: 'FAILED',
        toMasked: maskedPhone,
        error: 'Recipient phone number is missing or invalid',
        idempotencyKey: idempotencyKey || 'none',
        timestamp: new Date().toISOString()
      };
    }

    // 2. Safety shortcode check: strictly block emergency shortcodes
    if (recipientRegistry.isEmergencyShortcode(normalizedPhone)) {
      console.warn(`🛑 BLOCKED: Attempt to send automated WhatsApp to emergency service number ${normalizedPhone}`);
      return {
        channel: 'WHATSAPP',
        status: 'FAILED',
        toMasked: maskedPhone,
        error: `Safety policy violation: Dispatch to emergency shortcode ${normalizedPhone} is strictly forbidden.`,
        idempotencyKey: idempotencyKey || 'none',
        timestamp: new Date().toISOString()
      };
    }

    // 3. Configuration check (Rule 1: Leave explicitly BLOCKED if credentials missing, NEVER simulate delivery)
    const missingKeys = this.getMissingConfigurations();
    if (missingKeys.length > 0) {
      const blockedRecord = {
        channel: 'WHATSAPP',
        status: 'BLOCKED',
        toMasked: maskedPhone,
        error: `WhatsApp Meta Cloud API is BLOCKED: Missing required backend configuration [${missingKeys.join(', ')}].`,
        missingConfigurations: missingKeys,
        activationSteps: [
          '1. Create a Meta for Developers app with WhatsApp product enabled.',
          '2. Generate a permanent System User Access Token with whatsapp_business_messaging permission.',
          '3. Obtain your Phone Number ID from WhatsApp > API Setup in Meta App Dashboard.',
          '4. Add WHATSAPP_API_TOKEN and WHATSAPP_PHONE_NUMBER_ID to backend/.env.',
          '5. Restart Express backend server.'
        ],
        idempotencyKey: idempotencyKey || 'none',
        timestamp: new Date().toISOString()
      };
      return blockedRecord;
    }

    // 4. Idempotency check: prevent duplicate WhatsApp alerts
    const key = idempotencyKey || `wa_${incidentId || Date.now()}_${normalizedPhone.replace(/\+/g, '')}`;
    if (this.deliveryLedger.has(key)) {
      const existing = this.deliveryLedger.get(key);
      if (existing.status === 'PROVIDER_ACCEPTED' || existing.status === 'DELIVERED') {
        console.log(`⏭️ Idempotent WhatsApp request detected. Returning existing record for ${key}`);
        return existing;
      }
    }

    // Initialize in-flight record
    const record = {
      channel: 'WHATSAPP',
      idempotencyKey: key,
      incidentId,
      toMasked: maskedPhone,
      status: 'SENDING',
      messageId: null,
      submittedAt: new Date().toISOString(),
      providerAcceptedAt: null,
      deliveredAt: null,
      error: null
    };
    this.deliveryLedger.set(key, record);

    // 5. Live Meta WhatsApp Cloud API transmission (Graph API v19.0)
    try {
      // E.164 without leading '+' for Meta Graph API
      const recipientDigits = normalizedPhone.replace(/^\+/, '');
      const url = `https://graph.facebook.com/v19.0/${this.phoneNumberId}/messages`;

      const payload = {
        messaging_product: 'whatsapp',
        recipient_type: 'individual',
        to: recipientDigits,
        type: 'text',
        text: {
          preview_url: false,
          body: message
        }
      };

      const response = await axios({
        method: 'post',
        url: url,
        headers: {
          'Authorization': `Bearer ${this.apiToken}`,
          'Content-Type': 'application/json'
        },
        data: payload,
        timeout: 8000 // 8 second network timeout
      });

      if (response.data && response.data.messages && response.data.messages.length > 0) {
        // Provider accepted message for transmission
        record.status = 'PROVIDER_ACCEPTED';
        record.messageId = response.data.messages[0].id;
        record.providerAcceptedAt = new Date().toISOString();
        console.log(`✅ WhatsApp message accepted by Meta Cloud API for ${maskedPhone}. WAMID: ${record.messageId}`);
        this._saveLedger();
        return record;
      } else {
        record.status = 'FAILED';
        record.error = 'WhatsApp API returned HTTP 200 without message ID in response';
        this._saveLedger();
        return record;
      }
    } catch (err) {
      if (err.code === 'ECONNABORTED' || err.message.includes('timeout')) {
        record.status = 'FAILED';
        record.error = 'WhatsApp provider request timed out (network timeout)';
      } else if (err.response) {
        const httpStatus = err.response.status;
        const metaError = err.response.data?.error || {};
        const metaMsg = metaError.message || err.message;
        const metaCode = metaError.code;

        if (httpStatus === 401 || httpStatus === 403) {
          record.status = 'FAILED';
          record.error = `Invalid WhatsApp credentials (HTTP ${httpStatus}): ${metaMsg}`;
        } else if (httpStatus === 429 || metaCode === 80007 || metaCode === 130429) {
          record.status = 'FAILED';
          record.error = `WhatsApp rate limit exceeded (HTTP 429): ${metaMsg}`;
        } else {
          record.status = 'FAILED';
          record.error = `WhatsApp provider rejected request (HTTP ${httpStatus}, code ${metaCode}): ${metaMsg}`;
        }
      } else {
        record.status = 'FAILED';
        record.error = `WhatsApp network error: ${err.message}`;
      }

      console.warn(`⚠️ WhatsApp dispatch error for ${maskedPhone}: ${record.error}`);
      this._saveLedger();
      return record;
    }
  }

  /**
   * Process Meta WhatsApp Webhook Callback for delivery status updates (DLR)
   * Transitions state from PROVIDER_ACCEPTED -> DELIVERED or FAILED
   * Replay-safe: duplicate DLR webhooks will not corrupt history or crash
   * @param {Object} webhookBody
   * @returns {Object} Result of processing
   */
  processWebhookEvent(webhookBody) {
    if (!webhookBody || !webhookBody.entry) {
      return { handled: false, error: 'Invalid webhook payload structure' };
    }

    let processedCount = 0;
    let duplicateCount = 0;
    for (const entry of webhookBody.entry) {
      for (const change of (entry.changes || [])) {
        const value = change.value;
        if (value && value.statuses) {
          for (const statusObj of value.statuses) {
            const wamid = statusObj.id;
            const waStatus = statusObj.status; // 'sent', 'delivered', 'read', 'failed'
            const timestamp = statusObj.timestamp ? new Date(parseInt(statusObj.timestamp, 10) * 1000).toISOString() : new Date().toISOString();

            // Locate in ledger by messageId
            for (const [key, record] of this.deliveryLedger.entries()) {
              if (record.messageId === wamid) {
                if (record.status === 'DELIVERED') {
                  // Replay detected, already confirmed delivered
                  duplicateCount++;
                  break;
                }
                if (waStatus === 'delivered' || waStatus === 'read') {
                  record.status = 'DELIVERED';
                  record.deliveredAt = timestamp;
                  processedCount++;
                } else if (waStatus === 'failed') {
                  record.status = 'FAILED';
                  record.error = statusObj.errors ? JSON.stringify(statusObj.errors) : 'Delivery failed at carrier';
                  processedCount++;
                }
                break;
              }
            }
          }
        }
      }
    }

    if (processedCount > 0) {
      this._saveLedger();
    }

    return { handled: true, processedCount, duplicateCount };
  }

  /**
   * Verify Webhook Subscription Challenge from Meta
   */
  verifyWebhook(mode, token, challenge) {
    if (mode === 'subscribe' && token === this.webhookVerifyToken) {
      return challenge;
    }
    return null;
  }
}

module.exports = new WhatsAppService();
