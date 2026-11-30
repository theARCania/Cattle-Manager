import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'data/farm_controller.dart';
import 'data/farm_database.dart';
import 'models/cattle.dart';
import 'screens/animal_profile_screen.dart';
import 'screens/data_management_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/herd_screen.dart';
import 'screens/workflow_screens.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const CattleManagerApp());
}

class CattleManagerApp extends StatelessWidget {
  const CattleManagerApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Cattle Manager',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF245B43),
        primary: const Color(0xFF245B43),
        secondary: const Color(0xFFC17A33),
        surface: const Color(0xFFF7F8F5),
      ),
      scaffoldBackgroundColor: const Color(0xFFF7F8F5),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFFF7F8F5),
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
    ),
    home: const _BootstrapScreen(),
  );
}

class _BootstrapScreen extends StatefulWidget {
  const _BootstrapScreen();

  @override
  State<_BootstrapScreen> createState() => _BootstrapScreenState();
}

class _BootstrapScreenState extends State<_BootstrapScreen> {
  late Future<FarmController> _controller;

  @override
  void initState() {
    super.initState();
    _controller = _load();
  }

  Future<FarmController> _load() async =>
      FarmController.initialize(await FarmDatabase.open());

  @override
  Widget build(BuildContext context) => FutureBuilder<FarmController>(
    future: _controller,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.error_outline, size: 44),
                  const SizedBox(height: 12),
                  const Text(
                    'Could not open the local cattle database.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Text(snapshot.error.toString(), textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => setState(() => _controller = _load()),
                    child: const Text('Try again'),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      if (!snapshot.hasData) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      return ChangeNotifierProvider.value(
        value: snapshot.data!,
        child: const _HomeScreen(),
      );
    },
  );
}

class _HomeScreen extends StatefulWidget {
  const _HomeScreen();

  @override
  State<_HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<_HomeScreen> {
  int _selectedIndex = 0;
  String _initialHerdFilter = 'All';

  static const _titles = [
    'Farm overview',
    'Herd directory',
    'Farm records',
    'Data & backup',
  ];

  void _openHerd(String filter) {
    setState(() {
      _initialHerdFilter = filter;
      _selectedIndex = 1;
    });
  }

  void _openAnimal(Cattle animal) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AnimalProfileScreen(animal: animal),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      DashboardScreen(onOpenHerd: _openHerd, onOpenAnimal: _openAnimal),
      HerdScreen(initialFilter: _initialHerdFilter, onOpenAnimal: _openAnimal),
      const RecordsScreen(),
      const DataManagementScreen(),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _titles[_selectedIndex],
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: context.read<FarmController>().refresh,
            icon: const Icon(Icons.refresh),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: IndexedStack(index: _selectedIndex, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) {
          setState(() {
            _selectedIndex = index;
            if (index == 1) _initialHerdFilter = 'All';
          });
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.space_dashboard_outlined),
            selectedIcon: Icon(Icons.space_dashboard),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.pets_outlined),
            selectedIcon: Icon(Icons.pets),
            label: 'Herd',
          ),
          NavigationDestination(
            icon: Icon(Icons.event_note_outlined),
            selectedIcon: Icon(Icons.event_note),
            label: 'Records',
          ),
          NavigationDestination(
            icon: Icon(Icons.storage_outlined),
            selectedIcon: Icon(Icons.storage),
            label: 'Data',
          ),
        ],
      ),
    );
  }
}
