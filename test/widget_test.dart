import 'package:flutter_test/flutter_test.dart';

import 'package:gesture_label/models/models.dart';

void main() {
  group('GyroData', () {
    test('should create from JSON', () {
      final json = {'x': 1.0, 'y': 2.0, 'z': 3.0};
      final gyro = GyroData.fromJson(json);

      expect(gyro.x, 1.0);
      expect(gyro.y, 2.0);
      expect(gyro.z, 3.0);
    });

    test('should convert to JSON', () {
      const gyro = GyroData(x: 1.0, y: 2.0, z: 3.0);
      final json = gyro.toJson();

      expect(json['x'], 1.0);
      expect(json['y'], 2.0);
      expect(json['z'], 3.0);
    });

    test('should handle missing values with defaults', () {
      final json = <String, dynamic>{};
      final gyro = GyroData.fromJson(json);

      expect(gyro.x, 0.0);
      expect(gyro.y, 0.0);
      expect(gyro.z, 0.0);
    });
  });

  group('HandData', () {
    test('should create from JSON', () {
      final json = {
        'gyro': {'x': 1.0, 'y': 2.0, 'z': 3.0},
        'flex_sensors': [100, 200, 300, 400, 500],
      };
      final hand = HandData.fromJson(json);

      expect(hand.gyro.x, 1.0);
      expect(hand.flexSensors.length, 5);
      expect(hand.flexSensors[0], 100);
    });

    test('should create empty HandData', () {
      final hand = HandData.empty();

      expect(hand.gyro.x, 0.0);
      expect(hand.flexSensors.length, 5);
      expect(hand.flexSensors.every((s) => s == 0), true);
    });
  });

  group('DataPoint', () {
    test('should create from JSON', () {
      final json = {
        'timestamp_ms': 1000,
        'left_hand': {
          'gyro': {'x': 1.0, 'y': 2.0, 'z': 3.0},
          'flex_sensors': [100, 200, 300, 400, 500],
        },
        'right_hand': {
          'gyro': {'x': -1.0, 'y': -2.0, 'z': -3.0},
          'flex_sensors': [150, 250, 350, 450, 550],
        },
      };
      final point = DataPoint.fromJson(json);

      expect(point.timestampMs, 1000);
      expect(point.leftHand.gyro.x, 1.0);
      expect(point.rightHand.gyro.x, -1.0);
    });
  });

  group('GestureSample', () {
    test('should calculate average sample rate', () {
      final sample = GestureSample(
        sampleId: 1,
        durationMs: 1000,
        dataPoints: List.generate(
          50,
              (i) => DataPoint(
            timestampMs: i * 20,
            leftHand: HandData.empty(),
            rightHand: HandData.empty(),
          ),
        ),
      );

      expect(sample.pointCount, 50);
      expect(sample.averageSampleRate, 50.0);
    });
  });

  group('GestureLabel', () {
    test('should calculate average duration', () {
      final label = GestureLabel(
        label: 'A',
        timestamp: DateTime.now(),
        sampleCount: 2,
        samples: [
          const GestureSample(sampleId: 1, durationMs: 1000, dataPoints: []),
          const GestureSample(sampleId: 2, durationMs: 2000, dataPoints: []),
        ],
      );

      expect(label.averageDurationMs, 1500.0);
    });

    test('should serialize to and from DB map', () {
      final original = GestureLabel(
        id: 1,
        label: 'Test',
        timestamp: DateTime(2025, 1, 1, 12, 0, 0),
        sampleCount: 1,
        samples: [
          GestureSample(
            sampleId: 1,
            durationMs: 1000,
            dataPoints: [
              DataPoint(
                timestampMs: 0,
                leftHand: HandData.empty(),
                rightHand: HandData.empty(),
              ),
            ],
          ),
        ],
        metadata: {'key': 'value'},
      );

      final dbMap = original.toDbMap();
      final restored = GestureLabel.fromDbMap(dbMap);

      expect(restored.id, original.id);
      expect(restored.label, original.label);
      expect(restored.sampleCount, original.sampleCount);
      expect(restored.samples.length, original.samples.length);
    });
  });
}
