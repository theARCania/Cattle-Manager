import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'data/farm_controller.dart';
import 'data/farm_database.dart';
import 'screens/cash_screen.dart';
import 'screens/home_screen.dart';
import 'screens/milk_screen.dart';
import 'screens/more_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const CattleManagerApp());
}

class CattleManagerApp extends StatefulWidget {
  const CattleManagerApp({this.controller, super.key});

  final FarmController? controller;

  @override
  State<CattleManagerApp> createState() => _CattleManagerAppState();
}

class _CattleManagerAppState extends State<CattleManagerApp> {
  FarmController? _farm;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _farm = widget.controller;
    if (_farm == null) _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final farm = await FarmController.initialize(await FarmDatabase.open());
      if (mounted) setState(() => _farm = farm);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    const green = Color(0xFF2E6B3F);
    final farm = _farm;
    return MaterialApp(
      title: 'Krishna Gir Gaushala',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: green, primary: green, surface: const Color(0xFFF6F8F4)),
        scaffoldBackgroundColor: const Color(0xFFF6F8F4),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFF6F8F4),
          surfaceTintColor: Colors.transparent,
          titleTextStyle: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.black),
        ),
        cardTheme: const CardThemeData(
          color: Colors.white,
          surfaceTintColor: Colors.transparent,
          margin: EdgeInsets.zero,
        ),
        inputDecorationTheme: const InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(),
          labelStyle: TextStyle(fontSize: 16),
        ),
      ),
      // The provider must sit above the Navigator (not inside `home`), or every
      // pushed screen — cow card, Add, Cow Wise Entry — can't find it.
      builder: (context, child) => farm == null ? child! : ChangeNotifierProvider.value(value: farm, child: child),
      home: farm != null
          ? const _Shell()
          : _error != null
          ? Scaffold(
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Could not open data:\n$_error', textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      FilledButton(onPressed: _load, child: const Text('Try again')),
                    ],
                  ),
                ),
              ),
            )
          : const Scaffold(body: Center(child: CircularProgressIndicator())),
    );
  }
}

class _Shell extends StatefulWidget {
  const _Shell();

  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  int _tab = 0;

  static const _titles = ['Krishna Gir Gaushala', 'Milk', 'Cash'];

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Row(
        children: [
          if (_tab == 0) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset('assets/images/logo.png', width: 44, height: 44),
            ),
            const SizedBox(width: 10),
          ],
          Flexible(child: Text(_titles[_tab], overflow: TextOverflow.ellipsis)),
        ],
      ),
      actions: [
        if (_tab == 0)
          IconButton(
            tooltip: 'More',
            icon: const Icon(Icons.more_vert, size: 28),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => Scaffold(
                  appBar: AppBar(title: const Text('More')),
                  body: const MoreScreen(),
                ),
              ),
            ),
          ),
      ],
    ),
    body: IndexedStack(index: _tab, children: const [HomeScreen(), MilkScreen(), CashScreen()]),
    bottomNavigationBar: NavigationBar(
      selectedIndex: _tab,
      onDestinationSelected: (i) => setState(() => _tab = i),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
        NavigationDestination(
          icon: Icon(Icons.water_drop_outlined),
          selectedIcon: Icon(Icons.water_drop),
          label: 'Milk',
        ),
        NavigationDestination(
          icon: Icon(Icons.account_balance_wallet_outlined),
          selectedIcon: Icon(Icons.account_balance_wallet),
          label: 'Cash',
        ),
      ],
    ),
  );
}
