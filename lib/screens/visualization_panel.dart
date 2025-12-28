/// Panel de visualisation temps réel des données de capteurs
library;

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/connection_provider.dart';
import '../services/websocket_service.dart';
import '../models/differential_decoder.dart';
import '../models/sensor_data.dart';
import '../widgets/sensor_chart.dart';
import '../theme/app_theme.dart';

/// Panel de visualisation des données en temps réel
class VisualizationPanel extends StatefulWidget {
  const VisualizationPanel({super.key});

  @override
  State<VisualizationPanel> createState() => _VisualizationPanelState();
}

class _VisualizationPanelState extends State<VisualizationPanel> {
  // Historique des données pour les graphiques
  final List<GyroData> _leftGyroHistory = [];
  final List<GyroData> _rightGyroHistory = [];

  final List<AccelData> _leftAccelHistory = [];
  final List<AccelData> _rightAccelHistory = [];

  static const int _maxHistorySize = 100;

  HandData _leftHand = HandData.empty();
  HandData _rightHand = HandData.empty();

  // Subscription au stream de données
  StreamSubscription<WebSocketEvent>? _dataSubscription;
  StreamSubscription<String>? _rawSubscription;
  StreamSubscription<DecodedPacket>? _binarySubscription;
  WebSocketService? _currentService;
  Timer? _uiUpdateTimer;
  DateTime _lastUiUpdate = DateTime.fromMillisecondsSinceEpoch(0);
  static const Duration _uiUpdateInterval = Duration(milliseconds: 33);

