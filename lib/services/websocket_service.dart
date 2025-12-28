/// Service WebSocket pour la connexion avec l'ESP32
/// Supporte les données binaires (protocole différentiel) et JSON
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../models/differential_decoder.dart';

/// États de connexion WebSocket
enum ConnectionStatus {
  disconnected,
  connecting,
  connected,
  error,
}

/// Configuration de connexleft_handion WebSocket
class WebSocketConfig {
  final String ipAddress;
  final int port;

  const WebSocketConfig({
    required this.ipAddress,
    required this.port,
  });

  String get wsUrl => 'ws://$ipAddress:$port';

  bool get isValid =>
      ipAddress.isNotEmpty && port > 0 && port < 65536 && _isValidIp();

  bool _isValidIp() {
    final parts = ipAddress.split('.');
    if (parts.length != 4) return false;
    return parts.every((part) {
      final num = int.tryParse(part);
      return num != null && num >= 0 && num <= 255;
    });
  }

  @override
  String toString() => 'WebSocketConfig($wsUrl)';
}

/// Événement WebSocket avec données décodées (pour compatibilité)
class WebSocketEvent {
  final DateTime timestamp;
  final Map<String, dynamic> data;
  final Duration? latency;

  WebSocketEvent({
    required this.timestamp,
    required this.data,
    this.latency,
  });
}

/// Service de connexion WebSocket avec l'ESP32
/// Supporte le protocole binaire différentiel des gants
class WebSocketService {
  final bool emitLegacyBinaryData;
  bool _rawDebugEnabled;

  WebSocketChannel? _channel;
  ConnectionStatus _status = ConnectionStatus.disconnected;
  WebSocketConfig? _config;
  DateTime? _lastMessageTime;
  String? _lastError;

  // Décodeur différentiel pour les données binaires
  final DifferentialDecoder _decoder = DifferentialDecoder();

  // Stream controllers pour émettre les événements
  final _statusController = StreamController<ConnectionStatus>.broadcast();
  final _dataController = StreamController<WebSocketEvent>.broadcast();
  final _binaryDataController = StreamController<DecodedPacket>.broadcast();
  final _errorController = StreamController<String>.broadcast();
  final _rawMessageController = StreamController<String>.broadcast();
  final _rawBinaryController = StreamController<Uint8List>.broadcast();

  // Reconnexion automatique
  Timer? _reconnectTimer;
  int _reconnectAttempts = 0;
  static const int maxReconnectAttempts = 5;
  static const Duration reconnectDelay = Duration(seconds: 3);

  // Statistiques
  int _binaryMessageCount = 0;
  int _textMessageCount = 0;
  int _decodeErrorCount = 0;

  WebSocketService({
    this.emitLegacyBinaryData = false,
    bool rawDebugEnabled = false,
  }) : _rawDebugEnabled = rawDebugEnabled;

  // Getters
  ConnectionStatus get status => _status;
  WebSocketConfig? get config => _config;
  String? get lastError => _lastError;
  DateTime? get lastMessageTime => _lastMessageTime;
  bool get isConnected => _status == ConnectionStatus.connected;
  bool get rawDebugEnabled => _rawDebugEnabled;

  // Statistiques
  int get binaryMessageCount => _binaryMessageCount;
  int get textMessageCount => _textMessageCount;
  int get decodeErrorCount => _decodeErrorCount;
  int get totalMessageCount => _binaryMessageCount + _textMessageCount;

  // Accès au décodeur
  DifferentialDecoder get decoder => _decoder;
  ESPState get esp1State => _decoder.esp1State;
  ESPState get esp2State => _decoder.esp2State;

  // Streams publics
  Stream<ConnectionStatus> get statusStream => _statusController.stream;
  Stream<WebSocketEvent> get dataStream => _dataController.stream;
  Stream<DecodedPacket> get binaryDataStream => _binaryDataController.stream;
  Stream<String> get errorStream => _errorController.stream;
  Stream<String> get rawMessageStream => _rawMessageController.stream;
  Stream<Uint8List> get rawBinaryStream => _rawBinaryController.stream;

