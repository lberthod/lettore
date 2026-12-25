import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leggendo/premium/premium.dart';
import 'package:leggendo/screens/settings_screen.dart';
import 'package:leggendo/store.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'purchase_test.dart' show FakeStore;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final hash = sha256.convert(utf8.encode('ABCD2345')).toString();

  Future<PremiumService> service() async {
    final p = PremiumService(store: FakeStore(), reviewCodeHash: hash);
    await p.load();
    return p;
  }

  test('le bon code débloque et reste mémorisé', () async {
    SharedPreferences.setMockInitialValues({});
    final p = await service();
    for (final bad in ['', ' ', 'ABCD2346', hash]) {
      expect(p.redeemCode(bad), isFalse);
      expect(p.isPremium, isFalse);
    }
    expect(p.redeemCode(' abcd-2345 '), isTrue);
    expect(p.isPremium, isTrue);
    expect((await service()).isPremium, isTrue);
  });

  test('un code vide ou évident ne passe pas en production', () async {
    SharedPreferences.setMockInitialValues({});
    final p = PremiumService(store: FakeStore());
    await p.load();
    for (final bad in ['', 'LEGGENDO', 'ABCD2345']) {
      expect(p.redeemCode(bad), isFalse);
    }
  });

  testWidgets('saisie depuis les réglages', (tester) async {
    tester.view.physicalSize = const Size(1080, 3600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final p = await service();
    final store = AppStore();
    await store.load();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: store),
          ChangeNotifierProvider.value(value: p),
        ],
        child: const MaterialApp(home: Scaffold(body: SettingsScreen())),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Code d\'accès'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'faux');
    await tester.tap(find.text('Valider'));
    await tester.pump();
    expect(find.text('Ce code n\'est pas valable.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'ABCD-2345');
    await tester.tap(find.text('Valider'));
    await tester.pumpAndSettle();
    expect(find.text('Version complète activée'), findsOneWidget);
    expect(find.text('Code d\'accès'), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('absent sur iPhone', (tester) async {
    tester.view.physicalSize = const Size(1080, 3600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final p = await service();
    final store = AppStore();
    await store.load();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: store),
          ChangeNotifierProvider.value(value: p),
        ],
        child: const MaterialApp(home: Scaffold(body: SettingsScreen())),
      ),
    );
    await tester.pump();
    expect(find.text('Confidentialité'), findsOneWidget);
    expect(find.text('Code d\'accès'), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
}
