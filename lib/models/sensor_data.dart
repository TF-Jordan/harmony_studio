/// Modèles de données pour les capteurs des gants ESP32
/// Supporte à la fois le format JSON et le protocole binaire différentiel
library;

import 'dart:convert';
import 'differential_decoder.dart';

/// Données du gyroscope (axes X, Y, Z)
class GyroData {
  final double x;
  final double y;
  final double z;

  const GyroData({
    required this.x,
    required this.y,
    required this.z,
  });

  factory GyroData.fromJson(Map<String, dynamic> json) {
    return GyroData(
      x: (json['x'] as num?)?.toDouble() ?? 0.0,
      y: (json['y'] as num?)?.toDouble() ?? 0.0,
      z: (json['z'] as num?)?.toDouble() ?? 0.0,
    );
  }

  /// Crée depuis un Vector3Int (protocole binaire)
  factory GyroData.fromVector3Int(Vector3Int v) {
    return GyroData(
      x: v.x.toDouble(),
      y: v.y.toDouble(),
      z: v.z.toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {'x': x, 'y': y, 'z': z};

  GyroData copyWith({double? x, double? y, double? z}) {
    return GyroData(
      x: x ?? this.x,
      y: y ?? this.y,
      z: z ?? this.z,
    );
  }

  @override
  String toString() => 'GyroData(x: ${x.toStringAsFixed(1)}, y: ${y.toStringAsFixed(1)}, z: ${z.toStringAsFixed(1)})';
}

/// Données de l'accéléromètre (axes X, Y, Z)
class AccelData {
  final double x;
  final double y;
  final double z;

  const AccelData({
    required this.x,
    required this.y,
    required this.z,
  });

  factory AccelData.fromJson(Map<String, dynamic> json) {
    return AccelData(
      x: (json['x'] as num?)?.toDouble() ?? 0.0,
      y: (json['y'] as num?)?.toDouble() ?? 0.0,
      z: (json['z'] as num?)?.toDouble() ?? 0.0,
    );
  }

  /// Crée depuis un Vector3Int (protocole binaire)
  factory AccelData.fromVector3Int(Vector3Int v) {
    return AccelData(
      x: v.x.toDouble(),
      y: v.y.toDouble(),
      z: v.z.toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {'x': x, 'y': y, 'z': z};

  AccelData copyWith({double? x, double? y, double? z}) {
    return AccelData(
      x: x ?? this.x,
      y: y ?? this.y,
      z: z ?? this.z,
    );
  }

  @override
  String toString() => 'AccelData(x: ${x.toStringAsFixed(1)}, y: ${y.toStringAsFixed(1)}, z: ${z.toStringAsFixed(1)})';
}

/// Données d'une main (gyroscope + accéléromètre + capteurs flex)
class HandData {
  final GyroData gyro;
  final AccelData accel;
  final List<int> flexSensors;

  const HandData({
    required this.gyro,
    required this.flexSensors,
    this.accel = const AccelData(x: 0, y: 0, z: 0),
  });

  factory HandData.fromJson(Map<String, dynamic> json) {
    return HandData(
      gyro: GyroData.fromJson(json['gyro'] as Map<String, dynamic>? ?? {}),
      accel: json['accel'] != null
          ? AccelData.fromJson(json['accel'] as Map<String, dynamic>)
          : const AccelData(x: 0, y: 0, z: 0),
      flexSensors: (json['flex_sensors'] as List<dynamic>?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          [0, 0, 0, 0, 0],
    );
  }

  /// Crée depuis un ESPState (protocole binaire)
  factory HandData.fromESPState(ESPState state) {
    return HandData(
      gyro: GyroData.fromVector3Int(state.gyro),
      accel: AccelData.fromVector3Int(state.accel),
      flexSensors: List<int>.from(state.flex),
    );
  }

  Map<String, dynamic> toJson() => {
        'gyro': gyro.toJson(),
        'accel': accel.toJson(),
        'flex_sensors': flexSensors,
      };

  factory HandData.empty() => const HandData(
        gyro: GyroData(x: 0, y: 0, z: 0),
        accel: AccelData(x: 0, y: 0, z: 0),
        flexSensors: [0, 0, 0, 0, 0],
      );

  @override
  String toString() => 'HandData(gyro: $gyro, accel: $accel, flex: $flexSensors)';
}

/// Point de données à un instant T (les deux mains)
class DataPoint {
  final int timestampMs;
  final HandData leftHand;
  final HandData rightHand;

  const DataPoint({
    required this.timestampMs,
    required this.leftHand,
    required this.rightHand,
  });

  factory DataPoint.fromJson(Map<String, dynamic> json) {
    return DataPoint(
      timestampMs: (json['timestamp_ms'] as num?)?.toInt() ?? 0,
      leftHand:
          HandData.fromJson(json['left_hand'] as Map<String, dynamic>? ?? {}),
      rightHand:
          HandData.fromJson(json['right_hand'] as Map<String, dynamic>? ?? {}),
    );
  }

  /// Crée depuis un DecodedPacket (protocole binaire)
  factory DataPoint.fromDecodedPacket(DecodedPacket packet) {
    return DataPoint(
      timestampMs: packet.timestamp,
      leftHand: HandData.fromESPState(packet.esp1),
      rightHand: HandData.fromESPState(packet.esp2),
    );
  }

  Map<String, dynamic> toJson() => {
        'timestamp_ms': timestampMs,
        'left_hand': leftHand.toJson(),
        'right_hand': rightHand.toJson(),
      };

  factory DataPoint.empty() => DataPoint(
        timestampMs: 0,
        leftHand: HandData.empty(),
        rightHand: HandData.empty(),
      );

  @override
  String toString() =>
      'DataPoint(t: ${timestampMs}ms, L: $leftHand, R: $rightHand)';
}

/// Données brutes reçues du WebSocket ESP32
/// Le format exact dépend du serveur, on garde le JSON brut
class RawSensorMessage {
  final DateTime receivedAt;
  final Map<String, dynamic> rawData;

  RawSensorMessage({
    required this.receivedAt,
    required this.rawData,
  });

  factory RawSensorMessage.fromJsonString(String jsonString) {
    return RawSensorMessage(
      receivedAt: DateTime.now(),
      rawData: jsonDecode(jsonString) as Map<String, dynamic>,
    );
  }

  /// Tente de convertir en DataPoint si le format correspond
  DataPoint? toDataPoint(int timestampMs) {
    try {
      // On ajoute le timestamp manuellement car il est calculé côté app
      final data = Map<String, dynamic>.from(rawData);
      data['timestamp_ms'] = timestampMs;
      return DataPoint.fromJson(data);
    } catch (e) {
      return null;
    }
  }

  @override
  String toString() => 'RawSensorMessage(at: $receivedAt, data: $rawData)';
}
