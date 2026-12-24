import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models.dart';
import '../store.dart';

/// Identifiant du produit non consommable « Leggendo Premium » (achat unique à
/// vie). À créer avec ce même identifiant dans App Store Connect et la Google
/// Play Console, à 5 CHF (ou le palier le plus proche dans chaque pays).
const premiumProductId = 'fr.leggendo.premium';

/// Build personnel ou de test, installé hors store : tout est débloqué.
/// `flutter build apk --dart-define=PREMIUM_UNLOCKED=true`
/// À ne jamais passer pour un build destiné aux stores.
const premiumUnlockedBuild = bool.fromEnvironment('PREMIUM_UNLOCKED');

/// Empreinte SHA-256 du code remis aux examinateurs de Google Play, qui
/// doivent voir la version complète sans acheter. Le code lui-même n'est pas
/// dans le dépôt (public).
const _reviewCodeHash =
    'e11c73deb8d04ae95c44c32db0430df636ed86e25bc8a4a61dce97ff0f7f1630';

/// État Premium et achat intégré (StoreKit / Google Play Billing).
///
/// Pas de compte ni de serveur : l'achat est mémorisé localement et
/// « Restaurer » le retrouve via le store sur un nouvel appareil.
class PremiumService extends ChangeNotifier {
  static const _key = 'premium.unlocked';

  /// [store] : remplaçable dans les tests.
  PremiumService({this.store, this.reviewCodeHash = _reviewCodeHash});

  final InAppPurchase? store;
  final String reviewCodeHash;
  late final InAppPurchase _iap = store ?? InAppPurchase.instance;
  late SharedPreferences _p;
  StreamSubscription<List<PurchaseDetails>>? _sub;
  Timer? _restoreTimer;
  Future<void>? _connecting;
  bool _restoring = false;
  bool _disposed = false;

  bool isPremium = false;
  bool storeAvailable = false;
  bool busy = false;
  String? error;

  /// Information sans gravité (paiement en attente de validation…).
  String? notice;
  ProductDetails? product;

  /// Prix localisé fourni par le store (« 4,99 € », « CHF 5.00 »…) ;
  /// indicatif tant que le store n'a pas répondu.
  String get price => product?.price ?? 'env. 5 CHF';

