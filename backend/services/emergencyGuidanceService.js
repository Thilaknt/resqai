/**
 * Emergency Guidance & First-Aid Advisory Service — Phase 5.8
 * 
 * Provides immediate, authoritative, incident-specific safety instructions
 * when professional responders are delayed, unacknowledged, or when requested.
 * 
 * Safety & Clinical Governance Principles:
 * 1. ZERO DISPATCH DELAY: Executes asynchronously; never delays SOS creation or notification.
 * 2. DETERMINISTIC PROTOCOL LIBRARY: Uses validated, curated emergency steps rather than
 *    unconstrained generative text for high-risk life-safety guidance.
 * 3. EXPLICIT ADVISORY DISCLAIMER: Clearly labels guidance as decision support, not a replacement
 *    for professional emergency personnel.
 * 4. CONCISE & ACTIONABLE: Formatted for extreme cognitive load under stress.
 */

class EmergencyGuidanceService {
  constructor() {
    this.guidanceLibrary = {
      'FIRE': {
        incidentType: 'FIRE',
        categoryTitle: 'Structure / Wildfire Emergency',
        immediateAction: 'Evacuate immediately to safe open air. Do NOT attempt to fight large flames.',
        criticalWarnings: [
          'DO NOT re-enter the building under ANY circumstances.',
          'Stay low to the floor where air is cooler and cleaner if smoke is present.',
          'Feel doors with the back of your hand before opening; if hot, do not open.'
        ],
        actionSteps: [
          'Sound immediate alarm and alert everyone in the immediate vicinity.',
          'Crawl low under smoke toward the nearest confirmed clear exit.',
          'Close doors behind you as you evacuate to slow the spread of fire.',
          'Assemble at designated exterior safe zone at least 100 meters away.',
          'Keep access roads clear for arriving Fire & Rescue units.'
        ],
        dispatcherEscalation: 'Fire & Rescue units dispatched. Stand clear of building perimeter.'
      },

      'MEDICAL': {
        incidentType: 'MEDICAL',
        categoryTitle: 'Medical / Trauma Emergency',
        immediateAction: 'Assess scene safety first. Ensure you are not putting yourself in danger.',
        criticalWarnings: [
          'DO NOT give food, water, or oral medications to an unconscious person.',
          'DO NOT move a person with suspected head, neck, or spine injury unless in immediate danger.',
          'If severe bleeding is present, apply firm, continuous direct pressure.'
        ],
        actionSteps: [
          'Check responsiveness: Tap shoulder and ask loudly: "Are you okay?"',
          'Check breathing: Look for chest rising and falling for 5 to 10 seconds.',
          'If unresponsive and not breathing normally: Begin CPR (push hard and fast in center of chest, 100-120 bpm).',
          'If bleeding: Apply clean cloth and press firmly directly on the wound without releasing.',
          'Keep the patient warm and calm until emergency medical personnel arrive.'
        ],
        dispatcherEscalation: 'Ambulance & Emergency Medical Services notified. Paramedic en route.'
      },

      'SEVERE_BLEEDING': {
        incidentType: 'SEVERE_BLEEDING',
        categoryTitle: 'Severe Hemorrhage / Uncontrolled Bleeding',
        immediateAction: 'Apply direct, continuous, heavy pressure immediately using clean cloth or palms.',
        criticalWarnings: [
          'DO NOT remove the cloth if it soaks through; place another layer directly on top.',
          'DO NOT remove any embedded objects; apply pressure around the object.',
          'Do NOT release pressure to check the wound.'
        ],
        actionSteps: [
          'Expose wound and press firmly with both hands using cleanest available cloth or gauze.',
          'Maintain unrelenting pressure for at least 10 continuous minutes.',
          'If on an arm or leg, elevate the limb above heart level while maintaining firm pressure.',
          'Keep patient lying down flat and cover with jacket/blanket to prevent shock.',
          'Monitor consciousness and breathing continuously.'
        ],
        dispatcherEscalation: 'Trauma dispatch active. Medical unit en route.'
      },

      'CARDIAC_ARREST': {
        incidentType: 'CARDIAC_ARREST',
        categoryTitle: 'Suspected Cardiac Arrest',
        immediateAction: 'Call for AED immediately and start hands-only chest compressions without delay.',
        criticalWarnings: [
          'Every minute without CPR reduces survival chance by 10%.',
          'Do not hesitate: Hands-only CPR is safe and life-saving.',
          'Do not stop compressions until patient breathes or medical crew takes over.'
        ],
        actionSteps: [
          'Place the heel of one hand in the center of the chest; place other hand on top and interlock fingers.',
          'Position shoulders directly over hands, keeping arms straight and elbows locked.',
          'Push hard and fast: Compress chest 2 inches deep at a rate of 100 to 120 beats per minute (to the rhythm of "Stayin\' Alive").',
          'Allow chest to return to normal position between each compression.',
          'If another person is present, alternate rescuers every 2 minutes without stopping compressions for more than 5 seconds.'
        ],
        dispatcherEscalation: 'Priority 1 Medical Dispatch active. Emergency responders notified.'
      },

      'ROAD_ACCIDENT': {
        incidentType: 'ROAD_ACCIDENT',
        categoryTitle: 'Motor Vehicle Crash / Highway Collision',
        immediateAction: 'Ensure scene safety: protect yourself and victims from oncoming traffic.',
        criticalWarnings: [
          'DO NOT move injured victims from vehicles unless there is active fire or explosion hazard.',
          'DO NOT remove a motorcyclist’s helmet unless they cannot breathe.',
          'Turn off ignition of damaged vehicles if safely reachable to prevent fire.'
        ],
        actionSteps: [
          'Turn on hazard lights and place reflective warning triangles or markers 50m behind collision.',
          'Ensure all walking individuals move off the roadway onto the shoulder or behind barriers.',
          'Support victim\'s head and neck in neutral position; instruct them not to turn or move.',
          'Control severe bleeding with direct pressure.',
          'Note vehicle numbers, number of injured, and inform approaching dispatchers.'
        ],
        dispatcherEscalation: 'Police Traffic Command & Ambulance units alerted.'
      },

      'FLOOD': {
        incidentType: 'FLOOD',
        categoryTitle: 'Flash Flood / Rising Water Hazard',
        immediateAction: 'Move to high ground immediately. Avoid moving flood water completely.',
        criticalWarnings: [
          'TURN AROUND, DON\'T DROWN: Just 6 inches of fast-moving water can knock you down; 12 inches can sweep a car away.',
          'DO NOT walk, swim, or drive through floodwater.',
          'STAY CLEAR of fallen power lines and electrical cables submerged in water.'
        ],
        actionSteps: [
          'Evacuate ground-level structures to highest sturdy floor or designated flood shelter.',
          'Disconnect electricity and gas mains if safe to do so before water enters.',
          'Keep life jackets or buoyant materials within immediate reach.',
          'Signal your exact location from roof or upper window using flashlight, bright cloth, or phone screen.',
          'Monitor ResQ AI live weather alerts and responder broadcast instructions.'
        ],
        dispatcherEscalation: 'Disaster Management & Flood Rescue boat teams notified.'
      },

      'BUILDING_COLLAPSE': {
        incidentType: 'BUILDING_COLLAPSE',
        categoryTitle: 'Structural Collapse / Earthquake Aftermath',
        immediateAction: 'Protect head and neck. Avoid sudden movements that could cause secondary collapse.',
        criticalWarnings: [
          'DO NOT light matches, lighters, or use open flame due to possible gas line leaks.',
          'DO NOT yell continuously: save oxygen and avoid inhaling dangerous dust.',
          'Cover mouth and nose with cloth or clothing.'
        ],
        actionSteps: [
          'If trapped under debris: tap rhythmically on a metal pipe or wall to signal search dogs and acoustic sensors.',
          'Shout only when you hear rescue crews directly overhead.',
          'Clear a small breathing space around face and chest.',
          'If uninjured outside: do not enter damaged structures; keep streets open for rescue cranes and ambulances.'
        ],
        dispatcherEscalation: 'Urban Search and Rescue (USAR) & Disaster Management teams notified.'
      },

      'GENERAL': {
        incidentType: 'GENERAL',
        categoryTitle: 'Emergency Situation Advisory',
        immediateAction: 'Maintain calm, assess your immediate perimeter, and stay in safe location.',
        criticalWarnings: [
          'Do not put yourself in danger to observe the incident.',
          'Keep your mobile phone battery conserved for responder coordination.',
          'Rely exclusively on verified emergency broadcasts.'
        ],
        actionSteps: [
          'Verify that you and those with you are in a secure, stable area.',
          'Keep your GPS enabled so incoming emergency units can home in on your position.',
          'Follow instructions from official emergency personnel upon arrival.'
        ],
        dispatcherEscalation: 'Emergency dispatch coordination active.'
      }
    };
  }

