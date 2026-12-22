import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'api_service.dart';

/// Structured Life-Safety Emergency Guidance Model
class EmergencyGuidanceModel {
  final String incidentType;
  final String categoryTitle;
  final String immediateAction;
  final List<String> criticalWarnings;
  final List<String> actionSteps;
  final String dispatcherEscalation;
  final String disclaimer;

  const EmergencyGuidanceModel({
    required this.incidentType,
    required this.categoryTitle,
    required this.immediateAction,
    required this.criticalWarnings,
    required this.actionSteps,
    required this.dispatcherEscalation,
    this.disclaimer = 'ADVISORY NOTICE: This first-aid and safety guidance is provided for immediate situational assistance while professional emergency responders are en route. It does NOT substitute for professional medical care, fire rescue, or law enforcement.',
  });

  factory EmergencyGuidanceModel.fromMap(Map<String, dynamic> map) {
    List<String> parseList(dynamic val) {
      if (val is List) return val.map((e) => e.toString()).toList();
      return [];
    }

    return EmergencyGuidanceModel(
      incidentType: map['matchedProtocol'] ?? map['incidentType'] ?? 'GENERAL',
      categoryTitle: map['categoryTitle'] ?? 'Emergency Advisory',
      immediateAction: map['immediateAction'] ?? 'Remain calm and stay in a safe position.',
      criticalWarnings: parseList(map['criticalWarnings']),
      actionSteps: parseList(map['actionSteps']),
      dispatcherEscalation: map['dispatcherEscalation'] ?? 'Emergency units notified.',
      disclaimer: map['disclaimer'] ?? 'Advisory emergency guidance. Does NOT replace professional emergency personnel.',
    );
  }
}

/// Client Emergency Guidance Service with deterministic offline fallback library
class EmergencyGuidanceService {
  static const Map<String, EmergencyGuidanceModel> _curatedLibrary = {
    'FIRE': EmergencyGuidanceModel(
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
      dispatcherEscalation: 'Fire & Rescue units dispatched. Stand clear of building perimeter.',
    ),

    'MEDICAL': EmergencyGuidanceModel(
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
      dispatcherEscalation: 'Ambulance & Emergency Medical Services notified. Paramedic en route.',
    ),

    'SEVERE_BLEEDING': EmergencyGuidanceModel(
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
      dispatcherEscalation: 'Trauma dispatch active. Medical unit en route.',
    ),

    'CARDIAC_ARREST': EmergencyGuidanceModel(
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
        'Push hard and fast: Compress chest 2 inches deep at a rate of 100 to 120 beats per minute (rhythm of "Stayin\' Alive").',
        'Allow chest to return to normal position between each compression.',
        'If another person is present, alternate rescuers every 2 minutes without stopping compressions for more than 5 seconds.'
      ],
      dispatcherEscalation: 'Priority 1 Medical Dispatch active. Emergency responders notified.',
    ),

    'ROAD_ACCIDENT': EmergencyGuidanceModel(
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
      dispatcherEscalation: 'Police Traffic Command & Ambulance units alerted.',
    ),

    'FLOOD': EmergencyGuidanceModel(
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
      dispatcherEscalation: 'Disaster Management & Flood Rescue boat teams notified.',
    ),

    'BUILDING_COLLAPSE': EmergencyGuidanceModel(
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
      dispatcherEscalation: 'Urban Search and Rescue (USAR) & Disaster Management teams notified.',
    ),

    'GENERAL': EmergencyGuidanceModel(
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
      dispatcherEscalation: 'Emergency dispatch coordination active.',
    ),
  };

  /// Match incident to emergency guidance protocol
  static EmergencyGuidanceModel getGuidance({
    required String incidentType,
    String? description,
  }) {
    final rawType = incidentType.toUpperCase();
    final desc = (description ?? '').toUpperCase();

    if (rawType.contains('FIRE') || desc.contains('FIRE') || desc.contains('SMOKE')) {
      return _curatedLibrary['FIRE']!;
    } else if (rawType.contains('BLEED') || desc.contains('BLEED') || desc.contains('HEMORRHAGE')) {
      return _curatedLibrary['SEVERE_BLEEDING']!;
    } else if (rawType.contains('CARDIAC') || desc.contains('HEART ATTACK') || desc.contains('UNCONSCIOUS') || desc.contains('CPR')) {
      return _curatedLibrary['CARDIAC_ARREST']!;
    } else if (rawType.contains('ROAD') || rawType.contains('ACCIDENT') || desc.contains('CRASH') || desc.contains('COLLISION')) {
      return _curatedLibrary['ROAD_ACCIDENT']!;
    } else if (rawType.contains('FLOOD') || desc.contains('FLOOD') || desc.contains('WATER')) {
      return _curatedLibrary['FLOOD']!;
    } else if (rawType.contains('COLLAPSE') || rawType.contains('EARTHQUAKE') || desc.contains('RUBBLE')) {
      return _curatedLibrary['BUILDING_COLLAPSE']!;
    } else if (rawType.contains('MEDIC') || desc.contains('INJUR') || desc.contains('PATIENT')) {
      return _curatedLibrary['MEDICAL']!;
    }

    return _curatedLibrary['GENERAL']!;
  }

  /// Asynchronously fetch remote guidance with instantaneous offline fallback
  static Future<EmergencyGuidanceModel> fetchGuidanceAsync({
    required String incidentType,
    String? description,
    String? token,
  }) async {
    final localProtocol = getGuidance(incidentType: incidentType, description: description);

    try {
      final baseUrl = ApiService.resolveExpressUrl();
      final url = Uri.parse('$baseUrl/notifications/emergency-guidance/$incidentType');
      final headers = <String, String>{'Content-Type': 'application/json'};
      if (token != null) headers['Authorization'] = 'Bearer $token';

      final response = await http.get(url, headers: headers).timeout(const Duration(seconds: 3));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return EmergencyGuidanceModel.fromMap(data);
      }
    } catch (e) {
      debugPrint('ℹ️ Using local curated emergency guidance library (offline/fast fallback): $e');
    }

    return localProtocol;
  }
}
