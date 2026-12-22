class WeatherModel {
  final double latitude;
  final double longitude;
  final String locationName;
  final double temperature;
  final String temperatureUnit;
  final double windSpeed;
  final String windSpeedUnit;
  final double precipitation;
  final String precipitationUnit;
  final int weatherCode;
  final String weatherCondition;
  final int humidity;
  final String riskLevel; // LOW, ELEVATED, HIGH
  final String riskAdvisory;
  final String source;
  final DateTime timestamp;

  WeatherModel({
    required this.latitude,
    required this.longitude,
    required this.locationName,
    required this.temperature,
    this.temperatureUnit = '°C',
    required this.windSpeed,
    this.windSpeedUnit = 'km/h',
    required this.precipitation,
    this.precipitationUnit = 'mm/h',
    required this.weatherCode,
    required this.weatherCondition,
    this.humidity = 75,
    this.riskLevel = 'LOW',
    required this.riskAdvisory,
    this.source = 'Open-Meteo Weather Intelligence',
    required this.timestamp,
  });

  bool get isElevatedRisk => riskLevel == 'ELEVATED' || riskLevel == 'HIGH';
  bool get isHighRisk => riskLevel == 'HIGH';

  Map<String, dynamic> toMap() {
    return {
      'latitude': latitude,
      'longitude': longitude,
      'location_name': locationName,
      'temperature': temperature,
      'temperature_unit': temperatureUnit,
      'wind_speed': windSpeed,
      'wind_speed_unit': windSpeedUnit,
      'precipitation': precipitation,
      'precipitation_unit': precipitationUnit,
      'weather_code': weatherCode,
      'weather_condition': weatherCondition,
      'humidity': humidity,
      'risk_level': riskLevel,
      'risk_advisory': riskAdvisory,
      'source': source,
      'timestamp': timestamp.toIso8601String(),
    };
  }

  factory WeatherModel.fromMap(Map<String, dynamic> map) {
    return WeatherModel(
      latitude: (map['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (map['longitude'] as num?)?.toDouble() ?? 0.0,
      locationName: map['location_name'] ?? 'Local Coordinates',
      temperature: (map['temperature'] as num?)?.toDouble() ?? 25.0,
      temperatureUnit: map['temperature_unit'] ?? '°C',
      windSpeed: (map['wind_speed'] as num?)?.toDouble() ?? 0.0,
      windSpeedUnit: map['wind_speed_unit'] ?? 'km/h',
      precipitation: (map['precipitation'] as num?)?.toDouble() ?? 0.0,
      precipitationUnit: map['precipitation_unit'] ?? 'mm/h',
      weatherCode: (map['weather_code'] as num?)?.toInt() ?? 0,
      weatherCondition: map['weather_condition'] ?? 'Clear',
      humidity: (map['humidity'] as num?)?.toInt() ?? 70,
      riskLevel: map['risk_level'] ?? 'LOW',
      riskAdvisory: map['risk_advisory'] ?? 'Normal meteorological conditions.',
      source: map['source'] ?? 'Open-Meteo Weather Intelligence',
      timestamp: map['timestamp'] != null
          ? DateTime.tryParse(map['timestamp'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}
