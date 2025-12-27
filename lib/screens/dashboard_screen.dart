/// Dashboard des statistiques et gestion des données
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import '../providers/database_provider.dart';
import '../models/gesture_sample.dart';
import '../services/export_service.dart';
import '../theme/app_theme.dart';

/// Écran du dashboard statistiques
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  String _searchQuery = '';
  String? _selectedLabelForExport;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<DatabaseProvider>().refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<DatabaseProvider>(
      builder: (context, db, child) {
        if (db.isLoading && db.allLabels.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }

        return RefreshIndicator(
          onRefresh: db.refresh,
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildSummaryCards(context, db),
                      const SizedBox(height: AppSpacing.xl),
                      _buildDistributionChart(context, db),
                      const SizedBox(height: AppSpacing.xl),
                      _buildExportSection(context, db),
                      const SizedBox(height: AppSpacing.xl),
                      _buildSearchSection(context),
                    ],
                  ),
                ),
              ),
              _buildRecordsList(context, db),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSummaryCards(BuildContext context, DatabaseProvider db) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth > 600;
        final children = [
          _SummaryCard(
            title: 'Signes distincts',
            value: '${db.distinctLabelCount}',
            icon: Icons.gesture,
            color: AppColors.primary,
          ),
          _SummaryCard(
            title: 'Enregistrements',
            value: '${db.totalCount}',
            icon: Icons.folder,
            color: AppColors.secondary,
          ),
          _SummaryCard(
            title: 'Échantillons',
            value: '${db.totalSamples}',
            icon: Icons.data_usage,
            color: AppColors.accent,
          ),
        ];

        if (isWide) {
          return Row(
            children: children
                .map((c) => Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.xs,
                        ),
                        child: c,
                      ),
                    ))
                .toList(),
          );
        }

        return Column(
          children: children
              .map((c) => Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: c,
                  ))
              .toList(),
        );
      },
    );
  }

  Widget _buildDistributionChart(BuildContext context, DatabaseProvider db) {
    if (db.statistics.isEmpty) {
      return const SizedBox.shrink();
    }

    final topStats = db.statistics.take(10).toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Distribution par label',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: AppSpacing.lg),
            SizedBox(
              height: 200,
              child: BarChart(
                BarChartData(
                  alignment: BarChartAlignment.spaceAround,
                  maxY: topStats
                          .map((s) => s.totalSamples.toDouble())
                          .reduce((a, b) => a > b ? a : b) *
                      1.2,
                  barTouchData: BarTouchData(
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipItem: (group, groupIndex, rod, rodIndex) {
                        final stat = topStats[group.x.toInt()];
                        return BarTooltipItem(
                          '${stat.label}\n${stat.totalSamples} échantillons',
                          const TextStyle(color: Colors.white),
                        );
                      },
                    ),
                  ),
                  titlesData: FlTitlesData(
                    show: true,
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (value, meta) {
                          if (value.toInt() >= topStats.length) {
                            return const SizedBox.shrink();
                          }
                          final label = topStats[value.toInt()].label;
                          return Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              label.length > 4
                                  ? '${label.substring(0, 4)}...'
                                  : label,
                              style: const TextStyle(fontSize: 10),
                            ),
                          );
                        },
                        reservedSize: 30,
                      ),
                    ),
                    leftTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  gridData: const FlGridData(show: false),
                  barGroups: topStats.asMap().entries.map((entry) {
                    return BarChartGroupData(
                      x: entry.key,
                      barRods: [
                        BarChartRodData(
                          toY: entry.value.totalSamples.toDouble(),
                          color: _getBarColor(entry.key),
                          width: 20,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(4),
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Color _getBarColor(int index) {
    final colors = [
      AppColors.primary,
      AppColors.secondary,
      AppColors.accent,
      AppColors.chartPurple,
      AppColors.chartCyan,
    ];
    return colors[index % colors.length];
  }

  Widget _buildExportSection(BuildContext context, DatabaseProvider db) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Export des données',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: AppSpacing.lg),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _selectedLabelForExport,
                    decoration: const InputDecoration(
                      labelText: 'Sélectionner un label',
                      prefixIcon: Icon(Icons.label),
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: null,
                        child: Text('Tous les labels'),
                      ),
                      ...db.distinctLabels.map((label) => DropdownMenuItem(
                            value: label,
                            child: Text(label),
                          )),
                    ],
                    onChanged: (value) {
                      setState(() {
                        _selectedLabelForExport = value;
                      });
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _exportData(context, db, ExportFormat.json),
                    icon: const Icon(Icons.code),
                    label: const Text('Export JSON'),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _exportData(context, db, ExportFormat.csv),
                    icon: const Icon(Icons.table_chart),
                    label: const Text('Export CSV'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchSection(BuildContext context) {
    return TextField(
      decoration: const InputDecoration(
        labelText: 'Rechercher un label',
        prefixIcon: Icon(Icons.search),
        hintText: 'Tapez pour filtrer...',
      ),
      onChanged: (value) {
        setState(() {
          _searchQuery = value;
        });
      },
    );
  }

  Widget _buildRecordsList(BuildContext context, DatabaseProvider db) {
    final filteredLabels = _searchQuery.isEmpty
        ? db.allLabels
        : db.allLabels
            .where((l) =>
                l.label.toLowerCase().contains(_searchQuery.toLowerCase()))
            .toList();

    if (filteredLabels.isEmpty) {
      return SliverFillRemaining(
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.folder_open,
                size: 64,
                color: Colors.grey.shade400,
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                _searchQuery.isEmpty
                    ? 'Aucun enregistrement'
                    : 'Aucun résultat pour "$_searchQuery"',
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: Colors.grey,
                    ),
              ),
            ],
          ),
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            final label = filteredLabels[index];
            return _LabelListItem(
              label: label,
              onDelete: () => _deleteLabel(context, db, label),
              onView: () => _viewLabelDetails(context, label),
            );
          },
          childCount: filteredLabels.length,
        ),
      ),
    );
  }

  Future<void> _exportData(
    BuildContext context,
    DatabaseProvider db,
    ExportFormat format,
  ) async {
    ExportResult result;

    if (_selectedLabelForExport != null) {
      result = format == ExportFormat.json
          ? await db.exportLabelToJson(_selectedLabelForExport!)
          : await db.exportLabelToCsv(_selectedLabelForExport!);
    } else {
      result = format == ExportFormat.json
          ? await db.exportAllToJson()
          : await db.exportAllToCsv();
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.success
                ? 'Export réussi: ${result.filePath}'
                : 'Erreur: ${result.error}',
          ),
          backgroundColor:
              result.success ? AppColors.success : AppColors.error,
        ),
      );
    }
  }

  Future<void> _deleteLabel(
    BuildContext context,
    DatabaseProvider db,
    GestureLabel label,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Supprimer l\'enregistrement?'),
        content: Text(
          'Voulez-vous supprimer l\'enregistrement "${label.label}" '
          '(${label.sampleCount} échantillons)?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
            ),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );

    if (confirmed == true && label.id != null) {
      final success = await db.deleteGestureLabel(label.id!);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              success ? 'Enregistrement supprimé' : 'Erreur lors de la suppression',
            ),
            backgroundColor: success ? AppColors.success : AppColors.error,
          ),
        );
      }
    }
  }

  void _viewLabelDetails(BuildContext context, GestureLabel label) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        minChildSize: 0.3,
        expand: false,
        builder: (context, scrollController) {
          return _LabelDetailsSheet(
            label: label,
            scrollController: scrollController,
          );
        },
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const _SummaryCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  Text(
                    value,
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LabelListItem extends StatelessWidget {
  final GestureLabel label;
  final VoidCallback onDelete;
  final VoidCallback onView;

  const _LabelListItem({
    required this.label,
    required this.onDelete,
    required this.onView,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: AppColors.primary.withValues(alpha: 0.1),
          child: Text(
            label.label.isNotEmpty ? label.label[0].toUpperCase() : '?',
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              color: AppColors.primary,
            ),
          ),
        ),
        title: Text(
          label.label,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          '${label.sampleCount} échantillons • ${_formatDate(label.timestamp)}',
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.visibility_outlined),
              onPressed: onView,
              tooltip: 'Voir les détails',
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline, color: AppColors.error),
              onPressed: onDelete,
              tooltip: 'Supprimer',
            ),
          ],
        ),
        onTap: onView,
      ),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.day}/${date.month}/${date.year} ${date.hour}:${date.minute.toString().padLeft(2, '0')}';
  }
}

