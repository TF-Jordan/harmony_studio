/// Panel de connexion WebSocket
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/connection_provider.dart';
import '../widgets/connection_status_indicator.dart';
import '../theme/app_theme.dart';

/// Panel pour la configuration et connexion WebSocket
class ConnectionPanel extends StatefulWidget {
  const ConnectionPanel({super.key});

  @override
  State<ConnectionPanel> createState() => _ConnectionPanelState();
}

class _ConnectionPanelState extends State<ConnectionPanel> {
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
                      'Connexion ESP32',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const Spacer(),
                    ConnectionBadge(status: provider.status),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: _ipController,
                        decoration: const InputDecoration(
                          labelText: 'Adresse IP',
                          hintText: '192.168.1.4',
                          prefixIcon: Icon(Icons.computer),
                        ),
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                            RegExp(r'[\d.]'),
                          ),
                        ],
                        onChanged: provider.setIpAddress,
                        enabled: !provider.isConnected,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      flex: 1,
                      child: TextField(
                        controller: _portController,
                        decoration: const InputDecoration(
                          labelText: 'Port',
                          hintText: '81',
                        ),
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        onChanged: provider.setPort,
                        enabled: !provider.isConnected,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: provider.isConnecting
                            ? null
                            : (provider.isConnected
                                ? provider.disconnect
                                : provider.connect),
                        icon: provider.isConnecting
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Icon(provider.isConnected
                                ? Icons.link_off
                                : Icons.link),
                        label: Text(
                          provider.isConnecting
                              ? 'Connexion...'
                              : (provider.isConnected
                                  ? 'Déconnecter'
                                  : 'Connecter'),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: provider.isConnected
                              ? AppColors.error
                              : AppColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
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
                          size: 16,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            provider.lastError!,
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: AppColors.error,
                                    ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (provider.isConnected) ...[
                  const SizedBox(height: AppSpacing.lg),
                  _buildConnectionInfo(context, provider),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildConnectionInfo(
      BuildContext context, ConnectionProvider provider) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.success.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Messages reçus:', style: theme.textTheme.bodySmall),
              Text(
                '${provider.messageCount}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Latence:', style: theme.textTheme.bodySmall),
              Text(
                provider.latency != null
                    ? '${provider.latency!.inMilliseconds}ms'
                    : '-',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: _getLatencyColor(provider.latency),
                ),
              ),
            ],
          ),
          if (provider.lastMessageTime != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Dernier message:', style: theme.textTheme.bodySmall),
                Text(
                  _formatTime(provider.lastMessageTime!),
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ),
          ],
        ],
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