  void setRawDebugEnabled(bool enabled) {
    _rawDebugEnabled = enabled;
  }

  /// Latence estimée basée sur le dernier message
  Duration? get estimatedLatency {
    if (_lastMessageTime == null) return null;
    return DateTime.now().difference(_lastMessageTime!);
  }

  /// Connecte au serveur WebSocket ESP32
  Future<bool> connect(WebSocketConfig config) async {
    if (_status == ConnectionStatus.connecting) {
      return false;
    }

    if (!config.isValid) {
      _setError('Configuration invalide: ${config.ipAddress}:${config.port}');
      return false;
    }

    _config = config;
    _setStatus(ConnectionStatus.connecting);
    _cancelReconnect();

    // Reset des compteurs et du décodeur
    _binaryMessageCount = 0;
    _textMessageCount = 0;
    _decodeErrorCount = 0;
    _decoder.reset();

    try {
      _channel = WebSocketChannel.connect(Uri.parse(config.wsUrl));

      // Attendre la connexion
      await _channel!.ready.timeout(
        const Duration(seconds: 10),
        onTimeout: () => throw TimeoutException('Timeout de connexion'),
      );

      _setStatus(ConnectionStatus.connected);
      _reconnectAttempts = 0;
      _lastError = null;

      // Écouter les messages
      _channel!.stream.listen(
        _handleMessage,
        onError: _handleError,
        onDone: _handleDisconnection,
        cancelOnError: false,
      );

      debugPrint('[WebSocketService] Connecté à ${config.wsUrl}');
      return true;
    } catch (e) {
      _setError('Échec de connexion: $e');
      _scheduleReconnect();
      return false;
    }
  }

  /// Déconnecte du serveur
  Future<void> disconnect() async {
    _cancelReconnect();
    _reconnectAttempts = 0;

    if (_channel != null) {
      try {
        await _channel!.sink.close();
      } catch (_) {}
      _channel = null;
    }

    _setStatus(ConnectionStatus.disconnected);
    debugPrint('[WebSocketService] Déconnecté');
  }

  /// Envoie un message texte au serveur
  void send(String message) {
    if (_status != ConnectionStatus.connected || _channel == null) {
      _setError('Non connecté');
      return;
    }

    try {
      _channel!.sink.add(message);
    } catch (e) {
      _setError('Erreur d\'envoi: $e');
    }
  }

  /// Envoie un objet JSON
  void sendJson(Map<String, dynamic> data) {
    send(jsonEncode(data));
  }

  /// Gestion des messages entrants (binaire ou texte)
  void _handleMessage(dynamic message) {
    final now = DateTime.now();
    final latency =
        _lastMessageTime != null ? now.difference(_lastMessageTime!) : null;
    _lastMessageTime = now;

    if (message is ByteBuffer) {
      // Message binaire (web)
      _handleBinaryMessage(message.asUint8List(), now, latency);
    } else if (message is Uint8List) {
      // Message binaire (mobile/desktop)
      _handleBinaryMessage(message, now, latency);
    } else if (message is List<int>) {
      // Message binaire (fallback)
      _handleBinaryMessage(Uint8List.fromList(message), now, latency);
    } else if (message is String) {
      // Message texte - JSON (compatibilité)
      _handleTextMessage(message, now, latency);
    }
  }

