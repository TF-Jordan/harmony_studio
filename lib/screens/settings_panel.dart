import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/connection_provider.dart';
import '../theme/app_theme.dart';

/// Panel pour la configuration de la connexion WebSocket
class SettingsPanel extends StatefulWidget {
  const SettingsPanel({super.key});

  @override
  State<SettingsPanel> createState() => _SettingsPanelState();
}

class _SettingsPanelState extends State<SettingsPanel> {
  late TextEditingController _ipController;
  late TextEditingController _portController;

  @override
  void initState() {
    super.initState();
    final provider = context.read<ConnectionProvider>();
    _ipController = TextEditingController(text: provider.ipAddress);
    _portController = TextEditingController(text: provider.port);
  }

  @override
  void dispose() {
    _ipController.dispose();
    _portController.dispose();
    super.dispose();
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
              _buildHeader(context),
              const SizedBox(height: AppSpacing.xl),
              _buildConnectionSettings(context, provider),
              const SizedBox(height: AppSpacing.xl),
              _buildConnectionInfo(context, provider),
              const SizedBox(height: AppSpacing.xl),
              _buildAboutSection(context),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.settings, size: 28, color: AppColors.primary),
            const SizedBox(width: AppSpacing.md),
            Text(
              'Paramètres',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Configuration de la connexion ESP32',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Colors.grey,
          ),
        ),
      ],
    );
  }

  Widget _buildConnectionSettings(
      BuildContext context, ConnectionProvider provider) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.wifi, size: 20),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  'Configuration WebSocket',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),

            // Adresse IP
            TextField(
              controller: _ipController,
              decoration: const InputDecoration(
                labelText: 'Adresse IP de l\'ESP32',
                hintText: '192.168.4.1',
                prefixIcon: Icon(Icons.computer),
                helperText: 'Adresse IP du serveur WebSocket',
              ),
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[\d.]')),
              ],
              onChanged: provider.setIpAddress,
              enabled: !provider.isConnected,
            ),
            const SizedBox(height: AppSpacing.lg),

            // Port
            TextField(
              controller: _portController,
              decoration: const InputDecoration(
                labelText: 'Port',
                hintText: '81',
                prefixIcon: Icon(Icons.numbers),
                helperText: 'Port du serveur WebSocket (généralement 81)',
              ),
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
              ],
              onChanged: provider.setPort,
              enabled: !provider.isConnected,
            ),
            const SizedBox(height: AppSpacing.xl),

            // Bouton de connexion
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: provider.isConnecting
                    ? null
                    : (provider.isConnected
                    ? provider.disconnect
                    : provider.connect),
                icon: provider.isConnecting
                    ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
                    : Icon(
                  provider.isConnected ? Icons.link_off : Icons.link,
                ),
                label: Text(
                  provider.isConnecting
                      ? 'Connexion en cours...'
                      : (provider.isConnected
                      ? 'Déconnecter'
                      : 'Connecter'),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: provider.isConnected
                      ? AppColors.error
                      : AppColors.primary,
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
                ),
              ),
            ),

            // Erreur de connexion
            if (provider.lastError != null) ...[
              const SizedBox(height: AppSpacing.md),
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(
                    color: AppColors.error.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.error_outline,
                      color: AppColors.error,
                      size: 20,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        provider.lastError!,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.error,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildConnectionInfo(
      BuildContext context, ConnectionProvider provider) {
    if (!provider.isConnected) return const SizedBox.shrink();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.info_outline, size: 20),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  'Informations de connexion',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            _buildInfoRow(
              context,
              'Messages reçus',
              '${provider.messageCount}',
              Icons.message,
            ),
            const Divider(),
            _buildInfoRow(
              context,
              'Latence',
              provider.latency != null
                  ? '${provider.latency!.inMilliseconds}ms'
                  : '-',
              Icons.speed,
              valueColor: _getLatencyColor(provider.latency),
            ),
            if (provider.lastMessageTime != null) ...[
              const Divider(),
              _buildInfoRow(
                context,
                'Dernier message',
                _formatTime(provider.lastMessageTime!),
                Icons.access_time,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(
      BuildContext context,
      String label,
      String value,
      IconData icon, {
        Color? valueColor,
      }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        children: [
          Icon(icon, size: 18, color: Colors.grey),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          Text(
            value,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAboutSection(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.info, size: 20),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  'À propos',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'GestureLabel',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Application de collecte et annotation de données gestuelles',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Colors.grey,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            const Divider(),
            const SizedBox(height: AppSpacing.md),
            _buildInfoRow(context, 'Version', '1.0.0', Icons.app_registration),
            _buildInfoRow(
                context, 'ESP32 Protocol', 'Binaire différentiel', Icons.code),
          ],
        ),
      ),
    );
  }

  Color _getLatencyColor(Duration? latency) {
    if (latency == null) return Colors.grey;
    if (latency.inMilliseconds < 50) return AppColors.success;
    if (latency.inMilliseconds < 100) return AppColors.warning;
    return AppColors.error;
  }

  String _formatTime(DateTime time) {
    return '${time.hour.toString().padLeft(2, '0')}:'
        '${time.minute.toString().padLeft(2, '0')}:'
        '${time.second.toString().padLeft(2, '0')}';
  }
}