  static const _unavailable =
      'Le store est injoignable. Vérifiez votre connexion, puis réessayez.';
  static const _waiting =
      'Paiement en attente de validation. La version complète se '
      'débloquera toute seule dès qu\'il sera confirmé.';

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    isPremium = premiumUnlockedBuild || (_p.getBool(_key) ?? false);
    // le store peut être lent ou absent (simulateur) : sans bloquer le démarrage
    unawaited(_start());
  }

  Future<void> _start() async {
    await connect();
    // Android : un achat validé app fermée (paiement différé) n'est livré que
    // si on le redemande. Sur iOS, StoreKit le livre seul dans le flux, et une
    // restauration pourrait demander le mot de passe.
    if (storeAvailable &&
        !isPremium &&
        defaultTargetPlatform == TargetPlatform.android) {
      try {
        await _iap.restorePurchases();
      } catch (_) {}
    }
  }

  /// Relie l'app au store et charge le prix. Peut être rappelé sans risque :
  /// ne refait que ce qui manque (lancement hors ligne, réseau revenu).
  Future<void> connect() =>
      _connecting ??= _connect().whenComplete(() => _connecting = null);

  Future<void> _connect() async {
    await null; // jamais de notification pendant la construction d'un écran
    try {
      _sub ??= _iap.purchaseStream.listen(
        _onPurchases,
        onError: (Object e) => _fail('Le paiement n\'a pas abouti.'),
      );
      if (storeAvailable && product != null) return;
      const limit = Duration(seconds: 10);
      storeAvailable = await _iap.isAvailable().timeout(limit);
      if (storeAvailable) {
        final r = await _iap
            .queryProductDetails({premiumProductId})
            .timeout(limit);
        if (r.productDetails.isNotEmpty) product = r.productDetails.first;
      }
    } catch (_) {
      storeAvailable = false;
    }
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _begin() {
    error = null;
    notice = null;
    busy = true;
    _notify();
  }

  void _fail(String message) {
    error = message;
    _idle();
  }

  void _idle() {
    busy = false;
    _restoring = false;
    _restoreTimer?.cancel();
    _notify();
  }

  Future<void> buy() async {
    if (busy) return;
    _begin();
    await connect();
    final p = product;
    if (p == null) return _fail(_unavailable);
    try {
      final started = await _iap.buyNonConsumable(
        purchaseParam: PurchaseParam(productDetails: p),
      );
      if (!started) _fail('Le paiement n\'a pas pu démarrer. Réessayez.');
    } catch (_) {
      _fail('Le paiement n\'a pas pu démarrer. Réessayez.');
    }
  }

  Future<void> restore() async {
    if (busy) return;
    _begin();
    await connect();
    if (!storeAvailable) return _fail(_unavailable);
    _restoring = true;
    // si rien n'est restauré, le flux peut ne rien renvoyer
    _restoreTimer?.cancel();
    _restoreTimer = Timer(const Duration(seconds: 8), _nothingRestored);
    try {
      await _iap.restorePurchases();
    } catch (_) {
      _fail('La restauration n\'a pas abouti. Réessayez.');
    }
  }

  void _nothingRestored() {
    if (!_restoring) return;
    if (isPremium || notice != null) return _idle();
    _fail('Aucun achat à restaurer pour ce compte.');
  }

  /// Android marque « restauré » tout achat retrouvé, même non encore payé.
  bool _awaitsPayment(PurchaseDetails p) =>
      p is GooglePlayPurchaseDetails &&
      p.billingClientPurchase.purchaseState != PurchaseStateWrapper.purchased;

  Future<void> _onPurchases(List<PurchaseDetails> list) async {
    if (list.isEmpty) {
      _nothingRestored();
      return;
    }
    for (final p in list) {
      // Annulation ou échec : Google Play ne donne pas l'identifiant du
      // produit, donc à traiter avant de filtrer.
      if (p.status == PurchaseStatus.canceled) {
        _idle();
      } else if (p.status == PurchaseStatus.error) {
        if ('${p.error?.message}'.contains('itemAlreadyOwned')) {
          busy = false;
          unawaited(restore());
        } else {
          _fail('Le paiement n\'a pas abouti.');
        }
      } else if (p.productID != premiumProductId) {
        if (p.productID.isEmpty) _idle();
        continue;
      } else if (_awaitsPayment(p)) {
        notice = _waiting;
        _idle();
        continue; // surtout ne pas valider un achat non payé
      } else if (p.status == PurchaseStatus.pending) {
        busy = true;
        _notify();
      } else {
        notice = null;
        error = null;
        _unlock(true);
        _idle();
      }
      if (p.pendingCompletePurchase) {
        try {
          await _iap.completePurchase(p);
        } catch (_) {} // le store le représentera au prochain lancement
      }
    }
  }

  void _unlock(bool v) {
    isPremium = v;
    _p.setBool(_key, v);
    _notify();
  }

  /// Débloque la version complète si [code] est le bon (casse, espaces et
  /// tirets indifférents).
  bool redeemCode(String code) {
    final clean = code.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
    if (sha256.convert(utf8.encode(clean)).toString() != reviewCodeHash) {
      return false;
    }
    error = null;
    notice = null;
    _unlock(true);
    return true;
  }

  /// Bascule de test, visible seulement dans les builds de debug.
  void debugToggle() {
    if (kDebugMode) _unlock(!isPremium);
  }

  @override
  void dispose() {
    _disposed = true;
    _restoreTimer?.cancel();
    _sub?.cancel();
    super.dispose();
  }
}

/// Ce qui est accessible sans Premium : un aperçu utile, qui donne envie du reste.
class Access {
  static const freeSavedWords = 100;
  static const freeDictionaryLookupsPerDay = 15;
  static const samplesPerLevel = 10;
  static const freeChapters = 2;
  static const freeDeckIds = {
    'primi_passi',
    'essenziali_A1',
    'tema_viaggi',
    'tema_cucina',
    'mine',
  };

  final bool premium;
  final Set<String> _sampleIds;

  Access(this.premium, List<TextMeta> texts) : _sampleIds = _samples(texts);

  /// Tous les textes A1, plus [samplesPerLevel] « assaggi » par niveau supérieur (les premiers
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

  /// Les premiers chapitres de chaque Classico sont offerts.
  bool canReadChapter(int chapterIndex) =>
      premium || chapterIndex < freeChapters;

  bool canSaveMoreWords(AppStore s) =>
      premium || s.words.length < freeSavedWords;

  bool canUseDeck(String deckId) => premium || freeDeckIds.contains(deckId);

  /// CantaLingua : les premières chansons sont offertes.
  static const freeSongs = 8;
  bool canPlaySong(int n) => premium || n <= freeSongs;

  /// Voix studio : partout en Premium, sur les textes gratuits sinon.
  bool studioVoiceFor(String docKey) {
    if (premium) return true;
    if (docKey.startsWith('book:')) {
      return [
        for (var i = 1; i <= freeChapters; i++) '/${'$i'.padLeft(2, '0')}',
      ].any(docKey.endsWith);
    }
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
