/// ============================================================================
/// DÉCODEUR DIFFÉRENTIEL - PROTOCOLE ESP32
/// ============================================================================
///
/// Format du paquet binaire (WebSocket):
/// ┌─────────────┬───────────────┬─────────────────┬─────────────────┐
/// │ timestamp   │ bitmask       │ deltas ESP1     │ deltas ESP2     │
/// │ (4 bytes)   │ (4 bytes)     │ (variable)      │ (variable)      │
/// └─────────────┴───────────────┴─────────────────┴─────────────────┘
///
/// Bitmask (32 bits):
/// - Bits 0-10  : ESP1 (esclave) - main gauche
/// - Bits 11-21 : ESP2 (maître) - main droite
///
/// Mapping par ESP (11 bits):
/// - Bits 0-4  : flex[0] à flex[4]
/// - Bit 5     : accelX
/// - Bit 6     : accelY
/// - Bit 7     : accelZ
/// - Bit 8     : gyroX
/// - Bit 9     : gyroY
/// - Bit 10    : gyroZ
library;

import 'dart:typed_data';

/// Représente les données d'un accéléromètre ou gyroscope (3 axes)
class Vector3Int {
  int x;
  int y;
  int z;

  Vector3Int({this.x = 0, this.y = 0, this.z = 0});

  Vector3Int copyWith({int? x, int? y, int? z}) {
    return Vector3Int(
      x: x ?? this.x,
      y: y ?? this.y,
      z: z ?? this.z,
    );
  }

  Map<String, int> toMap() => {'x': x, 'y': y, 'z': z};

  @override
  String toString() => 'Vector3Int(x: $x, y: $y, z: $z)';
}

/// État d'un ESP32 (5 capteurs flex + 1 IMU)
class ESPState {
  List<int> flex;
  Vector3Int accel;
  Vector3Int gyro;
  int timestamp;
  bool initialized;

  ESPState({
    List<int>? flex,
    Vector3Int? accel,
    Vector3Int? gyro,
    this.timestamp = 0,
    this.initialized = false,
  })  : flex = flex ?? List.filled(5, 0),
        accel = accel ?? Vector3Int(),
        gyro = gyro ?? Vector3Int();

  /// Crée une copie profonde de l'état
  ESPState copy() {
    return ESPState(
      flex: List<int>.from(flex),
      accel: accel.copyWith(),
      gyro: gyro.copyWith(),
      timestamp: timestamp,
      initialized: initialized,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'flex': List<int>.from(flex),
      'accel': accel.toMap(),
      'gyro': gyro.toMap(),
      'timestamp': timestamp,
      'initialized': initialized,
    };
  }

  @override
  String toString() {
    return 'ESPState(flex: $flex, accel: $accel, gyro: $gyro, '
        'timestamp: $timestamp, initialized: $initialized)';
  }
}

/// Informations sur le bitmask décodé
class BitmaskInfo {
  final int combined;
  final int esp1;
  final int esp2;

  const BitmaskInfo({
    required this.combined,
    required this.esp1,
    required this.esp2,
  });

  int get deltaCount => _countBits(combined);
  int get esp1DeltaCount => _countBits(esp1);
  int get esp2DeltaCount => _countBits(esp2);

  static int _countBits(int n) {
    int count = 0;
    while (n != 0) {
      count += n & 1;
      n >>= 1;
    }
    return count;
  }

  Map<String, dynamic> toMap() => {
        'combined': combined,
        'combinedHex': '0x${combined.toRadixString(16).padLeft(8, '0')}',
        'esp1': esp1,
        'esp1Hex': '0x${esp1.toRadixString(16).padLeft(4, '0')}',
        'esp2': esp2,
        'esp2Hex': '0x${esp2.toRadixString(16).padLeft(4, '0')}',
        'deltaCount': deltaCount,
      };

  @override
  String toString() =>
      'BitmaskInfo(combined: 0x${combined.toRadixString(16)}, '
      'esp1: 0x${esp1.toRadixString(16)}, esp2: 0x${esp2.toRadixString(16)})';
}

