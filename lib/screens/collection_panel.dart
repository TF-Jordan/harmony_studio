/// Panel de collecte et annotation des échantillons
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/providers.dart';
import '../widgets/record_button.dart';
import '../theme/app_theme.dart';

/// Panel de contrôle pour la collecte d'échantillons
class CollectionPanel extends StatefulWidget {
  const CollectionPanel({super.key});

  @override
  State<CollectionPanel> createState() => _CollectionPanelState();
}

class _CollectionPanelState extends State<CollectionPanel> {
  late TextEditingController _labelController;
  final FocusNode _labelFocusNode = FocusNode();
  List<String> _suggestions = [];

  @override
  void initState() {
    super.initState();
    _labelController = TextEditingController();
    _labelController.addListener(_onLabelChanged);
  }

  @override
  void dispose() {
    _labelController.removeListener(_onLabelChanged);
    _labelController.dispose();
    _labelFocusNode.dispose();
    super.dispose();
  }

  void _onLabelChanged() {
    final collection = context.read<CollectionProvider>();
    collection.setCurrentLabel(_labelController.text);
    _loadSuggestions(_labelController.text);
  }

  Future<void> _loadSuggestions(String prefix) async {
    final db = context.read<DatabaseProvider>();
    final suggestions = await db.getLabelSuggestions(prefix);
    if (mounted) {
      setState(() {
        _suggestions = suggestions;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer2<CollectionProvider, ConnectionProvider>(
      builder: (context, collection, connection, child) {
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(context),
                const SizedBox(height: AppSpacing.lg),
                _buildSampleConfig(context, collection),
                const SizedBox(height: AppSpacing.xl),
                _buildRecordingSection(context, collection, connection),
                const SizedBox(height: AppSpacing.xl),
                _buildAnnotationSection(context, collection),
                const SizedBox(height: AppSpacing.lg),
                _buildActionButtons(context, collection),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Row(
      children: [
        const Icon(Icons.gesture, size: 20),
        const SizedBox(width: AppSpacing.sm),
        Text(
          'Collecte de données',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
      ],
    );
  }

  Widget _buildSampleConfig(BuildContext context, CollectionProvider collection) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Configuration',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Text(
              'Nombre d\'échantillons:',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Slider(
                value: collection.targetSampleCount.toDouble(),
                min: 1,
                max: 20,
                divisions: 19,
                label: '${collection.targetSampleCount}',
                onChanged: collection.state == CollectionState.idle
                    ? (value) => collection.setTargetSampleCount(value.toInt())
                    : null,
              ),
            ),
            Container(
              width: 40,
              alignment: Alignment.center,
              child: Text(
                '${collection.targetSampleCount}',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildRecordingSection(
    BuildContext context,
    CollectionProvider collection,
    ConnectionProvider connection,
  ) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Indicateur de progression
            SampleProgressIndicator(
              current: collection.collectedSampleCount,
              total: collection.targetSampleCount,
            ),
            const SizedBox(width: AppSpacing.xl),
            // Bouton d'enregistrement
            Column(
              children: [
                RecordButton(
                  isRecording: collection.isRecording,
                  enabled: connection.isConnected && !collection.isComplete,
                  onPressed: () => collection.toggleRecording(),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  _getStateLabel(collection.state),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: _getStateColor(collection.state),
                        fontWeight: FontWeight.w500,
                      ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        // Timeline des échantillons
        SampleTimeline(
          totalSamples: collection.targetSampleCount,
          completedSamples: collection.collectedSampleCount,
          currentSample: collection.isRecording ? collection.currentSampleIndex : null,
        ),
        if (collection.isRecording) ...[
          const SizedBox(height: AppSpacing.md),
          _buildRecordingInfo(context, collection),
        ],
      ],
    );
  }

  Widget _buildRecordingInfo(BuildContext context, CollectionProvider collection) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          Column(
            children: [
              Text(
                'Points capturés',
                style: Theme.of(context).textTheme.labelSmall,
              ),
              Text(
                '${collection.currentPointCount}',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
            ],
          ),
          Column(
            children: [
              Text(
                'Durée',
                style: Theme.of(context).textTheme.labelSmall,
              ),
              StreamBuilder(
                stream: Stream.periodic(const Duration(milliseconds: 100)),
                builder: (context, snapshot) {
                  final durationMs = collection.currentRecordingDurationMs;
                  return Text(
                    '${(durationMs / 1000).toStringAsFixed(1)}s',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAnnotationSection(BuildContext context, CollectionProvider collection) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Annotation',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: AppSpacing.md),
        Autocomplete<String>(
          optionsBuilder: (textEditingValue) {
            if (textEditingValue.text.isEmpty) {
              return _suggestions.take(5);
            }
            return _suggestions.where(
              (s) => s.toLowerCase().contains(textEditingValue.text.toLowerCase()),
            );
          },
          onSelected: (selection) {
            _labelController.text = selection;
          },
          fieldViewBuilder: (context, controller, focusNode, onSubmitted) {
            // Synchroniser les contrôleurs
            if (controller.text != _labelController.text) {
              controller.text = _labelController.text;
            }
            return TextField(
              controller: _labelController,
              focusNode: focusNode,
              decoration: InputDecoration(
                labelText: 'Label du geste',
                hintText: 'Ex: A, Bonjour, Merci...',
                prefixIcon: const Icon(Icons.label_outline),
                suffixIcon: _labelController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _labelController.clear();
                        },
                      )
                    : null,
              ),
              onSubmitted: (_) => onSubmitted(),
              textInputAction: TextInputAction.done,
            );
          },
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Checkbox(
              value: collection.continueWithSameLabel,
              onChanged: (value) =>
                  collection.setContinueWithSameLabel(value ?? false),
            ),
            Expanded(
              child: GestureDetector(
                onTap: () => collection.setContinueWithSameLabel(
                    !collection.continueWithSameLabel),
                child: Text(
                  'Continuer avec le même label',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildActionButtons(BuildContext context, CollectionProvider collection) {
    final canSave = collection.canSave && _labelController.text.isNotEmpty;

    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: collection.collectedSampleCount > 0
                ? () => _showResetDialog(context, collection)
                : null,
            icon: const Icon(Icons.refresh),
            label: const Text(''),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          flex: 2,
          child: ElevatedButton.icon(
            onPressed: canSave ? () => _saveLabel(context, collection) : null,
            icon: const Icon(Icons.save),
            label: Text(
              collection.isComplete
                  ? 'Enregistrer le set'
                  : 'Save (${collection.collectedSampleCount}/${collection.targetSampleCount})',
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: collection.isComplete
                  ? AppColors.success
                  : AppColors.primary,
            ),
          ),
        ),
      ],
    );
  }

  String _getStateLabel(CollectionState state) {
    switch (state) {
      case CollectionState.idle:
        return 'En attente';
      case CollectionState.recording:
        return 'Enregistrement...';
      case CollectionState.paused:
        return 'Échantillon capturé';
      case CollectionState.complete:
        return 'Collection terminée';
    }
  }

  Color _getStateColor(CollectionState state) {
    switch (state) {
      case CollectionState.idle:
        return Colors.grey;
      case CollectionState.recording:
        return AppColors.error;
      case CollectionState.paused:
        return AppColors.warning;
      case CollectionState.complete:
        return AppColors.success;
    }
  }

  Future<void> _saveLabel(BuildContext context, CollectionProvider collection) async {
    final label = _labelController.text.trim();
    if (label.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Veuillez saisir un label'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    final gestureLabel = collection.createGestureLabel(label);
    final db = context.read<DatabaseProvider>();

    final success = await db.saveGestureLabel(gestureLabel);

    if (mounted) {
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Label "$label" enregistré avec ${gestureLabel.sampleCount} échantillons'),
            backgroundColor: AppColors.success,
          ),
        );

        collection.reset();
        if (!collection.continueWithSameLabel) {
          _labelController.clear();
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(db.lastError ?? 'Erreur lors de l\'enregistrement'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  Future<void> _showResetDialog(
      BuildContext context, CollectionProvider collection) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Réinitialiser la collecte?'),
        content: Text(
          'Vous avez ${collection.collectedSampleCount} échantillon(s) non sauvegardé(s). '
          'Cette action supprimera tous les échantillons en cours.',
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
            child: const Text('Réinitialiser'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      collection.reset();
      if (!collection.continueWithSameLabel) {
        _labelController.clear();
      }
    }
  }
}
