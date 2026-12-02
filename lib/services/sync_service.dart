import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import '../models/deck_model.dart';
import '../models/location_model.dart';
import '../models/tournament_report.dart';
import 'auth_service.dart';
import 'storage_service.dart';
import 'theme_controller.dart';

enum SyncStatus { idle, syncing, success, error }

/// Servizio per la sincronizzazione cloud automatica e in tempo reale con Firebase Cloud Firestore
class SyncService {
  static SyncService? _instance;
  SyncService._();
  static SyncService get instance => _instance ??= SyncService._();

  final ValueNotifier<SyncStatus> statusNotifier = ValueNotifier<SyncStatus>(SyncStatus.idle);
  final ValueNotifier<DateTime?> lastSyncNotifier = ValueNotifier<DateTime?>(null);
  final ValueNotifier<int> dataVersionNotifier = ValueNotifier<int>(0);
  String lastSyncMessage = '';

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _torneiSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _mazziSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _locationsSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _userProfileSub;
  String? _activeRealtimeUid;
  bool _persistenceConfigured = false;

  SyncStatus get status => statusNotifier.value;

  void notifyDataChanged() {
    dataVersionNotifier.value = dataVersionNotifier.value + 1;
  }

  /// Abilita la persistenza offline su Cloud Firestore (Web & Mobile)
  Future<void> enableOfflinePersistence() async {
    if (_persistenceConfigured) return;
    try {
      if (Firebase.apps.isEmpty) return;
      FirebaseFirestore.instance.settings = const Settings(
        persistenceEnabled: true,
        cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
      );
      _persistenceConfigured = true;
    } catch (e) {
      debugPrint('Firestore persistence config: $e');
    }
  }

