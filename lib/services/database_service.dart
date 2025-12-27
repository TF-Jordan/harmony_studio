/// Service de base de données SQLite pour la persistance des données
library;

import 'dart:async';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/gesture_sample.dart';

/// Service de gestion de la base de données SQLite
class DatabaseService {
  static Database? _database;
  static const String _dbName = 'gesture_labels.db';
  static const int _dbVersion = 1;

  /// Obtient l'instance de la base de données (lazy initialization)
  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  /// Initialise la base de données
  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, _dbName);

    return await openDatabase(
      path,
      version: _dbVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  /// Crée les tables lors de la première initialisation
  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE gesture_labels (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        label TEXT NOT NULL,
        timestamp TEXT NOT NULL,
        sample_count INTEGER NOT NULL,
        samples_json TEXT NOT NULL,
        metadata_json TEXT,
        created_at TEXT DEFAULT CURRENT_TIMESTAMP
      )
    ''');

    // Index pour recherche rapide par label
    await db.execute('''
      CREATE INDEX idx_label ON gesture_labels(label)
    ''');

    // Index pour tri par timestamp
    await db.execute('''
      CREATE INDEX idx_timestamp ON gesture_labels(timestamp)
    ''');
  }

  /// Gestion des migrations de version
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    // Migrations futures ici
  }

  // ============ OPÉRATIONS CRUD ============

  /// Insère un nouveau GestureLabel
  Future<int> insertGestureLabel(GestureLabel label) async {
    final db = await database;
    return await db.insert(
      'gesture_labels',
      label.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Met à jour un GestureLabel existant
  Future<int> updateGestureLabel(GestureLabel label) async {
    if (label.id == null) {
      throw ArgumentError('ID requis pour la mise à jour');
    }
    final db = await database;
    return await db.update(
      'gesture_labels',
      label.toDbMap(),
      where: 'id = ?',
      whereArgs: [label.id],
    );
  }

  /// Supprime un GestureLabel par ID
  Future<int> deleteGestureLabel(int id) async {
    final db = await database;
    return await db.delete(
      'gesture_labels',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Supprime tous les GestureLabels avec un label donné
  Future<int> deleteByLabel(String label) async {
    final db = await database;
    return await db.delete(
      'gesture_labels',
      where: 'label = ?',
      whereArgs: [label],
    );
  }

  // ============ REQUÊTES DE LECTURE ============

  /// Récupère tous les GestureLabels
  Future<List<GestureLabel>> getAllGestureLabels() async {
    final db = await database;
    final maps = await db.query(
      'gesture_labels',
      orderBy: 'timestamp DESC',
    );
    return maps.map(GestureLabel.fromDbMap).toList();
  }

  /// Récupère un GestureLabel par ID
  Future<GestureLabel?> getGestureLabelById(int id) async {
    final db = await database;
    final maps = await db.query(
      'gesture_labels',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (maps.isEmpty) return null;
    return GestureLabel.fromDbMap(maps.first);
  }

  /// Récupère tous les GestureLabels avec un label donné
  Future<List<GestureLabel>> getGestureLabelsByLabel(String label) async {
    final db = await database;
    final maps = await db.query(
      'gesture_labels',
      where: 'label = ?',
      whereArgs: [label],
      orderBy: 'timestamp DESC',
    );
    return maps.map(GestureLabel.fromDbMap).toList();
  }

  /// Recherche de labels par texte partiel
  Future<List<GestureLabel>> searchGestureLabels(String query) async {
    final db = await database;
    final maps = await db.query(
      'gesture_labels',
      where: 'label LIKE ?',
      whereArgs: ['%$query%'],
      orderBy: 'timestamp DESC',
    );
    return maps.map(GestureLabel.fromDbMap).toList();
  }

  /// Récupère les N derniers enregistrements
  Future<List<GestureLabel>> getRecentGestureLabels({int limit = 10}) async {
    final db = await database;
    final maps = await db.query(
      'gesture_labels',
      orderBy: 'timestamp DESC',
      limit: limit,
    );
    return maps.map(GestureLabel.fromDbMap).toList();
  }

  // ============ STATISTIQUES ============

  /// Récupère la liste de tous les labels distincts
  Future<List<String>> getDistinctLabels() async {
    final db = await database;
    final result = await db.rawQuery(
      'SELECT DISTINCT label FROM gesture_labels ORDER BY label',
    );
    return result.map((row) => row['label'] as String).toList();
  }

  /// Récupère le nombre total d'enregistrements
  Future<int> getTotalCount() async {
    final db = await database;
    final result =
        await db.rawQuery('SELECT COUNT(*) as count FROM gesture_labels');
    return result.first['count'] as int? ?? 0;
  }

  /// Récupère le nombre de labels distincts
  Future<int> getDistinctLabelCount() async {
    final db = await database;
    final result = await db.rawQuery(
      'SELECT COUNT(DISTINCT label) as count FROM gesture_labels',
    );
    return result.first['count'] as int? ?? 0;
  }

  /// Récupère le nombre total d'échantillons
  Future<int> getTotalSampleCount() async {
    final db = await database;
    final result = await db.rawQuery(
      'SELECT SUM(sample_count) as total FROM gesture_labels',
    );
    return (result.first['total'] as int?) ?? 0;
  }

  /// Récupère les statistiques par label
  Future<List<LabelStatistics>> getLabelStatistics() async {
    final db = await database;
    final result = await db.rawQuery('''
      SELECT
        label,
        COUNT(*) as record_count,
        SUM(sample_count) as total_samples,
        MAX(timestamp) as last_recorded
      FROM gesture_labels
      GROUP BY label
      ORDER BY record_count DESC
    ''');

    return result.map(LabelStatistics.fromDbMap).toList();
  }

  /// Récupère les suggestions de labels pour l'auto-complétion
  Future<List<String>> getLabelSuggestions(String prefix,
      {int limit = 5}) async {
    final db = await database;
    final result = await db.rawQuery(
      '''
      SELECT DISTINCT label
      FROM gesture_labels
      WHERE label LIKE ?
      ORDER BY (
        SELECT COUNT(*) FROM gesture_labels g2
        WHERE g2.label = gesture_labels.label
      ) DESC
      LIMIT ?
    ''',
      ['$prefix%', limit],
    );
    return result.map((row) => row['label'] as String).toList();
  }

  // ============ EXPORT ============

  /// Exporte tous les GestureLabels d'un label spécifique en JSON
  Future<List<Map<String, dynamic>>> exportLabelToJson(String label) async {
    final labels = await getGestureLabelsByLabel(label);
    return labels.map((l) => l.toJson()).toList();
  }

  /// Exporte tous les données en format CSV
  Future<String> exportAllToCsv() async {
    final labels = await getAllGestureLabels();
    final buffer = StringBuffer();

    // En-tête CSV
    buffer.writeln(
      'id,label,timestamp,sample_count,avg_duration_ms,total_data_points',
    );

    // Données
    for (final label in labels) {
      buffer.writeln(
        '${label.id},'
        '"${label.label}",'
        '${label.timestamp.toIso8601String()},'
        '${label.sampleCount},'
        '${label.averageDurationMs.toStringAsFixed(2)},'
        '${label.totalDataPoints}',
      );
    }

    return buffer.toString();
  }

  /// Exporte un label spécifique en format CSV détaillé
  Future<String> exportLabelToCsv(String label) async {
    final labels = await getGestureLabelsByLabel(label);
    final buffer = StringBuffer();

    // En-tête CSV
    buffer.writeln(
      'label,record_id,sample_id,timestamp_ms,'
      'left_gyro_x,left_gyro_y,left_gyro_z,'
      'left_flex_0,left_flex_1,left_flex_2,left_flex_3,left_flex_4,'
      'right_gyro_x,right_gyro_y,right_gyro_z,'
      'right_flex_0,right_flex_1,right_flex_2,right_flex_3,right_flex_4',
    );

    // Données
    for (final gestureLabel in labels) {
      for (final sample in gestureLabel.samples) {
        for (final point in sample.dataPoints) {
          buffer.writeln(
            '"${gestureLabel.label}",'
            '${gestureLabel.id},'
            '${sample.sampleId},'
            '${point.timestampMs},'
            '${point.leftHand.gyro.x},'
            '${point.leftHand.gyro.y},'
            '${point.leftHand.gyro.z},'
            '${point.leftHand.flexSensors.join(',')},'
            '${point.rightHand.gyro.x},'
            '${point.rightHand.gyro.y},'
            '${point.rightHand.gyro.z},'
            '${point.rightHand.flexSensors.join(',')}',
          );
        }
      }
    }

    return buffer.toString();
  }

  // ============ UTILITAIRES ============

  /// Supprime toutes les données
  Future<void> clearAll() async {
    final db = await database;
    await db.delete('gesture_labels');
  }

  /// Ferme la connexion à la base de données
  Future<void> close() async {
    if (_database != null) {
      await _database!.close();
      _database = null;
    }
  }
}
