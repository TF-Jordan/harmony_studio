/// Provider pour la gestion de la connexion WebSocket
library;

import 'dart:async';
import 'package:flutter/foundation.dart';
import '../services/websocket_service.dart';

/// Provider gérant la connexion WebSocket avec l'ESP32
class ConnectionProvider extends ChangeNotifier {
  final WebSocketService _wsService = WebSocketService();


  // Configuration
  String _ipAddress = '192.168.4.1';
  String _port = '81';

  // État
  ConnectionStatus _status = ConnectionStatus.disconnected;
  String? _lastError;
  DateTime? _lastMessageTime;
  int _messageCount = 0;
  Duration? _latency;

  // Buffer circulaire pour données temps réel (dernières 100 valeurs)
  final List<WebSocketEvent> _recentEvents = [];
  static const int _maxBufferSize = 100;

  // Dernières données reçues
  Map<String, dynamic>? _lastData;

  // Subscriptions
  StreamSubscription<ConnectionStatus>? _statusSubscription;
  StreamSubscription<WebSocketEvent>? _dataSubscription;
  StreamSubscription<String>? _errorSubscription;

  // Getters
  String get ipAddress => _ipAddress;
  String get port => _port;
  ConnectionStatus get status => _status;
  String? get lastError => _lastError;
  DateTime? get lastMessageTime => _lastMessageTime;
  int get messageCount => _messageCount;
  Duration? get latency => _latency;
  Map<String, dynamic>? get lastData => _lastData;
  List<WebSocketEvent> get recentEvents => List.unmodifiable(_recentEvents);
  WebSocketService get wsService => _wsService;

  bool get isConnected => _status == ConnectionStatus.connected;
  bool get isConnecting => _status == ConnectionStatus.connecting;
  bool get hasError => _status == ConnectionStatus.error;

  /// Crée la configuration WebSocket actuelle
  WebSocketConfig get currentConfig => WebSocketConfig(
        ipAddress: _ipAddress,
        port: int.tryParse(_port) ?? 80,
      );

  /// Initialise les listeners
  void initialize() {
    _statusSubscription = _wsService.statusStream.listen(_onStatusChanged);
    _dataSubscription = _wsService.dataStream.listen(_onDataReceived);
    _errorSubscription = _wsService.errorStream.listen(_onError);
  }

  /// Met à jour l'adresse IP
  void setIpAddress(String ip) {
    _ipAddress = ip;
    notifyListeners();
  }

  /// Met à jour le port
  void setPort(String port) {
    _port = port;
    notifyListeners();
  }

  /// Tente une connexion au serveur
  Future<bool> connect() async {
    _lastError = null;
    _messageCount = 0;
    notifyListeners();

    return await _wsService.connect(currentConfig);
  }

  /// Déconnecte du serveur
  Future<void> disconnect() async {
    await _wsService.disconnect();
  }

  /// Gestion du changement de statut
  void _onStatusChanged(ConnectionStatus status) {
    _status = status;
    if (status == ConnectionStatus.connected) {
      _lastError = null;
    }
    notifyListeners();
  }

  /// Gestion des données reçues
  void _onDataReceived(WebSocketEvent event) {
    _lastMessageTime = event.timestamp;
    _lastData = event.data;
    _latency = event.latency;
    _messageCount++;

    // Ajouter au buffer circulaire
    _recentEvents.add(event);
    if (_recentEvents.length > _maxBufferSize) {
      _recentEvents.removeAt(0);
    }

    notifyListeners();
  }

  /// Gestion des erreurs
  void _onError(String error) {
    _lastError = error;
    notifyListeners();
  }

  /// Nettoie le buffer des événements
  void clearBuffer() {
    _recentEvents.clear();
    notifyListeners();
  }

  /// Envoie un message au serveur
  void send(String message) {
    _wsService.send(message);
  }

  /// Envoie un JSON au serveur
  void sendJson(Map<String, dynamic> data) {
    _wsService.sendJson(data);
  }

  @override
  void dispose() {
    _statusSubscription?.cancel();
    _dataSubscription?.cancel();
    _errorSubscription?.cancel();
    _wsService.dispose();
    super.dispose();
  }
}
