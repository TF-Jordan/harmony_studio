/// Widget d'indicateur de statut de connexion
library;

import 'package:flutter/material.dart';
import '../services/websocket_service.dart';
import '../theme/app_theme.dart';

/// Indicateur visuel du statut de connexion WebSocket
class ConnectionStatusIndicator extends StatelessWidget {
  final ConnectionStatus status;
  final bool showLabel;
  final double size;

  const ConnectionStatusIndicator({
    super.key,
    required this.status,
    this.showLabel = true,
    this.size = 12,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _getColor(),
            boxShadow: [
              BoxShadow(
                color: _getColor().withValues(alpha: 0.5),
                blurRadius: 4,
                spreadRadius: 1,
              ),
            ],
          ),
        ),
        if (showLabel) ...[
          const SizedBox(width: AppSpacing.sm),
          Text(
            _getLabel(),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: _getColor(),
                  fontWeight: FontWeight.w500,
                ),
          ),
        ],
      ],
    );
  }

  Color _getColor() {
    switch (status) {
      case ConnectionStatus.connected:
        return AppColors.success;
      case ConnectionStatus.connecting:
        return AppColors.warning;
      case ConnectionStatus.error:
        return AppColors.error;
      case ConnectionStatus.disconnected:
        return Colors.grey;
    }
  }

  String _getLabel() {
    switch (status) {
      case ConnectionStatus.connected:
        return 'Connecté';
      case ConnectionStatus.connecting:
        return 'Connexion...';
      case ConnectionStatus.error:
        return 'Erreur';
      case ConnectionStatus.disconnected:
        return 'Déconnecté';
    }
  }
}

/// Badge de connexion avec animation
class ConnectionBadge extends StatefulWidget {
  final ConnectionStatus status;

  const ConnectionBadge({
    super.key,
    required this.status,
  });

  @override
  State<ConnectionBadge> createState() => _ConnectionBadgeState();
}

class _ConnectionBadgeState extends State<ConnectionBadge>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 1000),
      vsync: this,
    );
    _animation = Tween<double>(begin: 0.5, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );

    if (widget.status == ConnectionStatus.connecting) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(ConnectionBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.status == ConnectionStatus.connecting) {
      _controller.repeat(reverse: true);
    } else {
      _controller.stop();
      _controller.value = 1.0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) {
        return Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: _getColor().withValues(alpha: 0.1 * _animation.value),
            borderRadius: BorderRadius.circular(AppRadius.full),
            border: Border.all(
              color: _getColor().withValues(alpha: 0.5),
            ),
          ),
          child: ConnectionStatusIndicator(
            status: widget.status,
            showLabel: true,
            size: 8,
          ),
        );
      },
    );
  }

  Color _getColor() {
    switch (widget.status) {
      case ConnectionStatus.connected:
        return AppColors.success;
      case ConnectionStatus.connecting:
        return AppColors.warning;
      case ConnectionStatus.error:
        return AppColors.error;
      case ConnectionStatus.disconnected:
        return Colors.grey;
    }
  }
}