class _LabelDetailsSheet extends StatelessWidget {
  final GestureLabel label;
  final ScrollController scrollController;

  const _LabelDetailsSheet({
    required this.label,
    required this.scrollController,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            'Label: ${label.label}',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: AppSpacing.md),
          Text('Créé le: ${_formatDateTime(label.timestamp)}'),
          Text('Nombre d\'échantillons: ${label.sampleCount}'),
          Text('Durée moyenne: ${label.averageDurationMs.toStringAsFixed(0)}ms'),
          Text('Points de données totaux: ${label.totalDataPoints}'),
          const SizedBox(height: AppSpacing.lg),
          const Divider(),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Échantillons',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          Expanded(
            child: ListView.builder(
              controller: scrollController,
              itemCount: label.samples.length,
              itemBuilder: (context, index) {
                final sample = label.samples[index];
                return Card(
                  margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: AppColors.secondary.withValues(alpha: 0.1),
                      child: Text('${sample.sampleId}'),
                    ),
                    title: Text('Échantillon ${sample.sampleId}'),
                    subtitle: Text(
                      'Durée: ${sample.durationMs}ms • ${sample.pointCount} points',
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  String _formatDateTime(DateTime date) {
    return '${date.day}/${date.month}/${date.year} à '
        '${date.hour}:${date.minute.toString().padLeft(2, '0')}:'
        '${date.second.toString().padLeft(2, '0')}';
  }
}