/// Résultat du décodage d'un paquet
class DecodedPacket {
  final int timestamp;
  final BitmaskInfo bitmask;
  final ESPState esp1;
  final ESPState esp2;
  final int packetNumber;
  final int bytesReceived;

  const DecodedPacket({
    required this.timestamp,
    required this.bitmask,
    required this.esp1,
    required this.esp2,
    required this.packetNumber,
    required this.bytesReceived,
  });

  Map<String, dynamic> toMap() {
    return {
      'timestamp': timestamp,
      'bitmask': bitmask.toMap(),
      'esp1': esp1.toMap(),
      'esp2': esp2.toMap(),
      'packetNumber': packetNumber,
      'bytesReceived': bytesReceived,
    };
  }

  @override
  String toString() {
    return 'DecodedPacket(timestamp: $timestamp, bitmask: $bitmask, '
        'packetNumber: $packetNumber, bytesReceived: $bytesReceived)';
  }
}

/// Exception levée lors d'erreurs de décodage
class DecodeException implements Exception {
  final String message;
  const DecodeException(this.message);

  @override
  String toString() => 'DecodeException: $message';
}

/// Décodeur de paquets différentiels pour les capteurs ESP32.
///
/// Maintient un état interne et applique les deltas reçus
/// pour reconstruire les valeurs complètes des capteurs.
///
/// ESP1 = Main Gauche (esclave)
/// ESP2 = Main Droite (maître)
class DifferentialDecoder {
  static const int _esp2BitOffset = 11;

  ESPState _esp1 = ESPState();
  ESPState _esp2 = ESPState();
  int _packetCount = 0;
  String? _lastError;

  /// État actuel de l'ESP1 (Main Gauche)
  ESPState get esp1State => _esp1.copy();

  /// État actuel de l'ESP2 (Main Droite)
  ESPState get esp2State => _esp2.copy();

  /// Nombre de paquets décodés depuis le dernier reset
  int get packetCount => _packetCount;

  /// Dernière erreur de décodage
  String? get lastError => _lastError;

  /// L'ESP1 est-il initialisé (a reçu au moins un paquet) ?
  bool get esp1Initialized => _esp1.initialized;

  /// L'ESP2 est-il initialisé (a reçu au moins un paquet) ?
  bool get esp2Initialized => _esp2.initialized;

  /// Décode un paquet binaire et met à jour l'état interne.
  ///
  /// [data] : Paquet binaire reçu via WebSocket (Uint8List)
  ///
  /// Retourne un [DecodedPacket] contenant l'état complet reconstruit.
  ///
  /// Lève une [DecodeException] si le paquet est invalide.
  DecodedPacket decode(Uint8List data) {
    _lastError = null;

    if (data.length < 8) {
      _lastError = 'Paquet trop court: ${data.length} bytes (minimum 8)';
      throw DecodeException(_lastError!);
    }

    final byteData = ByteData.sublistView(data);
    int offset = 0;

    // Timestamp (4 bytes, little-endian unsigned)
    final timestamp = byteData.getUint32(offset, Endian.little);
    offset += 4;

    // Bitmask combiné (4 bytes, little-endian unsigned)
    final bitmask = byteData.getUint32(offset, Endian.little);
    offset += 4;

    // Extraire les bitmasks individuels
    final bitmaskEsp1 = bitmask & 0x7FF; // Bits 0-10
    final bitmaskEsp2 = (bitmask >> _esp2BitOffset) & 0x7FF; // Bits 11-21

    // Compter les deltas attendus
    final expectedDeltas = _countBits(bitmask);
    final expectedBytes = 8 + (expectedDeltas * 2);

    if (data.length < expectedBytes) {
      _lastError = 'Paquet incomplet: ${data.length} bytes reçus, '
          '$expectedBytes attendus ($expectedDeltas deltas)';
      throw DecodeException(_lastError!);
    }

    // Appliquer les deltas ESP1 puis ESP2 (ordre important!)
    offset = _applyDeltas(byteData, offset, bitmaskEsp1, _esp1, timestamp);
    offset = _applyDeltas(byteData, offset, bitmaskEsp2, _esp2, timestamp);

    _packetCount++;

    return DecodedPacket(
      timestamp: timestamp,
      bitmask: BitmaskInfo(
        combined: bitmask,
        esp1: bitmaskEsp1,
        esp2: bitmaskEsp2,
      ),
      esp1: _esp1.copy(),
      esp2: _esp2.copy(),
      packetNumber: _packetCount,
      bytesReceived: data.length,
    );
  }

