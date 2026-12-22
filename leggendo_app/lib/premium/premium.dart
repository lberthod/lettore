import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models.dart';
import '../store.dart';

/// Identifiant du produit non consommable « Leggendo Premium » (achat unique à
/// vie). À créer avec ce même identifiant dans App Store Connect et la Google
/// Play Console, au palier 9,90 EUR / 9,90 CHF / 9,99 USD selon les pays.
const premiumProductId = 'fr.leggendo.premium';

/// Build personnel ou de test, installé hors store : tout est débloqué.
/// `flutter build apk --dart-define=PREMIUM_UNLOCKED=true`
/// À ne jamais passer pour un build destiné aux stores.
const premiumUnlockedBuild = bool.fromEnvironment('PREMIUM_UNLOCKED');

/// État Premium et achat intégré (StoreKit / Google Play Billing).
///
/// Pas de compte ni de serveur : l'achat est mémorisé localement et
/// « Restaurer » le retrouve via le store sur un nouvel appareil.
class PremiumService extends ChangeNotifier {
  static const _key = 'premium.unlocked';

  late SharedPreferences _p;
  StreamSubscription<List<PurchaseDetails>>? _sub;
  final InAppPurchase _iap = InAppPurchase.instance;

  bool isPremium = false;
  bool storeAvailable = false;
  bool busy = false;
  String? error;
  ProductDetails? product;

  /// Prix localisé fourni par le store (« 9,90 € », « CHF 9.90 »…).
  String get price => product?.price ?? '9,90';

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    isPremium = premiumUnlockedBuild || (_p.getBool(_key) ?? false);
    // le store peut être lent ou absent (simulateur) : sans bloquer le démarrage
    unawaited(_initStore());
  }

  Future<void> _initStore() async {
    try {
      storeAvailable = await _iap.isAvailable();
      if (!storeAvailable) return;
      _sub = _iap.purchaseStream.listen(
        _onPurchases,
        onError: (e) {
          error = '$e';
          busy = false;
          notifyListeners();
        },
      );
      final r = await _iap.queryProductDetails({premiumProductId});
      if (r.productDetails.isNotEmpty) product = r.productDetails.first;
      notifyListeners();
    } catch (e) {
      storeAvailable = false;
    }
  }

  Future<void> buy() async {
    error = null;
    if (product == null) {
      error = 'Achat indisponible pour le moment. Réessayez plus tard.';
      notifyListeners();
      return;
    }
    busy = true;
    notifyListeners();
    try {
      await _iap.buyNonConsumable(
        purchaseParam: PurchaseParam(productDetails: product!),
      );
    } catch (e) {
      busy = false;
      error = '$e';
      notifyListeners();
    }
  }

  Future<void> restore() async {
    error = null;
    busy = true;
    notifyListeners();
    try {
      await _iap.restorePurchases();
    } catch (e) {
      error = '$e';
    }
    // si rien n'est restauré, le flux ne renvoie rien : on libère l'interface
    Future.delayed(const Duration(seconds: 4), () {
      if (busy) {
        busy = false;
        if (!isPremium) error ??= 'Aucun achat à restaurer pour ce compte.';
        notifyListeners();
      }
    });
  }

  Future<void> _onPurchases(List<PurchaseDetails> list) async {
    for (final p in list) {
      if (p.productID != premiumProductId) continue;
      switch (p.status) {
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          _unlock(true);
          busy = false;
        case PurchaseStatus.error:
          error = p.error?.message ?? 'Le paiement n\'a pas abouti.';
          busy = false;
        case PurchaseStatus.canceled:
          busy = false;
        case PurchaseStatus.pending:
          busy = true;
      }
      if (p.pendingCompletePurchase) await _iap.completePurchase(p);
    }
    notifyListeners();
  }

  void _unlock(bool v) {
    isPremium = v;
    _p.setBool(_key, v);
    notifyListeners();
  }

  /// Bascule de test, visible seulement dans les builds de debug.
  void debugToggle() {
    if (kDebugMode) _unlock(!isPremium);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}

/// Ce qui est accessible sans Premium : un aperçu utile, qui donne envie du reste.
class Access {
  static const freeSavedWords = 30;
  static const freeDictionaryLookupsPerDay = 5;
  static const samplesPerLevel = 3;
  static const freeDeckIds = {'essenziali_A1', 'mine'};

  final bool premium;
  final Set<String> _sampleIds;

  Access(this.premium, List<TextMeta> texts) : _sampleIds = _samples(texts);

  /// Tous les textes A1, plus 3 « assaggi » par niveau supérieur (les premiers
  /// de l'index, ordre stable).
  static Set<String> _samples(List<TextMeta> texts) {
    final out = <String>{};
    final count = <String, int>{};
    for (final t in texts) {
      if (t.level == 'A1') {
        out.add(t.id);
      } else if ((count[t.level] ?? 0) < samplesPerLevel) {
        count[t.level] = (count[t.level] ?? 0) + 1;
        out.add(t.id);
      }
    }
    return out;
  }

  bool canReadText(String id) => premium || _sampleIds.contains(id);
  bool isSample(String id) => !premium && _sampleIds.contains(id);

  /// Premier chapitre de chaque Classico offert.
  bool canReadChapter(int chapterIndex) => premium || chapterIndex == 0;

  bool canSaveMoreWords(AppStore s) =>
      premium || s.words.length < freeSavedWords;

  bool canUseDeck(String deckId) => premium || freeDeckIds.contains(deckId);

  /// CantaLingua : les premières chansons sont offertes.
  static const freeSongs = 5;
  bool canPlaySong(int n) => premium || n <= freeSongs;

  /// Voix studio : partout en Premium, sur les textes gratuits sinon.
  bool studioVoiceFor(String docKey) {
    if (premium) return true;
    if (docKey.startsWith('book:')) return docKey.endsWith('/01');
    return _sampleIds.contains(docKey);
  }
}

/// Compteur quotidien des recherches gratuites dans le dictionnaire.
class DailyQuota {
  static Future<bool> consumeDictionaryLookup({required bool premium}) async {
    if (premium) return true;
    final p = await SharedPreferences.getInstance();
    final today = AppStore.dayKey(DateTime.now());
    final key = 'premium.dict.$today';
    final n = p.getInt(key) ?? 0;
    if (n >= Access.freeDictionaryLookupsPerDay) return false;
    await p.setInt(key, n + 1);
    return true;
  }

  static Future<int> dictionaryLookupsLeft() async {
    final p = await SharedPreferences.getInstance();
    final n = p.getInt('premium.dict.${AppStore.dayKey(DateTime.now())}') ?? 0;
    return (Access.freeDictionaryLookupsPerDay - n).clamp(0, 99);
  }
}
