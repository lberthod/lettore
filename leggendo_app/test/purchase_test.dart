import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:leggendo/premium/premium.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeStore implements InAppPurchase {
  final flow = StreamController<List<PurchaseDetails>>.broadcast();
  bool online = true;
  bool buyStarts = true;
  int restores = 0;
  List<PurchaseDetails> owned = [];
  final completed = <PurchaseDetails>[];

  @override
  Stream<List<PurchaseDetails>> get purchaseStream => flow.stream;
  @override
  Future<bool> isAvailable() async => online;
  @override
  Future<ProductDetailsResponse> queryProductDetails(Set<String> ids) async =>
      ProductDetailsResponse(
        productDetails: [
          ProductDetails(
            id: premiumProductId,
            title: '',
            description: '',
            price: '4,99 €',
            rawPrice: 4.99,
            currencyCode: 'EUR',
          ),
        ],
        notFoundIDs: const [],
      );
  @override
  Future<bool> buyNonConsumable({required PurchaseParam purchaseParam}) async =>
      buyStarts;
  @override
  Future<void> restorePurchases({String? applicationUserName}) async {
    restores++;
    flow.add(owned);
  }

  @override
  Future<void> completePurchase(PurchaseDetails purchase) async =>
      completed.add(purchase);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

PurchaseDetails details(PurchaseStatus s, {String id = premiumProductId}) =>
    PurchaseDetails(
      productID: id,
      status: s,
      transactionDate: null,
      verificationData: PurchaseVerificationData(
        localVerificationData: '',
        serverVerificationData: '',
        source: 'test',
      ),
    );

/// Achat Google Play tel que le renvoie une restauration.
PurchaseDetails google(PurchaseStateWrapper state) =>
    GooglePlayPurchaseDetails.fromPurchase(
      PurchaseWrapper(
        orderId: 'o',
        packageName: 'p',
        purchaseTime: 0,
        purchaseToken: 't',
        signature: 's',
        products: const [premiumProductId],
        isAutoRenewing: false,
        originalJson: '{}',
        isAcknowledged: false,
        purchaseState: state,
      ),
    ).first..status = PurchaseStatus.restored;

Future<void> settle() => Future.delayed(const Duration(milliseconds: 20));

void main() {
  late FakeStore store;
  late PremiumService prem;

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    store = FakeStore();
    prem = PremiumService(store: store);
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    prem.dispose();
  });

  test('achat réussi : débloqué et validé auprès du store', () async {
    await prem.load();
    await settle();
    expect(prem.price, '4,99 €');
    await prem.buy();
    expect(prem.busy, isTrue);
    store.flow.add([
      details(PurchaseStatus.purchased)..pendingCompletePurchase = true,
    ]);
    await settle();
    expect(prem.isPremium, isTrue);
    expect(prem.busy, isFalse);
    expect(store.completed, hasLength(1));
  });

  for (final s in [PurchaseStatus.canceled, PurchaseStatus.error]) {
    test('Android, ${s.name} sans identifiant : la page se libère', () async {
      await prem.load();
      await settle();
      await prem.buy();
      store.flow.add([details(s, id: '')]);
      await settle();
      expect(prem.busy, isFalse);
      expect(prem.isPremium, isFalse);
      expect(prem.error, s == PurchaseStatus.error ? isNotNull : isNull);
    });
  }

  test('lancement hors ligne, réseau revenu : achat possible', () async {
    store.online = false;
    await prem.load();
    await settle();
    await prem.buy();
    expect(prem.error, isNotNull);
    expect(prem.busy, isFalse);
    store.online = true;
    await prem.connect();
    expect(prem.product, isNotNull);
    await prem.buy();
    expect(prem.error, isNull);
    store.flow.add([details(PurchaseStatus.purchased)]);
    await settle();
    expect(prem.isPremium, isTrue);
  });

  test('le paiement ne démarre pas : la page se libère', () async {
    store.buyStarts = false;
    await prem.load();
    await settle();
    await prem.buy();
    expect(prem.busy, isFalse);
    expect(prem.error, isNotNull);
  });

  test('Android : achat payé app fermée retrouvé au lancement', () async {
    store.owned = [google(PurchaseStateWrapper.purchased)];
    await prem.load();
    await settle();
    expect(store.restores, 1);
    expect(prem.isPremium, isTrue);
  });

  test('achat en attente de paiement : ni débloqué ni validé', () async {
    store.owned = [google(PurchaseStateWrapper.pending)];
    await prem.load();
    await settle();
    await prem.restore();
    await settle();
    expect(prem.isPremium, isFalse);
    expect(prem.busy, isFalse);
    expect(prem.notice, isNotNull);
    expect(store.completed, isEmpty);
  });

  test('restauration sans achat : message clair, tout de suite', () async {
    await prem.load();
    await settle();
    await prem.restore();
    await settle();
    expect(prem.busy, isFalse);
    expect(prem.error, contains('Aucun achat'));
  });

  test('iOS : pas de restauration automatique au lancement', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await prem.load();
    await settle();
    expect(store.restores, 0);
  });
}
