const axios = require('axios');

/**
 * ResQ AI Situational Intelligence & Emergency Triage Service
 * 
 * Supports:
 * 1. AI crisis understanding from incident description and evidence.
 * 2. Automated category, severity (1-5 & P1-P4), and hazard identification.
 * 3. Confidence score & uncertainty reporting.
 * 4. Evidence-based reasoning and concise summary.
 * 5. Emergency capability & service requirement mapping.
 * 6. Actionable recommendations for incident commanders.
 * 7. Transparent deterministic fallback when AI provider is unavailable.
 */
class GeminiService {
  constructor() {
    this.apiKey = process.env.GEMINI_API_KEY;
    this.candidateModels = [
      process.env.GEMINI_MODEL || 'gemini-3.8-flash',
      'gemini-3.5-flash',
      'gemini-2.5-flash',
      'gemini-flash-latest'
    ];
  }

  /**
   * Deterministic fallback triage engine executing when AI provider is unavailable
   */
  deterministicTriage(incidentOrText, reason = 'AI provider unavailable') {
    let text = '';
    let rawType = 'GENERAL';
    let rawSeverity = 'P2_HIGH';
    let trappedCount = 0;
    let injuriesCount = 0;

    if (typeof incidentOrText === 'string') {
      text = incidentOrText;
    } else if (typeof incidentOrText === 'object' && incidentOrText !== null) {
      text = `${incidentOrText.title || ''} ${incidentOrText.description || ''} ${incidentOrText.message || ''}`.trim();
      rawType = String(incidentOrText.incidentType || incidentOrText.type || 'GENERAL').toUpperCase();
      rawSeverity = String(incidentOrText.severity || 'P2_HIGH').toUpperCase();
      trappedCount = parseInt(incidentOrText.trappedPeopleCount || 0, 10);
      injuriesCount = parseInt(incidentOrText.injuriesCount || 0, 10);
    }

    const upper = text.toUpperCase();
    const requiredServices = new Set();
    const requiredCapabilities = new Set();
    const hazards = [];
    const recommendedActions = [];
    let severityNum = 3;
    let severityCode = 'P3_MODERATE';
    let assessedType = rawType !== 'GENERAL' && rawType !== 'UNKNOWN' ? rawType : 'GENERAL';
    let confidence = 0.82;
    const rationale = [];

    // Rule 1: FIRE
    if (upper.includes('FIRE') || upper.includes('FLAME') || upper.includes('BLAZE') || upper.includes('SMOKE') || rawType.includes('FIRE')) {
      assessedType = 'FIRE';
      requiredServices.add('FIRE_RESCUE');
      requiredCapabilities.add('FIRE');
      requiredCapabilities.add('SEARCH_RESCUE');
      hazards.push('FIRE', 'SMOKE_INHALATION');
      recommendedActions.push('Dispatch nearest Fire & Rescue unit immediately', 'Establish safety perimeter and evacuate adjacent structures');
      rationale.push('Active combustion / smoke indicators detected');
      severityNum = 4;
      severityCode = 'P2_HIGH';

      if (trappedCount > 0 || injuriesCount > 0 || upper.includes('TRAP') || upper.includes('BURN') || upper.includes('CASUALT')) {
        requiredServices.add('MEDICAL');
        requiredCapabilities.add('MEDICAL');
        requiredCapabilities.add('TRAUMA_CARE');
        hazards.push('ENTRAPMENT', 'BURN_INJURIES');
        recommendedActions.push('Alert trauma burn unit and dispatch advanced life support ambulance');
        rationale.push('Trapped occupants or severe burn casualties reported');
        severityNum = 5;
        severityCode = 'P1_CRITICAL';
      }
    }

    // Rule 2: MEDICAL DISTRESS / CASUALTY
    if (upper.includes('MEDIC') || upper.includes('HEART') || upper.includes('BLEED') || upper.includes('UNCONSCIOUS') ||
        upper.includes('INJUR') || upper.includes('CARDIAC') || rawType.includes('MEDIC') || injuriesCount > 0) {
      if (!requiredServices.has('FIRE_RESCUE')) assessedType = 'MEDICAL';
      requiredServices.add('MEDICAL');
      requiredCapabilities.add('MEDICAL');
      requiredCapabilities.add('FIRST_AID');
      hazards.push('MEDICAL_EMERGENCY');
      recommendedActions.push('Dispatch Emergency Medical Services (EMS) unit', 'Provide telephonic CPR / first-aid instructions');
      rationale.push('Severe physiological distress or physical trauma reported');
      if (severityNum < 4) {
        severityNum = 4;
        severityCode = 'P2_HIGH';
      }
    }

    // Rule 3: ROAD ACCIDENT / VEHICLE COLLISION
    if (upper.includes('ACCIDENT') || upper.includes('CRASH') || upper.includes('COLLISION') || upper.includes('OVERTURN') || rawType.includes('ACCIDENT')) {
      assessedType = 'ROAD_ACCIDENT';
      requiredServices.add('POLICE');
      requiredServices.add('MEDICAL');
      requiredCapabilities.add('ROAD_ACCIDENT');
      requiredCapabilities.add('TRAFFIC_CONTROL');
      requiredCapabilities.add('MEDICAL');
      hazards.push('TRAFFIC_HAZARD', 'VEHICLE_DAMAGE');
      recommendedActions.push('Dispatch traffic police and nearest ambulance', 'Secure road sector to prevent secondary collisions');
      rationale.push('Vehicular collision on roadway');
      severityNum = 4;
      severityCode = 'P2_HIGH';

      if (trappedCount > 0 || upper.includes('PINNED') || upper.includes('TRAPPED')) {
        requiredServices.add('FIRE_RESCUE');
        requiredCapabilities.add('SEARCH_RESCUE');
        hazards.push('VICTIM_ENTRAPMENT');
        recommendedActions.push('Deploy hydraulic extrication jaws-of-life unit');
        rationale.push('Occupant pinned inside wreckage');
        severityNum = 5;
        severityCode = 'P1_CRITICAL';
      }
    }

    // Rule 4: FLOOD / WATER HAZARD
    if (upper.includes('FLOOD') || upper.includes('SUBMERG') || upper.includes('DROWN') || upper.includes('RISING WATER') || rawType.includes('FLOOD')) {
      assessedType = 'FLOOD';
      requiredServices.add('DISASTER_MGMT');
      requiredServices.add('FIRE_RESCUE');
      requiredCapabilities.add('FLOOD');
      requiredCapabilities.add('WATER_RESCUE');
      hazards.push('FLOOD_WATERS', 'DROWNING_RISK');
      recommendedActions.push('Deploy inflatable rescue boats (IRB) and swift-water rescue teams', 'Initiate low-lying sector evacuation');
      rationale.push('Water submergence hazard detected');
      severityNum = 4;
      severityCode = 'P2_HIGH';
    }

    // Rule 5: STRUCTURAL COLLAPSE / EARTHQUAKE (avoid matching medical "patient collapsed")
    const isMedicalType = rawType.includes('MEDIC') || rawType.includes('HEALTH');
    const hasStructuralCollapseCue = !isMedicalType && (
      upper.includes('BUILDING COLLAPS') || upper.includes('STRUCTURE COLLAPS') ||
      upper.includes('ROOF COLLAPS') || upper.includes('WALL COLLAPS') ||
      upper.includes('FLOOR COLLAPS') || upper.includes('BRIDGE COLLAPS') ||
      (upper.includes('COLLAPSE') && !upper.includes('PATIENT') && !upper.includes('PERSON') && !upper.includes('CHEST PAIN') && !upper.includes('FAINT'))
    );
    if (hasStructuralCollapseCue || upper.includes('EARTHQUAKE') || upper.includes('DEBRIS') || upper.includes('RUBBLE') || rawType.includes('COLLAPSE')) {
      assessedType = 'BUILDING_COLLAPSE';
      requiredServices.add('DISASTER_MGMT');
      requiredServices.add('FIRE_RESCUE');
      requiredServices.add('MEDICAL');
      requiredCapabilities.add('SEARCH_RESCUE');
      requiredCapabilities.add('HEAVY_EQUIPMENT');
      hazards.push('STRUCTURAL_INSTABILITY', 'FALLING_DEBRIS');
      recommendedActions.push('Mobilize Urban Search & Rescue (USAR) team and canine/acoustic detectors', 'Establish casualty collection point');
      rationale.push('Structural failure or collapse reported');
      severityNum = 5;
      severityCode = 'P1_CRITICAL';
    }

    // Default Fallback
    if (requiredServices.size === 0) {
      requiredServices.add('DISASTER_MGMT');
      requiredServices.add('POLICE');
      requiredCapabilities.add('GENERAL');
      hazards.push('SITUATION_ASSESSMENT_REQUIRED');
      recommendedActions.push('Contact reporter to verify situational facts', 'Dispatch local field officer for on-scene verification');
      rationale.push('General distress reported; multi-agency response standby');
      confidence = 0.70;
    }

    if (rawSeverity === 'P1_CRITICAL') {
      severityNum = 5;
      severityCode = 'P1_CRITICAL';
    }

    return {
      summary: `Emergency response protocol initiated for ${assessedType}. ${rationale.join('; ')}.`,
      incidentType: assessedType,
      severity: severityCode,
      severityScore: severityNum,
      confidence,
      peopleAffected: trappedCount + injuriesCount > 0 ? (trappedCount + injuriesCount) : null,
      hazards: Array.from(new Set(hazards)),
      requiredServices: Array.from(requiredServices),
      requiredCapabilities: Array.from(requiredCapabilities),
      recommendedActions,
      assessmentReason: `[Deterministic Fallback] ${rationale.join(' | ')}. Reason: ${reason}`,
      isGenuine: true,
      analysisType: 'DETERMINISTIC_FALLBACK',
      providerStatus: 'FALLBACK_DETERMINISTIC',
      providerError: reason,
      analyzedAt: new Date().toISOString()
    };
  }