  /// Gestion des messages binaires (protocole différentiel)
  void _handleBinaryMessage(Uint8List data, DateTime now, Duration? latency) {
    _binaryMessageCount++;

    // Émettre les données brutes pour debug si demandé
    if (_rawDebugEnabled &&
        (_rawBinaryController.hasListener || _rawMessageController.hasListener)) {
      if (_rawBinaryController.hasListener) {
        _rawBinaryController.add(data);
      }
      if (_rawMessageController.hasListener) {
        _rawMessageController.add(
          '[BIN ${data.length}B] ${DifferentialDecoder.bytesToHex(data)}',
        );
      }
    }

    try {
      // Décoder le paquet différentiel
      final packet = _decoder.decode(data);

      // Émettre le paquet décodé
      _binaryDataController.add(packet);

      if (emitLegacyBinaryData && _dataController.hasListener) {
        // Convertir en format compatible avec l'ancien système
        final esp1 = packet.esp1;
        final esp2 = packet.esp2;

        _dataController.add(WebSocketEvent(
          timestamp: now,
          data: {
            'left_hand': {
              'gyro': {
                'x': esp1.gyro.x.toDouble(),
                'y': esp1.gyro.y.toDouble(),
                'z': esp1.gyro.z.toDouble(),
              },
              'accel': {
                'x': esp1.accel.x.toDouble(),
                'y': esp1.accel.y.toDouble(),
                'z': esp1.accel.z.toDouble(),
              },
              'flex_sensors': esp1.flex,
            },
            'right_hand': {
              'gyro': {
                'x': esp2.gyro.x.toDouble(),
                'y': esp2.gyro.y.toDouble(),
                'z': esp2.gyro.z.toDouble(),
              },
              'accel': {
                'x': esp2.accel.x.toDouble(),
                'y': esp2.accel.y.toDouble(),
                'z': esp2.accel.z.toDouble(),
              },
              'flex_sensors': esp2.flex,
            },
            '_binary': true,
            '_timestamp': packet.timestamp,
            '_bitmask': packet.bitmask.toMap(),
            '_packetNumber': packet.packetNumber,
          },
          latency: latency,
        ));
      }
    } catch (e) {
      _decodeErrorCount++;
      debugPrint('[WebSocketService] Erreur décodage binaire: $e');
      _errorController.add('Erreur décodage: $e');
    }
  }

  /// Gestion des messages texte (JSON)
  void _handleTextMessage(String message, DateTime now, Duration? latency) {
    _textMessageCount++;
    if (_rawDebugEnabled && _rawMessageController.hasListener) {
      _rawMessageController.add(message);
    }

    try {
      final data = jsonDecode(message) as Map<String, dynamic>;
      _dataController.add(WebSocketEvent(
        timestamp: now,
        data: data,
        latency: latency,
      ));
    } catch (e) {
      // Message non-JSON, on l'émet quand même en raw
      _dataController.add(WebSocketEvent(
        timestamp: now,
        data: {'raw': message},
        latency: latency,
      ));
    }
  }

  /// Gestion des erreurs
  void _handleError(dynamic error) {
    _setError('Erreur WebSocket: $error');
    _scheduleReconnect();
  }

  /// Gestion de la déconnexion
  void _handleDisconnection() {
    if (_status == ConnectionStatus.connected) {
      _setStatus(ConnectionStatus.disconnected);
      _scheduleReconnect();
    }
  }

  /// Met à jour le statut et notifie les listeners
  void _setStatus(ConnectionStatus newStatus) {
    if (_status != newStatus) {
      _status = newStatus;
      _statusController.add(newStatus);
    }
  }

  /// Enregistre une erreur et notifie les listeners
  void _setError(String error) {
    _lastError = error;
    _setStatus(ConnectionStatus.error);
    _errorController.add(error);
  }

  /// Planifie une reconnexion automatique
  void _scheduleReconnect() {
    if (_reconnectAttempts >= maxReconnectAttempts) {
      _setError('Nombre maximum de tentatives de reconnexion atteint');
      return;
    }

    if (_config == null) return;

    _cancelReconnect();
    _reconnectAttempts++;

    final delay = reconnectDelay * _reconnectAttempts;
    _reconnectTimer = Timer(delay, () {
      if (_config != null && _status != ConnectionStatus.connected) {
        connect(_config!);
      }
    });
  }

  /// Annule la reconnexion planifiée
  void _cancelReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
  }

  /// Réinitialise le décodeur (force un nouveau premier paquet)
  void resetDecoder() {
    _decoder.reset();
    debugPrint('[WebSocketService] Décodeur réinitialisé');
  }

  /// Libère les ressources
  void dispose() {
    disconnect();
    _statusController.close();
    _dataController.close();
    _binaryDataController.close();
    _errorController.close();
    _rawMessageController.close();
    _rawBinaryController.close();
  }
}
