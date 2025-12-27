import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/providers.dart';
import '../theme/app_theme.dart';
import '../widgets/connection_status_indicator.dart';
import 'visualization_panel.dart';
import 'collection_panel.dart';
import 'dashboard_screen.dart';
import 'settings_panel.dart';

/// Écran principal avec layout responsive et 4 onglets
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
  late TabController _tabController;
  int _currentIndex = 0;

  // Focus node pour les raccourcis clavier
  final FocusNode _keyboardFocusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        setState(() {
          _currentIndex = _tabController.index;
        });
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _keyboardFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return KeyboardListener(
      focusNode: _keyboardFocusNode,
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: Scaffold(
        appBar: _buildAppBar(context),
        body: _buildBody(context),
        bottomNavigationBar: MediaQuery.of(context).size.width <= 600
            ? _buildBottomNav(context)
            : null,
      ),
    );
  }

  AppBar _buildAppBar(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    final connectionProvider = context.watch<ConnectionProvider>();

    return AppBar(
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Status de connexion À GAUCHE du nom
          ConnectionBadge(status: connectionProvider.status),
          const SizedBox(width: AppSpacing.md),
          const Icon(
            Icons.sign_language,
            color: AppColors.primary,
          ),
          const SizedBox(width: AppSpacing.sm),
          const Text('GestureLabel'),
        ],
      ),
      actions: [
        IconButton(
          icon: Icon(
            themeProvider.isDarkMode ? Icons.light_mode : Icons.dark_mode,
          ),
          onPressed: themeProvider.toggleTheme,
          tooltip: 'Changer de thème',
        ),
        IconButton(
          icon: const Icon(Icons.help_outline),
          onPressed: () => _showHelpDialog(context),
          tooltip: 'Aide',
        ),
      ],
      bottom: MediaQuery.of(context).size.width > 600
          ? TabBar(
        controller: _tabController,
        tabs: const [
          Tab(icon: Icon(Icons.edit), text: 'Collecte'),
          Tab(icon: Icon(Icons.show_chart), text: 'Visualisation'),
          Tab(icon: Icon(Icons.dashboard), text: 'Dashboard'),
          Tab(icon: Icon(Icons.settings), text: 'Paramètres'),
        ],
      )
          : null,
    );
  }

  Widget _buildBottomNav(BuildContext context) {
    return NavigationBar(
      selectedIndex: _currentIndex,
      onDestinationSelected: (index) {
        setState(() {
          _currentIndex = index;
        });
        _tabController.animateTo(index);
      },
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.edit_outlined),
          selectedIcon: Icon(Icons.edit),
          label: 'Collecte',
        ),
        NavigationDestination(
          icon: Icon(Icons.show_chart_outlined),
          selectedIcon: Icon(Icons.show_chart),
          label: 'Visualisation',
        ),
        NavigationDestination(
          icon: Icon(Icons.dashboard_outlined),
          selectedIcon: Icon(Icons.dashboard),
          label: 'Dashboard',
        ),
        NavigationDestination(
          icon: Icon(Icons.settings_outlined),
          selectedIcon: Icon(Icons.settings),
          label: 'Paramètres',
        ),
      ],
    );
  }

  Widget _buildBody(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width > 600;

    if (isWide) {
      // Version desktop avec TabBarView
      return TabBarView(
        controller: _tabController,
        children: const [
          CollectionPanel(),
          VisualizationPanel(),
          DashboardScreen(),
          SettingsPanel(),
        ],
      );
    } else {
      // Version mobile avec IndexedStack
      return IndexedStack(
        index: _currentIndex,
        children: const [
          CollectionPanel(),
          VisualizationPanel(),
          DashboardScreen(),
          SettingsPanel(),
        ],
      );
    }
  }

  void _handleKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return;

    final collection = context.read<CollectionProvider>();
    final connection = context.read<ConnectionProvider>();

    // Espace = Play/Pause (uniquement dans l'onglet Collecte)
    if (event.logicalKey == LogicalKeyboardKey.space && _currentIndex == 0) {
      if (connection.isConnected && !collection.isComplete) {
        collection.toggleRecording();
      }
    }
  }

  void _showHelpDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.help_outline, color: AppColors.primary),
            SizedBox(width: AppSpacing.sm),
            Text('Aide'),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildHelpSection(
                'Navigation',
                'L\'application comporte 4 onglets :\n'
                    '• Collecte : Enregistrer des gestes\n'
                    '• Visualisation : Voir les données en temps réel\n'
                    '• Dashboard : Gérer et exporter les données\n'
                    '• Paramètres : Configurer la connexion ESP32',
              ),
              const SizedBox(height: AppSpacing.lg),
              _buildHelpSection(
                'Connexion',
                'Dans l\'onglet Paramètres, entrez l\'adresse IP '
                    'et le port de votre ESP32, puis cliquez sur "Connecter".',
              ),
              const SizedBox(height: AppSpacing.lg),
              _buildHelpSection(
                'Collecte de données',
                '1. Configurez le nombre d\'échantillons\n'
                    '2. Cliquez Play pour commencer\n'
                    '3. Effectuez le geste\n'
                    '4. Cliquez Pause pour terminer\n'
                    '5. Répétez puis annotez et enregistrez',
              ),
              const SizedBox(height: AppSpacing.lg),
              _buildHelpSection(
                'Raccourcis clavier',
                '• Espace : Play/Pause (dans l\'onglet Collecte)',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  Widget _buildHelpSection(String title, String content) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            color: AppColors.primary,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(content),
      ],
    );
  }
}