  /// Applique les deltas à un état ESP
  int _applyDeltas(
    ByteData byteData,
    int offset,
    int bitmask,
    ESPState esp,
    int timestamp,
  ) {
    esp.timestamp = timestamp;
    final isFirst = !esp.initialized;

    if (bitmask != 0) {
      esp.initialized = true;
    }

    // Flex sensors (bits 0-4)
    for (int i = 0; i < 5; i++) {
      if ((bitmask & (1 << i)) != 0) {
        final delta = byteData.getInt16(offset, Endian.little);
        offset += 2;
        if (isFirst) {
          esp.flex[i] = delta; // Valeur absolue
        } else {
          esp.flex[i] += delta; // Delta
        }
      }
    }

    // Accéléromètre (bits 5-7)
    if ((bitmask & (1 << 5)) != 0) {
      final delta = byteData.getInt16(offset, Endian.little);
      offset += 2;
      esp.accel.x = isFirst ? delta : esp.accel.x + delta;
    }
    if ((bitmask & (1 << 6)) != 0) {
      final delta = byteData.getInt16(offset, Endian.little);
      offset += 2;
      esp.accel.y = isFirst ? delta : esp.accel.y + delta;
    }
    if ((bitmask & (1 << 7)) != 0) {
      final delta = byteData.getInt16(offset, Endian.little);
      offset += 2;
      esp.accel.z = isFirst ? delta : esp.accel.z + delta;
    }

    // Gyroscope (bits 8-10)
    if ((bitmask & (1 << 8)) != 0) {
      final delta = byteData.getInt16(offset, Endian.little);
      offset += 2;
      esp.gyro.x = isFirst ? delta : esp.gyro.x + delta;
    }
    if ((bitmask & (1 << 9)) != 0) {
      final delta = byteData.getInt16(offset, Endian.little);
      offset += 2;
      esp.gyro.y = isFirst ? delta : esp.gyro.y + delta;
    }
    if ((bitmask & (1 << 10)) != 0) {
      final delta = byteData.getInt16(offset, Endian.little);
      offset += 2;
      esp.gyro.z = isFirst ? delta : esp.gyro.z + delta;
    }

    return offset;
  }

  /// Compte le nombre de bits à 1 dans un entier
  int _countBits(int n) {
    int count = 0;
    while (n != 0) {
      count += n & 1;
      n >>= 1;
    }
    return count;
  }

  /// Réinitialise l'état du décodeur
  void reset() {
    _esp1 = ESPState();
    _esp2 = ESPState();
    _packetCount = 0;
    _lastError = null;
  }

  /// Retourne l'état actuel complet
  Map<String, dynamic> getState() {
    return {
      'esp1': _esp1.toMap(),
      'esp2': _esp2.toMap(),
      'packetCount': _packetCount,
      'lastError': _lastError,
    };
  }

  /// Convertit un bitmask en représentation lisible
  static String bitmaskToString(int bitmask) {
    const names = [
      'flex0',
      'flex1',
      'flex2',
      'flex3',
      'flex4',
      'accelX',
      'accelY',
      'accelZ',
      'gyroX',
      'gyroY',
      'gyroZ'
    ];

    final sensors = <String>[];
    for (int i = 0; i < names.length; i++) {
      if ((bitmask & (1 << i)) != 0) {
        sensors.add(names[i]);
      }
    }

    return sensors.isEmpty ? 'aucun' : sensors.join(', ');
  }

  /// Convertit les données brutes en chaîne hexadécimale pour debug
  static String bytesToHex(Uint8List bytes, {int maxBytes = 32}) {
    final limit = bytes.length > maxBytes ? maxBytes : bytes.length;
    final hex = bytes
        .sublist(0, limit)
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join(' ');
    return bytes.length > maxBytes ? '$hex...' : hex;
  }
}