  /**
   * Comprehensive Crisis Situational Analysis using Gemini AI with seamless deterministic fallback
   * @param {Object|string} incidentOrText - Incident data or description
   * @returns {Promise<Object>} Rich AI Analysis object matching IncidentAiAnalysisData contract
   */
  async analyzeEmergencyIncident(incidentOrText) {
    let messageText = '';
    let incidentDetails = {};

    if (typeof incidentOrText === 'string') {
      messageText = incidentOrText;
    } else if (typeof incidentOrText === 'object' && incidentOrText !== null) {
      incidentDetails = incidentOrText;
      messageText = `Title: ${incidentOrText.title || 'N/A'}\n` +
                    `Incident Type: ${incidentOrText.incidentType || incidentOrText.type || 'N/A'}\n` +
                    `Description: ${incidentOrText.description || incidentOrText.message || 'N/A'}\n` +
                    `Location: ${incidentOrText.locationName || 'N/A'}\n` +
                    `Reported Severity: ${incidentOrText.severity || 'N/A'}\n` +
                    `Trapped People: ${incidentOrText.trappedPeopleCount || 0}\n` +
                    `Injuries: ${incidentOrText.injuriesCount || 0}`;
    }

    if (!messageText.trim()) {
      return this.deterministicTriage(incidentOrText, 'Empty message text');
    }

    if (!this.apiKey) {
      return this.deterministicTriage(incidentOrText, 'GEMINI_API_KEY environment variable is not configured');
    }

    // Try candidate models in order of capability and speed
    for (const model of this.candidateModels) {
      try {
        const apiUrl = `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=${this.apiKey}`;
        const prompt = `You are ResQ AI's elite emergency response intelligence engine.
Analyze the following citizen emergency report and produce an authoritative, evidence-based disaster triage JSON object.

Incident Input:
${messageText}

Requirements:
1. "summary": Concise 1-2 sentence operational summary of the crisis.
2. "incident_type": Standardized emergency type from ['FIRE', 'MEDICAL', 'ROAD_ACCIDENT', 'FLOOD', 'BUILDING_COLLAPSE', 'EARTHQUAKE', 'CYCLONE', 'LANDSLIDE', 'HAZMAT', 'SECURITY', 'GENERAL'].
3. "severity": Categorical priority from ['P1_CRITICAL', 'P2_HIGH', 'P3_MODERATE', 'P4_LOW'].
4. "severity_score": Integer 1-5 (5 = life-threatening critical, 1 = minor informational).
5. "confidence": Float 0.0 to 1.0 reflecting certainty based on available details.
6. "is_genuine": Boolean (true if genuine distress, false if prank/test).
7. "people_affected": Integer or null if unknown.
8. "hazards": Array of identified threats (e.g. ['FIRE', 'SMOKE_INHALATION', 'BLOCKED_ROAD', 'TOXIC_GAS']).
9. "required_services": Array of necessary agencies from ['FIRE_RESCUE', 'MEDICAL', 'POLICE', 'DISASTER_MGMT'].
10. "required_capabilities": Array of specific technical assets needed from ['FIRE', 'SEARCH_RESCUE', 'FIRST_AID', 'TRAUMA_CARE', 'WATER_RESCUE', 'ROAD_ACCIDENT', 'TRAFFIC_CONTROL', 'HEAVY_EQUIPMENT', 'HAZMAT'].
11. "recommended_actions": Array of 2-4 actionable priority directives for the emergency dispatcher.
12. "assessment_reason": Evidence-based justification explaining why this priority and these services were selected.

Output strictly valid JSON without any markdown formatting or code blocks:`;

        const response = await axios.post(
          apiUrl,
          { contents: [{ parts: [{ text: prompt }] }] },
          { timeout: 7000, headers: { 'Content-Type': 'application/json' } }
        );

        const candidates = response.data?.candidates;
        if (!candidates || candidates.length === 0) {
          continue;
        }

        const rawText = candidates[0].content?.parts?.[0]?.text || '';
        const cleaned = rawText.replace(/```json/gi, '').replace(/```/g, '').trim();
        const parsed = JSON.parse(cleaned);

        return {
          summary: parsed.summary || 'Emergency incident analyzed by ResQ AI.',
          incidentType: parsed.incident_type || parsed.incidentType || 'GENERAL',
          severity: parsed.severity || (parsed.severity_score >= 5 ? 'P1_CRITICAL' : parsed.severity_score >= 4 ? 'P2_HIGH' : 'P3_MODERATE'),
          severityScore: parsed.severity_score || 4,
          confidence: typeof parsed.confidence === 'number' ? parsed.confidence : 0.90,
          peopleAffected: parsed.people_affected || null,
          hazards: Array.isArray(parsed.hazards) ? parsed.hazards : [],
          requiredServices: Array.isArray(parsed.required_services) ? parsed.required_services : ['DISASTER_MGMT'],
          requiredCapabilities: Array.isArray(parsed.required_capabilities) ? parsed.required_capabilities : ['GENERAL'],
          recommendedActions: Array.isArray(parsed.recommended_actions) ? parsed.recommended_actions : ['Dispatch nearest emergency responders'],
          assessmentReason: parsed.assessment_reason || 'AI situational assessment derived from citizen report indicators.',
          isGenuine: parsed.is_genuine !== false,
          analysisType: 'GEMINI_AI',
          providerStatus: 'SUCCESS',
          modelUsed: model,
          analyzedAt: new Date().toISOString()
        };
      } catch (err) {
        const errorMsg = err.response?.data?.error?.message || err.message;
        console.warn(`⚠️ Gemini API model ${model} unavailable: ${errorMsg}`);
        // Try next candidate model
      }
    }

    // If all models failed or timed out, execute transparent deterministic fallback
    return this.deterministicTriage(incidentOrText, 'All Gemini AI candidate models returned error or timed out');
  }

  /**
   * Legacy wrapper for backwards compatibility with alertRoutes.js
   */
  async analyzeEmergency(message) {
    const analysis = await this.analyzeEmergencyIncident(message);
    return {
      severity: analysis.severityScore || (analysis.severity === 'P1_CRITICAL' ? 5 : analysis.severity === 'P2_HIGH' ? 4 : 3),
      isGenuine: analysis.isGenuine !== false,
      analysis: analysis.summary,
      fullAnalysis: analysis
    };
  }
}

module.exports = new GeminiService();