  bool get _canUseFirestore {
    try {
      if (Firebase.apps.isEmpty) return false;
      final uid = AuthService.instance.currentUid;
      return uid != null && uid.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  String? get _resolvedUid {
    final uid = AuthService.instance.currentUid;
    if (uid != null && uid.isNotEmpty) return uid;
    return null;
  }

  /// Sanitizza l'identificativo utente per il path Firestore (fallback legacy)
  String _getFirestoreUserId(String email) {
    return email.trim().toLowerCase().replaceAll('.', '_').replaceAll('@', '_at_');
  }

  /// Avvia i listener real-time su users/{uid}/tornei, mazzi e locations
  Future<void> startRealtimeSync(String uid) async {
    if (uid.isEmpty || _activeRealtimeUid == uid) return;

    try {
      if (Firebase.apps.isEmpty) return;
    } catch (_) {
      return;
    }

    await stopRealtimeSync();
    _activeRealtimeUid = uid;
    await enableOfflinePersistence();

    // Sync iniziale per allineare eventuali dati offline creati prima del login
    await syncNow();

    try {
      final userDocRef = FirebaseFirestore.instance.collection('users').doc(uid);

      _userProfileSub = userDocRef.snapshots().listen(
        (doc) async {
          final data = doc.data();
          if (data != null && data['themeId'] is String) {
            await ThemeController.instance.applyRemoteTheme(data['themeId'] as String);
          }
        },
        onError: (e) => debugPrint('Realtime user profile listener error: $e'),
      );

      _torneiSub = userDocRef.collection('tornei').snapshots().listen(
        (snap) async {
          final items = <TournamentReport>[];
          for (final doc in snap.docs) {
            try {
              items.add(TournamentReport.fromJson(doc.data()));
            } catch (_) {}
          }
          await StorageService.instance.replaceAllReportsLocalOnly(items);
          lastSyncNotifier.value = DateTime.now();
          notifyDataChanged();
        },
        onError: (e) => debugPrint('Realtime tornei listener error: $e'),
      );

      _mazziSub = userDocRef.collection('mazzi').snapshots().listen(
        (snap) async {
          final items = <DeckModel>[];
          for (final doc in snap.docs) {
            try {
              items.add(DeckModel.fromJson(doc.data()));
            } catch (_) {}
          }
          await StorageService.instance.replaceAllDecksLocalOnly(items);
          lastSyncNotifier.value = DateTime.now();
          notifyDataChanged();
        },
        onError: (e) => debugPrint('Realtime mazzi listener error: $e'),
      );

      _locationsSub = userDocRef.collection('locations').snapshots().listen(
        (snap) async {
          final items = <LocationModel>[];
          for (final doc in snap.docs) {
            try {
              items.add(LocationModel.fromJson(doc.data()));
            } catch (_) {}
          }
          await StorageService.instance.replaceAllLocationsLocalOnly(items);
          lastSyncNotifier.value = DateTime.now();
          notifyDataChanged();
        },
        onError: (e) => debugPrint('Realtime locations listener error: $e'),
      );
    } catch (e) {
      debugPrint('Start realtime sync error: $e');
    }
  }

  /// Ferma i listener real-time (es. su logout)
  Future<void> stopRealtimeSync() async {
    _activeRealtimeUid = null;
    await _torneiSub?.cancel();
    await _mazziSub?.cancel();
    await _locationsSub?.cancel();
    await _userProfileSub?.cancel();
    _torneiSub = null;
    _mazziSub = null;
    _locationsSub = null;
    _userProfileSub = null;
  }

  /// Push automatico non bloccante (offline-tolerant) per un singolo torneo
  void pushReport(TournamentReport report) {
    if (!_canUseFirestore) return;
    final uid = _resolvedUid;
    if (uid == null) return;

    statusNotifier.value = SyncStatus.syncing;
    FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('tornei')
        .doc(report.id)
        .set(report.toJson(), SetOptions(merge: true))
        .then((_) => _markAutoSyncSuccess())
        .catchError((e) => _markAutoSyncError('pushReport', e));
  }

  void deleteRemoteReport(String reportId) {
    if (!_canUseFirestore) return;
    final uid = _resolvedUid;
    if (uid == null) return;

    FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('tornei')
        .doc(reportId)
        .delete()
        .then((_) => _markAutoSyncSuccess())
        .catchError((e) => _markAutoSyncError('deleteReport', e));
  }

  /// Push automatico non bloccante per un singolo mazzo (incluse miniature iconUrls)
  void pushDeck(DeckModel deck) {
    if (!_canUseFirestore) return;
    final uid = _resolvedUid;
    if (uid == null) return;

    statusNotifier.value = SyncStatus.syncing;
    FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('mazzi')
        .doc(deck.id)
        .set(deck.toJson(), SetOptions(merge: true))
        .then((_) => _markAutoSyncSuccess())
        .catchError((e) => _markAutoSyncError('pushDeck', e));
  }

  void deleteRemoteDeck(String deckId) {
    if (!_canUseFirestore) return;
    final uid = _resolvedUid;
    if (uid == null) return;

    FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('mazzi')
        .doc(deckId)
        .delete()
        .then((_) => _markAutoSyncSuccess())
        .catchError((e) => _markAutoSyncError('deleteDeck', e));
  }

  /// Push automatico non bloccante per una location
  void pushLocation(LocationModel location) {
    if (!_canUseFirestore) return;
    final uid = _resolvedUid;
    if (uid == null) return;

    statusNotifier.value = SyncStatus.syncing;
    FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('locations')
        .doc(location.id)
        .set(location.toJson(), SetOptions(merge: true))
        .then((_) => _markAutoSyncSuccess())
        .catchError((e) => _markAutoSyncError('pushLocation', e));
  }

  void deleteRemoteLocation(String locationId) {
    if (!_canUseFirestore) return;
    final uid = _resolvedUid;
    if (uid == null) return;

    FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('locations')
        .doc(locationId)
        .delete()
        .then((_) => _markAutoSyncSuccess())
        .catchError((e) => _markAutoSyncError('deleteLocation', e));
  }

  void _markAutoSyncSuccess() {
    final now = DateTime.now();
    lastSyncNotifier.value = now;
    statusNotifier.value = SyncStatus.success;
    AuthService.instance.updateLastSync(now);
    Future.delayed(const Duration(seconds: 2), () {
      if (statusNotifier.value != SyncStatus.syncing) {
        statusNotifier.value = SyncStatus.idle;
      }
    });
  }

  void _markAutoSyncError(String op, Object e) {
    debugPrint('Firestore $op error: $e');
    statusNotifier.value = SyncStatus.error;
  }

  /// Esegue la sincronizzazione bi-direzionale con Cloud Firestore
  /// 1. Push dei dati locali non presenti o aggiornati nel cloud
  /// 2. Pull dei dati salvati nel cloud e ripristino in locale (cross-device)
  Future<bool> syncNow() async {
    final user = AuthService.instance.currentUser;
    if (user == null) {
      statusNotifier.value = SyncStatus.idle;
      return false;
    }

    try {
      statusNotifier.value = SyncStatus.syncing;
      final storage = StorageService.instance;
      final localReports = await storage.getReports();
      final localDecks = await storage.getDecks();
      final localLocations = await storage.getLocations();

      final uid = AuthService.instance.currentUid;
      final userId = (uid != null && uid.isNotEmpty)
          ? uid
          : _getFirestoreUserId(user.email.isNotEmpty ? user.email : user.id);
      int pushedCount = 0;
      int pulledCount = 0;

      try {
        final firestore = FirebaseFirestore.instance;
        final userDocRef = firestore.collection('users').doc(userId);

        final torneiColl = userDocRef.collection('tornei');
        for (final report in localReports) {
          await torneiColl.doc(report.id).set(report.toJson(), SetOptions(merge: true));
          pushedCount++;
        }

        final mazziColl = userDocRef.collection('mazzi');
        for (final deck in localDecks) {
          await mazziColl.doc(deck.id).set(deck.toJson(), SetOptions(merge: true));
          pushedCount++;
        }

        final sediColl = userDocRef.collection('locations');
        for (final loc in localLocations) {
          await sediColl.doc(loc.id).set(loc.toJson(), SetOptions(merge: true));
          pushedCount++;
        }

        final remoteReportsSnap = await torneiColl.get();
        final localReportIds = localReports.map((r) => r.id).toSet();
        final mergedReports = List<TournamentReport>.from(localReports);
        for (final doc in remoteReportsSnap.docs) {
          if (!localReportIds.contains(doc.id)) {
            try {
              mergedReports.add(TournamentReport.fromJson(doc.data()));
              pulledCount++;
            } catch (_) {}
          }
        }
        if (pulledCount > 0) {
          await storage.replaceAllReportsLocalOnly(mergedReports);
        }

        final remoteDecksSnap = await mazziColl.get();
        final localDeckIds = localDecks.map((d) => d.id).toSet();
        final mergedDecks = List<DeckModel>.from(localDecks);
        int pulledDecks = 0;
        for (final doc in remoteDecksSnap.docs) {
          if (!localDeckIds.contains(doc.id)) {
            try {
              mergedDecks.add(DeckModel.fromJson(doc.data()));
              pulledDecks++;
            } catch (_) {}
          }
        }
        if (pulledDecks > 0) {
          await storage.replaceAllDecksLocalOnly(mergedDecks);
          pulledCount += pulledDecks;
        }

        final remoteLocationsSnap = await sediColl.get();
        final localLocationIds = localLocations.map((l) => l.id).toSet();
        final mergedLocations = List<LocationModel>.from(localLocations);
        int pulledLocs = 0;
        for (final doc in remoteLocationsSnap.docs) {
          if (!localLocationIds.contains(doc.id)) {
            try {
              mergedLocations.add(LocationModel.fromJson(doc.data()));
              pulledLocs++;
            } catch (_) {}
          }
        }
        if (pulledLocs > 0) {
          await storage.replaceAllLocationsLocalOnly(mergedLocations);
          pulledCount += pulledLocs;
        }

        await userDocRef.set({
          'displayName': user.displayName,
          'email': user.email,
          'provider': user.provider,
          'updatedAt': FieldValue.serverTimestamp(),
          'torneiCount': mergedReports.length,
          'mazziCount': mergedDecks.length,
          'locationsCount': mergedLocations.length,
        }, SetOptions(merge: true));

        lastSyncMessage = 'Sincronizzazione completata ($pushedCount elementi sincronizzati, $pulledCount scaricati)';
        notifyDataChanged();
      } catch (firestoreError) {
        debugPrint('Firestore sync error: $firestoreError');
        if (firestoreError is FirebaseException) {
          if (firestoreError.code == 'permission-denied') {
            lastSyncMessage = 'Permesso negato su Firestore. Controlla le Regole (Rules) nella console Firebase.';
          } else if (firestoreError.code == 'unavailable') {
            lastSyncMessage = 'Server Firebase non raggiungibile. Modalità offline attiva.';
          } else {
            lastSyncMessage = 'Errore Firestore (${firestoreError.code}). Verifica configurazione console.';
          }
        } else {
          lastSyncMessage = 'Dati salvati in locale. Modalità offline attiva.';
        }
      }

      final now = DateTime.now();
      lastSyncNotifier.value = now;
      await AuthService.instance.updateLastSync(now);

      statusNotifier.value = SyncStatus.success;
      return true;
    } catch (e) {
      debugPrint('Sync error: $e');
      statusNotifier.value = SyncStatus.error;
      lastSyncMessage = 'Errore durante la sincronizzazione';
      return false;
    } finally {
      Future.delayed(const Duration(seconds: 2), () {
        if (statusNotifier.value != SyncStatus.syncing) {
          statusNotifier.value = SyncStatus.idle;
        }
      });
    }
  }
}
