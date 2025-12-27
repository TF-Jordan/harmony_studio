/// Modèles de données pour les échantillons de gestes
library;

import 'dart:convert';
import 'sensor_data.dart';

/// Un échantillon unique (une occurrence d'un geste)
/// Contient la série temporelle complète entre Play et Pause
class GestureSample {
  final int sampleId;
  final int durationMs;
  final List<DataPoint> dataPoints;

  const GestureSample({
    required this.sampleId,
    required this.durationMs,
    required this.dataPoints,
  });

  factory GestureSample.fromJson(Map<String, dynamic> json) {
    return GestureSample(
      sampleId: json['sample_id'] as int? ?? 0,
      durationMs: json['duration_ms'] as int? ?? 0,
      dataPoints: (json['data_points'] as List<dynamic>?)
              ?.map((e) => DataPoint.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }

  Map<String, dynamic> toJson() => {
        'sample_id': sampleId,
        'duration_ms': durationMs,
        'data_points': dataPoints.map((e) => e.toJson()).toList(),
      };

  /// Nombre de points de données capturés
  int get pointCount => dataPoints.length;

  /// Fréquence d'échantillonnage moyenne (Hz)
  double get averageSampleRate {
    if (durationMs <= 0 || dataPoints.length < 2) return 0;
    return (dataPoints.length * 1000) / durationMs;
  }

  @override
  String toString() =>
      'GestureSample(id: $sampleId, duration: ${durationMs}ms, points: $pointCount)';
}

/// Un label avec tous ses échantillons
/// Représente un geste spécifique (ex: "A", "Bonjour") avec N occurrences
class GestureLabel {
  final int? id;
  final String label;
  final DateTime timestamp;
  final int sampleCount;
  final List<GestureSample> samples;
  final Map<String, dynamic>? metadata;

  const GestureLabel({
    this.id,
    required this.label,
    required this.timestamp,
    required this.sampleCount,
    required this.samples,
    this.metadata,
  });

  factory GestureLabel.fromJson(Map<String, dynamic> json) {
    return GestureLabel(
      id: json['id'] as int?,
      label: json['label'] as String? ?? '',
      timestamp: json['timestamp'] != null
          ? DateTime.parse(json['timestamp'] as String)
          : DateTime.now(),
      sampleCount: json['sample_count'] as int? ?? 0,
      samples: (json['samples'] as List<dynamic>?)
              ?.map((e) => GestureSample.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      metadata: json['metadata'] as Map<String, dynamic>?,
    );
  }

  Map<String, dynamic> toJson() => {
        if (id != null) 'id': id,
        'label': label,
        'timestamp': timestamp.toIso8601String(),
        'sample_count': sampleCount,
        'samples': samples.map((e) => e.toJson()).toList(),
        if (metadata != null) 'metadata': metadata,
      };

  /// Convertit en format JSON pour stockage SQLite (samples sérialisés)
  Map<String, dynamic> toDbMap() => {
        if (id != null) 'id': id,
        'label': label,
        'timestamp': timestamp.toIso8601String(),
        'sample_count': sampleCount,
        'samples_json': jsonEncode(samples.map((e) => e.toJson()).toList()),
        'metadata_json': metadata != null ? jsonEncode(metadata) : null,
      };

  /// Crée depuis une map SQLite
  factory GestureLabel.fromDbMap(Map<String, dynamic> map) {
    final samplesJson = map['samples_json'] as String?;
    final metadataJson = map['metadata_json'] as String?;

    return GestureLabel(
      id: map['id'] as int?,
      label: map['label'] as String? ?? '',
      timestamp: map['timestamp'] != null
          ? DateTime.parse(map['timestamp'] as String)
          : DateTime.now(),
      sampleCount: map['sample_count'] as int? ?? 0,
      samples: samplesJson != null
          ? (jsonDecode(samplesJson) as List<dynamic>)
              .map((e) => GestureSample.fromJson(e as Map<String, dynamic>))
              .toList()
          : [],
      metadata: metadataJson != null
          ? jsonDecode(metadataJson) as Map<String, dynamic>
          : null,
    );
  }

  /// Durée moyenne des échantillons
  double get averageDurationMs {
    if (samples.isEmpty) return 0;
    return samples.map((s) => s.durationMs).reduce((a, b) => a + b) /
        samples.length;
  }

  /// Nombre total de points de données
  int get totalDataPoints {
    return samples.fold(0, (sum, s) => sum + s.pointCount);
  }

  GestureLabel copyWith({
    int? id,
    String? label,
    DateTime? timestamp,
    int? sampleCount,
    List<GestureSample>? samples,
    Map<String, dynamic>? metadata,
  }) {
    return GestureLabel(
      id: id ?? this.id,
      label: label ?? this.label,
      timestamp: timestamp ?? this.timestamp,
      sampleCount: sampleCount ?? this.sampleCount,
      samples: samples ?? this.samples,
      metadata: metadata ?? this.metadata,
    );
  }

  @override
  String toString() =>
      'GestureLabel(id: $id, label: "$label", samples: $sampleCount)';
}

/// Statistiques agrégées pour le dashboard
class LabelStatistics {
  final String label;
  final int recordCount;
  final int totalSamples;
  final double avgDurationMs;
  final DateTime? lastRecordedAt;

  const LabelStatistics({
    required this.label,
    required this.recordCount,
    required this.totalSamples,
    required this.avgDurationMs,
    this.lastRecordedAt,
  });

  factory LabelStatistics.fromDbMap(Map<String, dynamic> map) {
    return LabelStatistics(
      label: map['label'] as String? ?? '',
      recordCount: map['record_count'] as int? ?? 0,
      totalSamples: map['total_samples'] as int? ?? 0,
      avgDurationMs: (map['avg_duration'] as num?)?.toDouble() ?? 0,
      lastRecordedAt: map['last_recorded'] != null
          ? DateTime.parse(map['last_recorded'] as String)
          : null,
    );
  }

  @override
  String toString() =>
      'LabelStatistics(label: "$label", records: $recordCount, samples: $totalSamples)';
}
