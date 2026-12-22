/**
 * Recipient Registry & Phone Normalization Engine — Phase 5.8
 * 
 * Provides configuration-based recipient resolution, E.164 phone normalization,
 * emergency service station coordinate mapping, and security masking.
 * 
 * Authorized Development & Testing Contact:
 * Number: 7760589665
 * Role: RESPONDER (Disaster Management & First Response Unit)
 * Agency: AGY-DISASTER-MGMT-TIPTUR
 */

class RecipientRegistry {
  constructor() {
    this.defaultCountryCode = '+91';

    // Authorized responder test contact from environment or fallback
    this.authorizedTestResponderPhone = process.env.AUTHORIZED_TEST_RESPONDER_PHONE || '7760589665';

    // Emergency Service Stations & Base Coordinates (Exactly TWO configured official services)
    this.emergencyStations = {
      'AGY-FIRE-TIPTUR': {
        agencyId: 'AGY-FIRE-TIPTUR',
        agencyName: 'Tiptur Fire & Rescue Command',
        serviceType: 'FIRE_RESCUE',
        latitude: 13.3210,
        longitude: 76.5350,
        contactPhone: '+919019075061',
        capabilities: ['FIRE', 'SEARCH_RESCUE', 'STRUCTURAL_COLLAPSE', 'WATER_RESCUE', 'HAZMAT_RESPONSE', 'DISASTER_MGMT']
      },
      'AGY-EMS-TIPTUR': {
        agencyId: 'AGY-EMS-TIPTUR',
        agencyName: 'Tiptur District Hospital Emergency Medical Services',
        serviceType: 'MEDICAL',
        latitude: 13.1820,
        longitude: 76.4150,
        contactPhone: '+917975419194',
        capabilities: ['MEDICAL', 'FIRST_AID', 'TRAUMA_CARE', 'AMBULANCE', 'CASUALTY_EVACUATION']
      }
    };
  }

  /**
   * Normalize any phone input into standard E.164 format.
   * Handles Indian 10-digit mobile numbers (+91) cleanly without duplicate country codes.
   * @param {string|number} rawPhone
   * @returns {string} E.164 phone number
   */
  normalizePhone(rawPhone) {
    if (!rawPhone) return '';
    const clean = String(rawPhone).replace(/[\s\-\(\)\.]/g, '');

    // Already E.164 format with +
    if (clean.startsWith('+')) {
      return clean;
    }

    // 10-digit Indian standard mobile number (starts with 6, 7, 8, or 9)
    if (/^[6-9]\d{9}$/.test(clean)) {
      return `${this.defaultCountryCode}${clean}`;
    }

    // 12-digit Indian number without + (e.g. 917760589665)
    if (/^91[6-9]\d{9}$/.test(clean)) {
      return `+${clean}`;
    }

    // Default: prefix with + if purely numeric
    if (/^\d{7,15}$/.test(clean)) {
      return `+${clean}`;
    }

    return clean;
  }

  /**
   * Mask phone number for secure logging (e.g., +91-XXXXX-XX665)
   * @param {string|number} phone
   * @returns {string} Masked string
   */
  maskPhone(phone) {
    const normalized = this.normalizePhone(phone);
    if (!normalized || normalized.length < 5) return '***';
    const last3 = normalized.slice(-3);
    const country = normalized.startsWith('+91') ? '+91' : '+XX';
    return `${country}-XXXXX-XX${last3}`;
  }

  /**
   * Check if a number is an emergency shortcode
   */
  isEmergencyShortcode(phone) {
    const clean = String(phone).replace(/[\s\-\+\(\)]/g, '');
    const blockedShortcodes = new Set(['112', '100', '101', '108', '911', '999', '102']);
    return blockedShortcodes.has(clean);
  }

  /**
   * Get authorized test responder profile for 7760589665
   */
  getAuthorizedTestResponder() {
    const normalized = this.normalizePhone(this.authorizedTestResponderPhone);
    return {
      userId: '96239d80-0c6a-4644-be4e-fcd384be0138',
      name: 'Authorized Ordinary Responder',
      phone: normalized,
      phoneMasked: this.maskPhone(normalized),
      role: 'RESPONDER',
      agencyId: null,
      agencyName: 'Ordinary Civilian Responders',
      latitude: 13.2580,
      longitude: 76.4820,
      capabilities: ['FIRST_AID', 'PERIMETER_WARNING', 'SAFE_DISTANCE_TRAFFIC_SUPPORT', 'SHELTER_COORDINATION'],
      availability: 'AVAILABLE',
      isAuthorizedTestContact: true
    };
  }

  /**
   * Get emergency service station details by agencyId
   */
  getStation(agencyId) {
    if (this.emergencyStations[agencyId]) return this.emergencyStations[agencyId];
    if (agencyId === 'AGY-POLICE-TIPTUR' || agencyId === 'AGY-DISASTER-MGMT-TIPTUR') {
      return this.emergencyStations['AGY-FIRE-TIPTUR'];
    }
    return null;
  }

  /**
   * Get all emergency service stations
   */
  getAllStations() {
    return Object.values(this.emergencyStations);
  }
}

module.exports = new RecipientRegistry();
