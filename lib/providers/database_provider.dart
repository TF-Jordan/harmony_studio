/// Provider pour la gestion de la base de données et des statistiques
library;

import 'package:flutter/foundation.dart';
import '../models/gesture_sample.dart';
import '../services/database_service.dart';
import '../services/export_service.dart';

/// Provider gérant les opérations de base de données
class DatabaseProvider extends ChangeNotifier {
  final DatabaseService _dbService = DatabaseService();
  late final ExportService _exportService;

  // État
  bool _isLoading = false;
  String? _lastError;

  // Cache des données
  List<GestureLabel> _allLabels = [];
  List<String> _distinctLabels = [];
  List<LabelStatistics> _statistics = [];
  int _totalCount = 0;
  int _totalSamples = 0;

  // Getters
  bool get isLoading => _isLoading;
  String? get lastError => _lastError;
  List<GestureLabel> get allLabels => List.unmodifiable(_allLabels);
  List<String> get distinctLabels => List.unmodifiable(_distinctLabels);
  List<LabelStatistics> get statistics => List.unmodifiable(_statistics);
  int get totalCount => _totalCount;
  int get totalSamples => _totalSamples;
  int get distinctLabelCount => _distinctLabels.length;

  DatabaseProvider() {
    _exportService = ExportService(_dbService);
  }

  /// Initialise le provider et charge les données
  Future<void> initialize() async {
    await refresh();
  }

  /// Rafraîchit toutes les données depuis la BD
  Future<void> refresh() async {
    _isLoading = true;
    _lastError = null;
    notifyListeners();

    try {
      _allLabels = await _dbService.getAllGestureLabels();
      _distinctLabels = await _dbService.getDistinctLabels();
      _statistics = await _dbService.getLabelStatistics();
      _totalCount = await _dbService.getTotalCount();
      _totalSamples = await _dbService.getTotalSampleCount();
    } catch (e) {
      _lastError = 'Erreur de chargement: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Sauvegarde un nouveau GestureLabel
  Future<bool> saveGestureLabel(GestureLabel label) async {
    _isLoading = true;
    notifyListeners();

    try {
      await _dbService.insertGestureLabel(label);
      await refresh();
      return true;
    } catch (e) {
      _lastError = 'Erreur de sauvegarde: $e';
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Supprime un GestureLabel par ID
  Future<bool> deleteGestureLabel(int id) async {
    _isLoading = true;
    notifyListeners();

    try {
      await _dbService.deleteGestureLabel(id);
      await refresh();
      return true;
    } catch (e) {
      _lastError = 'Erreur de suppression: $e';
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Supprime tous les enregistrements d'un label
  Future<bool> deleteByLabel(String label) async {
    _isLoading = true;
    notifyListeners();

    try {
      await _dbService.deleteByLabel(label);
      await refresh();
      return true;
    } catch (e) {
      _lastError = 'Erreur de suppression: $e';
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Récupère les suggestions de labels pour l'auto-complétion
  Future<List<String>> getLabelSuggestions(String prefix) async {
    if (prefix.isEmpty) return _distinctLabels.take(5).toList();
    return await _dbService.getLabelSuggestions(prefix);
  }

  /// Recherche de labels
  Future<List<GestureLabel>> searchLabels(String query) async {
    if (query.isEmpty) return _allLabels;
    return await _dbService.searchGestureLabels(query);
  }

  /// Récupère les labels récents
  Future<List<GestureLabel>> getRecentLabels({int limit = 10}) async {
    return await _dbService.getRecentGestureLabels(limit: limit);
  }

  /// Récupère un label par ID
  Future<GestureLabel?> getLabelById(int id) async {
    return await _dbService.getGestureLabelById(id);
  }

  /// Récupère tous les labels avec un nom donné
  Future<List<GestureLabel>> getLabelsByName(String name) async {
    return await _dbService.getGestureLabelsByLabel(name);
  }

  // ============ EXPORT ============

  /// Exporte toutes les données en JSON
  Future<ExportResult> exportAllToJson() async {
    return await _exportService.exportAllToJson();
  }

  /// Exporte un label en JSON
  Future<ExportResult> exportLabelToJson(String label) async {
    return await _exportService.exportLabelToJson(label);
  }

  /// Exporte toutes les données en CSV
  Future<ExportResult> exportAllToCsv() async {
    return await _exportService.exportAllToCsv();
  }

  /// Exporte un label en CSV
  Future<ExportResult> exportLabelToCsv(String label) async {
    return await _exportService.exportLabelToCsv(label);
  }

  /// Exporte et partage
  Future<ExportResult> exportAndShare(String label, ExportFormat format) async {
    return await _exportService.exportAndShare(label, format);
  }

  // ============ MAINTENANCE ============

  /// Supprime toutes les données
  Future<void> clearAll() async {
    _isLoading = true;
    notifyListeners();

    try {
      await _dbService.clearAll();
      await refresh();
    } catch (e) {
      _lastError = 'Erreur lors de la suppression: $e';
      _isLoading = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _dbService.close();
    super.dispose();
  }
}
