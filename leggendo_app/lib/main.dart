import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'canzoni/canzoni.dart';
import 'content_repo.dart';
import 'learn/learn_store.dart';
import 'premium/premium.dart';
import 'screens/home_screen.dart';
import 'screens/library_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/learn_screen.dart';
import 'store.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = AppStore();
  final repo = ContentRepo();
  final premium = PremiumService();
  final learn = LearnStore();
  final canzoni = CanzoniRepo();
  await Future.wait([
    store.load(),
    repo.load(),
    premium.load(),
    learn.load(),
    canzoni.load(),
  ]);
  // chaque mot gardé en lisant rejoint le deck « Le mie parole »
  learn.syncFromAppStore(store);
  store.addListener(() => learn.syncFromAppStore(store));
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: store),
        Provider.value(value: repo),
        ChangeNotifierProvider.value(value: premium),
        ChangeNotifierProvider.value(value: learn),
        ChangeNotifierProvider.value(value: canzoni),
        ProxyProvider<PremiumService, Access>(
          update: (_, p, _) => Access(p.isPremium, repo.texts),
        ),
      ],
      child: const LeggendoApp(),
    ),
  );
}

class LeggendoApp extends StatelessWidget {
  const LeggendoApp({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    return MaterialApp(
      title: 'Leggendo',
      debugShowCheckedModeBanner: false,
      // libellés du système (retour, copier, fermer…) en français
      locale: const Locale('fr'),
      supportedLocales: const [Locale('fr')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: store.themeMode,
      home: store.onboarded ? const Shell() : const OnboardingScreen(),
    );
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final due = context.select<LearnStore, int>((l) => l.counts().$1);
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          HomeScreen(onOpenLibrary: () => setState(() => _tab = 1)),
          const LibraryScreen(),
          const LearnScreen(),
          SettingsScreen(visible: _tab == 3),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) {
          HapticFeedback.selectionClick();
          setState(() => _tab = i);
        },
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.wb_sunny_outlined),
            selectedIcon: Icon(Icons.wb_sunny),
            label: 'Oggi',
          ),
          const NavigationDestination(
            icon: Icon(Icons.auto_stories_outlined),
            selectedIcon: Icon(Icons.auto_stories),
            label: 'Biblioteca',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: due > 0,
              label: Text('$due'),
              child: const Icon(Icons.school_outlined),
            ),
            selectedIcon: const Icon(Icons.school),
            label: 'Impara',
          ),
          const NavigationDestination(
            icon: Icon(Icons.tune_outlined),
            selectedIcon: Icon(Icons.tune),
            label: 'Réglages',
          ),
        ],
      ),
    );
  }
}