  /**
   * Resolve curated emergency guidance for a given incident
   * @param {Object} incident
   * @returns {Object} Structured guidance payload
   */
  getGuidanceForIncident(incident) {
    const rawType = String(incident.incidentType || 'GENERAL').toUpperCase();
    const desc = String(incident.description || '').toUpperCase();

    let matchedType = 'GENERAL';

    if (rawType.includes('FIRE') || desc.includes('FIRE') || desc.includes('SMOKE') || desc.includes('FLAME')) {
      matchedType = 'FIRE';
    } else if (rawType.includes('BLEED') || desc.includes('BLEED') || desc.includes('HEMORRHAGE') || desc.includes('CUT')) {
      matchedType = 'SEVERE_BLEEDING';
    } else if (rawType.includes('CARDIAC') || desc.includes('HEART ATTACK') || desc.includes('CARDIAC') || desc.includes('UNCONSCIOUS') || desc.includes('CPR')) {
      matchedType = 'CARDIAC_ARREST';
    } else if (rawType.includes('ROAD') || rawType.includes('ACCIDENT') || desc.includes('CRASH') || desc.includes('COLLISION')) {
      matchedType = 'ROAD_ACCIDENT';
    } else if (rawType.includes('FLOOD') || desc.includes('FLOOD') || desc.includes('SUBMERGED') || desc.includes('RISING WATER')) {
      matchedType = 'FLOOD';
    } else if (rawType.includes('COLLAPSE') || rawType.includes('EARTHQUAKE') || desc.includes('COLLAPSE') || desc.includes('RUBBLE')) {
      matchedType = 'BUILDING_COLLAPSE';
    } else if (rawType.includes('MEDIC') || desc.includes('INJUR') || desc.includes('PATIENT')) {
      matchedType = 'MEDICAL';
    }

    const protocol = this.guidanceLibrary[matchedType] || this.guidanceLibrary['GENERAL'];

    return {
      success: true,
      incidentId: incident.id || incident.clientIncidentId || 'unknown',
      matchedProtocol: matchedType,
      categoryTitle: protocol.categoryTitle,
      immediateAction: protocol.immediateAction,
      criticalWarnings: protocol.criticalWarnings,
      actionSteps: protocol.actionSteps,
      dispatcherEscalation: protocol.dispatcherEscalation,
      disclaimer: 'ADVISORY NOTICE: This first-aid and safety guidance is provided for immediate situational assistance while professional emergency responders are en route. It does NOT substitute for professional medical care, fire rescue, or law enforcement.',
      generatedAt: new Date().toISOString()
    };
  }
}

module.exports = new EmergencyGuidanceService();
