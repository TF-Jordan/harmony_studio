/// Service d'export des données en différents formats
library;

import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../models/gesture_sample.dart';
import 'database_service.dart';

/// Formats d'export disponibles
enum ExportFormat { json, csv }

/// Résultat d'une opération d'export
class ExportResult {
  final bool success;
  final String? filePath;
  final String? error;

  const ExportResult({
    required this.success,
    this.filePath,
    this.error,
  });

  factory ExportResult.success(String path) =>
      ExportResult(success: true, filePath: path);

  factory ExportResult.failure(String error) =>
      ExportResult(success: false, error: error);
}

/// Service pour l'export des données
class ExportService {
  final DatabaseService _databaseService;

  ExportService(this._databaseService);

  /// Exporte toutes les données en JSON
  Future<ExportResult> exportAllToJson() async {
    try {
      final labels = await _databaseService.getAllGestureLabels();
      final data = {
        'export_date': DateTime.now().toIso8601String(),
        'total_records': labels.length,
        'total_samples':
            labels.fold<int>(0, (sum, l) => sum + l.samples.length),
        'labels': labels.map((l) => l.toJson()).toList(),
      };

      final jsonString = const JsonEncoder.withIndent('  ').convert(data);
      final filePath = await _saveToFile(
        'gesture_data_${_timestamp()}.json',
        jsonString,
      );

      return ExportResult.success(filePath);
    } catch (e) {
      return ExportResult.failure('Erreur d\'export JSON: $e');
    }
  }

  /// Exporte les données d'un label spécifique en JSON
  Future<ExportResult> exportLabelToJson(String label) async {
    try {
      final labels = await _databaseService.getGestureLabelsByLabel(label);
      if (labels.isEmpty) {
        return ExportResult.failure('Aucune donnée trouvée pour "$label"');
      }

      final data = {
        'export_date': DateTime.now().toIso8601String(),
        'label': label,
        'total_records': labels.length,
        'total_samples':
            labels.fold<int>(0, (sum, l) => sum + l.samples.length),
        'records': labels.map((l) => l.toJson()).toList(),
      };

      final jsonString = const JsonEncoder.withIndent('  ').convert(data);
      final filePath = await _saveToFile(
        'gesture_${_sanitizeFilename(label)}_${_timestamp()}.json',
        jsonString,
      );

      return ExportResult.success(filePath);
    } catch (e) {
      return ExportResult.failure('Erreur d\'export JSON: $e');
    }
  }

  /// Exporte toutes les données en CSV (résumé)
  Future<ExportResult> exportAllToCsv() async {
    try {
      final csvContent = await _databaseService.exportAllToCsv();
      final filePath = await _saveToFile(
        'gesture_summary_${_timestamp()}.csv',
        csvContent,
      );

      return ExportResult.success(filePath);
    } catch (e) {
      return ExportResult.failure('Erreur d\'export CSV: $e');
    }
  }

  /// Exporte les données d'un label en CSV détaillé
  Future<ExportResult> exportLabelToCsv(String label) async {
    try {
      final csvContent = await _databaseService.exportLabelToCsv(label);
      final filePath = await _saveToFile(
        'gesture_${_sanitizeFilename(label)}_${_timestamp()}.csv',
        csvContent,
      );

      return ExportResult.success(filePath);
    } catch (e) {
      return ExportResult.failure('Erreur d\'export CSV: $e');
    }
  }

  /// Exporte et partage via le système
  Future<ExportResult> exportAndShare(
    String label,
    ExportFormat format,
  ) async {
    final result = format == ExportFormat.json
        ? await exportLabelToJson(label)
        : await exportLabelToCsv(label);

    if (result.success && result.filePath != null) {
      await Share.shareXFiles(
        [XFile(result.filePath!)],
        subject: 'Export données geste: $label',
      );
    }

    return result;
  }

  /// Exporte un GestureLabel unique en JSON
  Future<String> exportSingleLabelToJsonString(GestureLabel label) async {
    return const JsonEncoder.withIndent('  ').convert(label.toJson());
  }

  /// Sauvegarde le contenu dans un fichier
  Future<String> _saveToFile(String filename, String content) async {
    final directory = await getApplicationDocumentsDirectory();
    final exportDir = Directory('${directory.path}/exports');

    if (!await exportDir.exists()) {
      await exportDir.create(recursive: true);
    }

    final file = File('${exportDir.path}/$filename');
    await file.writeAsString(content);
    return file.path;
  }

  /// Génère un timestamp pour le nom de fichier
  String _timestamp() {
    final now = DateTime.now();
    return '${now.year}${_pad(now.month)}${_pad(now.day)}_'
        '${_pad(now.hour)}${_pad(now.minute)}${_pad(now.second)}';
  }

  /// Pad un nombre avec un zéro
  String _pad(int n) => n.toString().padLeft(2, '0');

  /// Nettoie un nom pour l'utiliser comme nom de fichier
  String _sanitizeFilename(String name) {
    return name
        .replaceAll(RegExp(r'[^\w\s-]'), '')
        .replaceAll(RegExp(r'\s+'), '_')
        .toLowerCase();
  }

  /// Liste les fichiers d'export existants
  Future<List<FileSystemEntity>> listExports() async {
    final directory = await getApplicationDocumentsDirectory();
    final exportDir = Directory('${directory.path}/exports');

    if (!await exportDir.exists()) {
      return [];
    }

    return exportDir.listSync()
      ..sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));
  }

  /// Supprime un fichier d'export
  Future<bool> deleteExport(String filePath) async {
    try {
      final file = File(filePath);
      if (await file.exists()) {
        await file.delete();
        return true;
      }
      return false;
    } catch (e) {
      return false;
    }
  }
}