  // Debug
  String? _lastRawMessage;
  String? _lastParseError;
  int _parseSuccessCount = 0;
  int _parseFailCount = 0;
  int _rawMessageCount = 0;
  bool _showDebug = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _setupSubscriptions();
  }

  void _setupSubscriptions() {
    final provider = context.read<ConnectionProvider>();
    final wsService = provider.wsService;

    // Ne réinitialiser que si le service a changé
    if (_currentService != wsService) {
      _cancelSubscriptions();
      _currentService = wsService;
      _initializeDataListener(wsService);
    }
  }

  void _initializeDataListener(WebSocketService wsService) {
    // S'abonner au stream de données parsées
    _dataSubscription = wsService.dataStream.listen(
      (event) {
        if (event.data['_binary'] == true) {
          return;
        }
        _processData(event.data);
      },
      onError: (error) {
        debugPrint('[VisualizationPanel] Erreur dataStream: $error');
      },
    );

    _binarySubscription = wsService.binaryDataStream.listen(
      _processPacket,
      onError: (error) {
        debugPrint('[VisualizationPanel] Erreur binaryDataStream: $error');
      },
    );

    _updateRawSubscription(wsService);

    debugPrint('[VisualizationPanel] Subscriptions initialisées');
  }

  void _cancelSubscriptions() {
    _dataSubscription?.cancel();
    _dataSubscription = null;
    _binarySubscription?.cancel();
    _binarySubscription = null;
    _rawSubscription?.cancel();
    _rawSubscription = null;
    _currentService?.setRawDebugEnabled(false);
  }

  @override
  void dispose() {
    _cancelSubscriptions();
    _uiUpdateTimer?.cancel();
    _leftGyroHistory.clear();
    _rightGyroHistory.clear();
    _leftAccelHistory.clear();   // NOUVELLE LIGNE
    _rightAccelHistory.clear();  // NOUVELLE LIGNE
    super.dispose();
  }

  void _updateRawSubscription(WebSocketService wsService) {
    if (_showDebug) {
      if (_rawSubscription == null) {
        _rawSubscription = wsService.rawMessageStream.listen(
          (raw) {
            if (!mounted) return;
            _rawMessageCount++;
            _lastRawMessage = raw.length > 300 ? '${raw.substring(0, 300)}...' : raw;
            _scheduleUiUpdate();
          },
          onError: (error) {
            debugPrint('[VisualizationPanel] Erreur rawStream: $error');
          },
        );
      }
      wsService.setRawDebugEnabled(true);
    } else {
      wsService.setRawDebugEnabled(false);
      _rawSubscription?.cancel();
      _rawSubscription = null;
    }
  }

  void _toggleDebug() {
    setState(() => _showDebug = !_showDebug);
    final wsService = _currentService;
    if (wsService != null) {
      _updateRawSubscription(wsService);
    }
  }

  void _scheduleUiUpdate() {
    if (!mounted) return;
    final now = DateTime.now();
    final elapsed = now.difference(_lastUiUpdate);
    if (elapsed >= _uiUpdateInterval) {
      _lastUiUpdate = now;
      setState(() {});
      return;
    }
    if (_uiUpdateTimer != null) return;
    _uiUpdateTimer = Timer(_uiUpdateInterval - elapsed, () {
      _uiUpdateTimer = null;
      if (!mounted) return;
      _lastUiUpdate = DateTime.now();
      setState(() {});
    });
  }

  void _processPacket(DecodedPacket packet) {
    if (!mounted) return;

    _leftHand = HandData.fromESPState(packet.esp1);
    _rightHand = HandData.fromESPState(packet.esp2);

    _leftGyroHistory.add(_leftHand.gyro);
    _rightGyroHistory.add(_rightHand.gyro);
    _leftAccelHistory.add(_leftHand.accel);
    _rightAccelHistory.add(_rightHand.accel);

    _trimHistory(_leftGyroHistory);
    _trimHistory(_rightGyroHistory);
    _trimHistory(_leftAccelHistory);
    _trimHistory(_rightAccelHistory);

    _parseSuccessCount++;
    _lastParseError = null;
    _scheduleUiUpdate();
  }

  void _processData(Map<String, dynamic> data) {
    if (!mounted) return;

    bool hasChanges = false;
    String? error;

    try {
      if (data.containsKey('left_hand') && data['left_hand'] is Map) {
        final leftData = data['left_hand'] as Map<String, dynamic>;
        _leftHand = _parseHandData(leftData);
        _leftGyroHistory.add(_leftHand.gyro);
        _leftAccelHistory.add(_leftHand.accel);  // NOUVELLE LIGNE
        _trimHistory(_leftGyroHistory);
        _trimHistory(_leftAccelHistory);  // NOUVELLE LIGNE
        hasChanges = true;
      }

      if (data.containsKey('right_hand') && data['right_hand'] is Map) {
        final rightData = data['right_hand'] as Map<String, dynamic>;
        _rightHand = _parseHandData(rightData);
        _rightGyroHistory.add(_rightHand.gyro);
        _rightAccelHistory.add(_rightHand.accel);  // NOUVELLE LIGNE
        _trimHistory(_rightGyroHistory);
        _trimHistory(_rightAccelHistory);  // NOUVELLE LIGNE
        hasChanges = true;
      }
        // Format 2: Données à plat avec préfixes (left_gyro_x, right_flex_0, etc.)
      if (!hasChanges && data.containsKey('left_gyro_x')) {
        _leftHand = _parseFlattendHandData(data, 'left');
        _rightHand = _parseFlattendHandData(data, 'right');
        _leftGyroHistory.add(_leftHand.gyro);
        _rightGyroHistory.add(_rightHand.gyro);
        _leftAccelHistory.add(_leftHand.accel);  // NOUVELLE LIGNE
        _rightAccelHistory.add(_rightHand.accel);  // NOUVELLE LIGNE
        _trimHistory(_leftGyroHistory);
        _trimHistory(_rightGyroHistory);
        _trimHistory(_leftAccelHistory);  // NOUVELLE LIGNE
        _trimHistory(_rightAccelHistory);  // NOUVELLE LIGNE
        hasChanges = true;
      }

      // Format 3: Gyro seul au niveau racine
      if (!hasChanges && data.containsKey('gyro')) {
        final gyro = _parseGyro(data['gyro']);
        final accel = _parseAccel(data['accel']);  // NOUVELLE LIGNE
        if (gyro != null) {
          final flex = _parseFlex(data['flex_sensors'] ?? data['flex']);
          final hand = data['hand']?.toString().toLowerCase() ?? 'both';

          final handData = HandData(
              gyro: gyro,
              accel: accel ?? const AccelData(x: 0, y: 0, z: 0),  // MODIFIER
              flexSensors: flex
          );

          if (hand == 'left' || hand == 'both') {
            _leftHand = handData;
            _leftGyroHistory.add(gyro);
            if (accel != null) _leftAccelHistory.add(accel);  // NOUVELLE LIGNE
            _trimHistory(_leftGyroHistory);
            _trimHistory(_leftAccelHistory);  // NOUVELLE LIGNE
          }
          if (hand == 'right' || hand == 'both') {
            _rightHand = handData;
            _rightGyroHistory.add(gyro);
            if (accel != null) _rightAccelHistory.add(accel);  // NOUVELLE LIGNE
            _trimHistory(_rightGyroHistory);
            _trimHistory(_rightAccelHistory);  // NOUVELLE LIGNE
          }
          hasChanges = true;
        }
      }

      // Format 4: x, y, z directement à la racine
      if (!hasChanges && data.containsKey('x') && data.containsKey('y')) {
        final gyro = GyroData(
          x: _toDouble(data['x']),
          y: _toDouble(data['y']),
          z: _toDouble(data['z'] ?? 0),
        );
        // NOUVEAU : Chercher aussi les données d'accéléromètre
        final accel = AccelData(
          x: _toDouble(data['ax'] ?? data['accel_x'] ?? 0),
          y: _toDouble(data['ay'] ?? data['accel_y'] ?? 0),
          z: _toDouble(data['az'] ?? data['accel_z'] ?? 0),
        );
        final flex = _parseFlex(data['flex_sensors'] ?? data['flex'] ?? data['f']);

        _leftHand = HandData(gyro: gyro, accel: accel, flexSensors: flex);
        _rightHand = HandData(gyro: gyro, accel: accel, flexSensors: flex);
        _leftGyroHistory.add(gyro);
        _rightGyroHistory.add(gyro);
        _leftAccelHistory.add(accel);  // NOUVELLE LIGNE
        _rightAccelHistory.add(accel);  // NOUVELLE LIGNE
        _trimHistory(_leftGyroHistory);
        _trimHistory(_rightGyroHistory);
        _trimHistory(_leftAccelHistory);  // NOUVELLE LIGNE
        _trimHistory(_rightAccelHistory);  // NOUVELLE LIGNE
        hasChanges = true;
      }

      // Format 5: Tableau de valeurs [gx, gy, gz, f0, f1, f2, f3, f4, ...]
      if (!hasChanges && data.containsKey('values') && data['values'] is List) {
        final values = data['values'] as List;
        if (values.length >= 3) {
          final gyro = GyroData(
            x: _toDouble(values[0]),
            y: _toDouble(values[1]),
            z: _toDouble(values[2]),
          );
          // NOUVEAU : Si le tableau contient aussi l'accéléromètre
          AccelData accel = const AccelData(x: 0, y: 0, z: 0);
          if (values.length >= 11) {  // gyro(3) + flex(5) + accel(3)
            accel = AccelData(
              x: _toDouble(values[8]),
              y: _toDouble(values[9]),
              z: _toDouble(values[10]),
            );
          }

          List<int> flex = [0, 0, 0, 0, 0];
          if (values.length >= 8) {
            flex = List.generate(5, (i) => _toInt(values[3 + i]));
          }

          _leftHand = HandData(gyro: gyro, accel: accel, flexSensors: flex);
          _rightHand = HandData(gyro: gyro, accel: accel, flexSensors: flex);
          _leftGyroHistory.add(gyro);
          _rightGyroHistory.add(gyro);
          _leftAccelHistory.add(accel);  // NOUVELLE LIGNE
          _rightAccelHistory.add(accel);  // NOUVELLE LIGNE
          _trimHistory(_leftGyroHistory);
          _trimHistory(_rightGyroHistory);
          _trimHistory(_leftAccelHistory);  // NOUVELLE LIGNE
          _trimHistory(_rightAccelHistory);  // NOUVELLE LIGNE
          hasChanges = true;
        }
      }

      if (hasChanges) {
        _parseSuccessCount++;
        _lastParseError = null;
      } else {
        error = 'Format non reconnu: ${data.keys.join(', ')}';
      }
    } catch (e) {
      error = e.toString();
    }

    if (error != null) {
      _parseFailCount++;
      _lastParseError = error;
    }

    _scheduleUiUpdate();
  }

  HandData _parseHandData(Map<String, dynamic> data) {
    final gyro = _parseGyro(data['gyro']);
    final accel = _parseAccel(data['accel']);  // AJOUTER CETTE LIGNE
    final flex = _parseFlex(data['flex_sensors'] ?? data['flex']);

    return HandData(
      gyro: gyro ?? const GyroData(x: 0, y: 0, z: 0),
      accel: accel ?? const AccelData(x: 0, y: 0, z: 0),  // AJOUTER CETTE LIGNE
      flexSensors: flex,
    );
  }


  HandData _parseFlattendHandData(Map<String, dynamic> data, String prefix) {
    final gyro = GyroData(
      x: _toDouble(data['${prefix}_gyro_x'] ?? data['${prefix}_gx'] ?? 0),
      y: _toDouble(data['${prefix}_gyro_y'] ?? data['${prefix}_gy'] ?? 0),
      z: _toDouble(data['${prefix}_gyro_z'] ?? data['${prefix}_gz'] ?? 0),
    );

    // NOUVEAU CODE pour l'accéléromètre
    final accel = AccelData(
      x: _toDouble(data['${prefix}_accel_x'] ?? data['${prefix}_ax'] ?? 0),
      y: _toDouble(data['${prefix}_accel_y'] ?? data['${prefix}_ay'] ?? 0),
      z: _toDouble(data['${prefix}_accel_z'] ?? data['${prefix}_az'] ?? 0),
    );

    final flex = List.generate(5, (i) =>
        _toInt(data['${prefix}_flex_$i'] ?? data['${prefix}_f$i'] ?? 0)
    );

    return HandData(
      gyro: gyro,
      accel: accel,  // AJOUTER cette ligne
      flexSensors: flex,
    );
  }

  GyroData? _parseGyro(dynamic data) {
    if (data == null) return null;

    if (data is Map) {
      return GyroData(
        x: _toDouble(data['x'] ?? data['X'] ?? 0),
        y: _toDouble(data['y'] ?? data['Y'] ?? 0),
        z: _toDouble(data['z'] ?? data['Z'] ?? 0),
      );
    }


    if (data is List && data.length >= 3) {
      return GyroData(
        x: _toDouble(data[0]),
        y: _toDouble(data[1]),
        z: _toDouble(data[2]),
      );
    }

    return null;
  }
  AccelData? _parseAccel(dynamic data) {
    if (data == null) return null;

    if (data is Map) {
      return AccelData(
        x: _toDouble(data['x'] ?? data['X'] ?? 0),
        y: _toDouble(data['y'] ?? data['Y'] ?? 0),
        z: _toDouble(data['z'] ?? data['Z'] ?? 0),
      );
    }

    if (data is List && data.length >= 3) {
      return AccelData(
        x: _toDouble(data[0]),
        y: _toDouble(data[1]),
        z: _toDouble(data[2]),
      );
    }

    return null;
  }

  List<int> _parseFlex(dynamic data) {
    if (data == null) return [0, 0, 0, 0, 0];

    if (data is List) {
      final result = <int>[];
      for (var i = 0; i < 5; i++) {
        if (i < data.length) {
          result.add(_toInt(data[i]));
        } else {
          result.add(0);
        }
      }
      return result;
    }

    return [0, 0, 0, 0, 0];
  }

  double _toDouble(dynamic value) {
    if (value == null) return 0.0;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0.0;
    return 0.0;
  }

  int _toInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    if (value is double) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }

  void _trimHistory(List list) {
    while (list.length > _maxHistorySize) {
      list.removeAt(0);
    }
  }


  @override
  Widget build(BuildContext context) {
    return Consumer<ConnectionProvider>(
      builder: (context, provider, child) {
        return SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildPageHeader(context, provider),
              const SizedBox(height: AppSpacing.lg),
              if (!provider.isConnected)
                _buildPlaceholder(context)
              else if (_leftGyroHistory.isEmpty && _rightGyroHistory.isEmpty)
                _buildWaitingForData(context)
              else
                _buildVisualizationContent(context),
              if (_showDebug && provider.isConnected)
                _buildDebugPanel(context),
            ],
          ),
        );
      },
    );
  }
  Widget _buildPageHeader(BuildContext context, ConnectionProvider provider) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.show_chart, size: 28, color: AppColors.primary),
            const SizedBox(width: AppSpacing.md),
            Text(
              'Visualisation temps réel',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const Spacer(),
            // Bouton debug
            IconButton(
              icon: Icon(
                _showDebug ? Icons.bug_report : Icons.bug_report_outlined,
                color: _showDebug ? AppColors.warning : null,
              ),
              onPressed: _toggleDebug,
              tooltip: 'Afficher/masquer debug',
            ),
            if (_leftGyroHistory.isNotEmpty)
              Chip(
                label: Text('${_leftGyroHistory.length} pts'),
                backgroundColor: AppColors.success.withValues(alpha: 0.2),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Données des capteurs en direct depuis les gants ESP32',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Colors.grey,
          ),
        ),
      ],
    );
  }

  Widget _buildVisualizationContent(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width > 600;

    if (isWide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _buildHandSection(
              context,
              'Main Gauche',
              _leftHand,
              _leftGyroHistory,
              _leftAccelHistory,
              AppColors.leftHand,
            ),
          ),
          const SizedBox(width: AppSpacing.lg),
          Expanded(
            child: _buildHandSection(
              context,
              'Main Droite',
              _rightHand,
              _rightGyroHistory,
              _rightAccelHistory,
              AppColors.rightHand,
            ),
          ),
        ],
      );
    } else {
      return Column(
        children: [
          _buildHandSection(
            context,
            'Main Gauche',
            _leftHand,
            _leftGyroHistory,
            _leftAccelHistory,
            AppColors.leftHand,
          ),
          const SizedBox(height: AppSpacing.lg),
          _buildHandSection(
            context,
            'Main Droite',
            _rightHand,
            _rightGyroHistory,
            _rightAccelHistory,
            AppColors.rightHand,
          ),
        ],
      );
    }
  }



  Widget _buildHeader(BuildContext context, ConnectionProvider provider) {
    return Row(
      children: [
        const Icon(Icons.show_chart, size: 20),
        const SizedBox(width: AppSpacing.sm),
        Text(
          'Visualisation RT',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const Spacer(),
        if (provider.isConnected) ...[
          // Bouton debug
          IconButton(
            icon: Icon(
              _showDebug ? Icons.bug_report : Icons.bug_report_outlined,
              color: _showDebug ? AppColors.warning : null,
              size: 20,
            ),
            onPressed: _toggleDebug,
            tooltip: 'Afficher/masquer debug',
          ),
          const SizedBox(width: AppSpacing.sm),
          if (_leftGyroHistory.isNotEmpty)
            Chip(
              label: Text('${_leftGyroHistory.length} pts'),
              backgroundColor: AppColors.success.withValues(alpha: 0.2),
            )
          else
            Chip(
              label: Text('$_parseSuccessCount/$_parseFailCount'),
              backgroundColor: _parseFailCount > _parseSuccessCount
                  ? AppColors.error.withValues(alpha: 0.2)
                  : AppColors.warning.withValues(alpha: 0.2),
            ),
        ],
      ],
    );
  }

  Widget _buildDebugPanel(BuildContext context) {
    final provider = context.watch<ConnectionProvider>();
    final wsService = provider.wsService;

    return Container(
      margin: const EdgeInsets.only(top: AppSpacing.lg),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.bug_report, color: AppColors.warning, size: 16),
              const SizedBox(width: AppSpacing.sm),
              const Text(
                'Debug Panel',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppColors.warning,
                ),
              ),
              const Spacer(),
              // Bouton reset décodeur
              IconButton(
                icon: const Icon(Icons.refresh, size: 16),
                onPressed: () {
                  wsService.resetDecoder();
                  setState(() {});
                },
                tooltip: 'Reset décodeur',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(Icons.delete_sweep, size: 16),
                onPressed: () => setState(() {
                  _leftGyroHistory.clear();
                  _rightGyroHistory.clear();
                  _parseSuccessCount = 0;
                  _parseFailCount = 0;
                  _rawMessageCount = 0;
                  _lastRawMessage = null;
                  _lastParseError = null;
                }),
                tooltip: 'Réinitialiser stats',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          const Divider(height: 1),
          const SizedBox(height: AppSpacing.sm),

          // Stats messages
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              _buildStatChip('Binaire', wsService.binaryMessageCount, Colors.cyan),
              _buildStatChip('Texte', wsService.textMessageCount, Colors.orange),
              _buildStatChip('Parsés OK', _parseSuccessCount, Colors.green),
              _buildStatChip('Erreurs décode', wsService.decodeErrorCount, Colors.red),
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          // État du décodeur
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.blue.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: Colors.blue.withValues(alpha: 0.3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Décodeur différentiel:',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.blue),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    _buildDecoderStatus('ESP1 (G)', wsService.decoder.esp1Initialized, Colors.blue),
                    const SizedBox(width: 16),
                    _buildDecoderStatus('ESP2 (D)', wsService.decoder.esp2Initialized, Colors.purple),
                    const Spacer(),
                    Text(
                      'Paquets: ${wsService.decoder.packetCount}',
                      style: const TextStyle(fontSize: 10),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),

          // Last raw message
          const Text(
            'Dernier message:',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(4),
            ),
            child: SelectableText(
              _lastRawMessage ?? 'Aucun message reçu',
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 10,
                color: Colors.greenAccent,
              ),
              maxLines: 4,
            ),
          ),

          // Parse error
          if (_lastParseError != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                'Erreur: $_lastParseError',
                style: const TextStyle(
                  fontSize: 10,
                  color: AppColors.error,
                ),
              ),
            ),
          ],

          const SizedBox(height: AppSpacing.sm),

          // History info
          Row(
            children: [
              Text(
                'Historique: L=${_leftGyroHistory.length} | R=${_rightGyroHistory.length}',
                style: const TextStyle(fontSize: 11),
              ),
              const Spacer(),
              Text(
                'Sub: ${_dataSubscription != null ? "OK" : "OFF"}',
                style: TextStyle(
                  fontSize: 11,
                  color: _dataSubscription != null ? Colors.green : Colors.red,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDecoderStatus(String label, bool initialized, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: initialized ? Colors.green : Colors.grey,
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(fontSize: 10, color: color),
        ),
      ],
    );
  }

  Widget _buildStatChip(String label, int value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(
        '$label: $value',
        style: TextStyle(fontSize: 10, color: color, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _buildPlaceholder(BuildContext context) {
    return Container(
      height: 200,
      alignment: Alignment.center,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.sensors_off,
            size: 48,
            color: Colors.grey.shade400,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Connectez-vous aux gants pour visualiser les données',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Colors.grey,
                ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildWaitingForData(BuildContext context) {
    return Container(
      height: 200,
      alignment: Alignment.center,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Connecté, en attente de données...',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Colors.grey,
                ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Cliquez sur l\'icône debug pour voir les messages reçus',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Colors.grey,
                ),
            textAlign: TextAlign.center,
          ),
          if (_parseFailCount > 0) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              '$_parseFailCount messages reçus mais format non reconnu',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.warning,
                  ),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildWideLayout(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [

        Expanded(
          child: _buildHandSection(
            context,
            'Main Gauche',
            _leftHand,
            _leftGyroHistory,
            _leftAccelHistory,  // NOUVEAU PARAMÈTRE
            AppColors.leftHand,
          ),
        ),
        const SizedBox(width: AppSpacing.lg),
        Expanded(
          child: _buildHandSection(
            context,
            'Main Droite',
            _rightHand,
            _rightGyroHistory,
            _rightAccelHistory,  // NOUVEAU PARAMÈTRE
            AppColors.rightHand,
          ),
        ),
      ],
    );
  }

  Widget _buildNarrowLayout(BuildContext context) {
    return Column(
      children: [
        _buildHandSection(
          context,
          'Main Gauche',
          _leftHand,
          _leftGyroHistory,
          _leftAccelHistory,  // NOUVEAU PARAMÈTRE
          AppColors.leftHand,
        ),
        const SizedBox(height: AppSpacing.lg),
        _buildHandSection(
          context,
          'Main Droite',
          _rightHand,
          _rightGyroHistory,
          _rightAccelHistory,  // NOUVEAU PARAMÈTRE
          AppColors.rightHand,
        ),
      ],
    );
  }

  Widget _buildHandSection(
      BuildContext context,
      String title,
      HandData handData,
      List<GyroData> gyroHistory,
      List<AccelData> accelHistory,  // NOUVEAU PARAMÈTRE
      Color color,
      ) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 4,
                height: 20,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                title,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              if (gyroHistory.isNotEmpty)
                Chip(
                  label: Text('${gyroHistory.length} pts'),
                  backgroundColor: AppColors.success.withValues(alpha: 0.2),
                )
              else
                Chip(
                  label: Text('$_parseSuccessCount/$_parseFailCount'),
                  backgroundColor: _parseFailCount > _parseSuccessCount
                      ? AppColors.error.withValues(alpha: 0.2)
                      : AppColors.warning.withValues(alpha: 0.2),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          // Graphique Gyroscope
          GyroChart(
            data: gyroHistory,
            title: 'Gyroscope',
            height: 100,
          ),
          const SizedBox(height: AppSpacing.lg),
          // NOUVEAU : Graphique Accéléromètre
          AccelChart(
            data: accelHistory,
            title: 'Accéléromètre',
            height: 100,
          ),
          const SizedBox(height: AppSpacing.lg),
          // Barres Flex
          FlexSensorBars(
            values: handData.flexSensors,
            title: 'Capteurs Flex',
            color: color,
            height: 80,
          ),
        ],
      ),
    );
  }
}
