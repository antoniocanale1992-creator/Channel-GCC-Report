import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/deck_model.dart';
import '../models/location_model.dart';
import '../models/tournament_report.dart';
import 'sync_service.dart';

/// Servizio per la memorizzazione locale e sincronizzazione cloud automatica
/// di report tornei, mazzi e location tramite SharedPreferences + Cloud Firestore
class StorageService {
  static const String _storageKey = 'pokemon_gcc_tournament_reports';
  static const String _storageKeyDecks = 'pokemon_gcc_decks';
  static const String _storageKeyLocations = 'pokemon_gcc_locations';
  static StorageService? _instance;

  StorageService._();

  static StorageService get instance {
    _instance ??= StorageService._();
    return _instance!;
  }

  /// Recupera tutti i report salvati, ordinati dal più recente al meno recente
  Future<List<TournamentReport>> getReports() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final List<String>? rawList = prefs.getStringList(_storageKey);

      if (rawList == null || rawList.isEmpty) {
        return [];
      }

      final reports = rawList.map((itemStr) {
        final Map<String, dynamic> jsonMap = jsonDecode(itemStr);
        return TournamentReport.fromJson(jsonMap);
      }).toList();

      // Ordina per data evento (più recenti prima)
      reports.sort((a, b) => b.eventDate.compareTo(a.eventDate));
      return reports;
    } catch (e) {
      return [];
    }
  }

  /// Salva o aggiorna un report in locale e sincronizza automaticamente su Firestore
  Future<bool> saveReport(TournamentReport report) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final List<TournamentReport> currentReports = await getReports();

      currentReports.removeWhere((r) => r.id == report.id);
      currentReports.insert(0, report);

      final List<String> encodedList = currentReports
          .map((r) => jsonEncode(r.toJson()))
          .toList();

      final ok = await prefs.setStringList(_storageKey, encodedList);
      if (ok) {
        SyncService.instance.pushReport(report);
        SyncService.instance.notifyDataChanged();
      }
      return ok;
    } catch (e) {
      return false;
    }
  }

  /// Elimina un report dato il suo ID (locale + Firestore)
  Future<bool> deleteReport(String id) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final List<TournamentReport> currentReports = await getReports();

      currentReports.removeWhere((r) => r.id == id);

      final List<String> encodedList = currentReports
          .map((r) => jsonEncode(r.toJson()))
          .toList();

      final ok = await prefs.setStringList(_storageKey, encodedList);
      if (ok) {
        SyncService.instance.deleteRemoteReport(id);
        SyncService.instance.notifyDataChanged();
      }
      return ok;
    } catch (e) {
      return false;
    }
  }

  /// Aggiorna solo la cache locale dei report (usato dai listener real-time Firestore)
  Future<void> replaceAllReportsLocalOnly(List<TournamentReport> reports) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final sorted = List<TournamentReport>.from(reports)
        ..sort((a, b) => b.eventDate.compareTo(a.eventDate));
      final encodedList = sorted.map((r) => jsonEncode(r.toJson())).toList();
      await prefs.setStringList(_storageKey, encodedList);
    } catch (_) {}
  }

  /// Cancella tutti i dati salvati in locale
  Future<bool> clearAll() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_storageKey);
      await prefs.remove(_storageKeyDecks);
      await prefs.remove(_storageKeyLocations);
      SyncService.instance.notifyDataChanged();
      return true;
    } catch (e) {
      return false;
    }
  }

  // ==================== GESTIONE MAZZI ====================

  /// Recupera tutti i mazzi salvati dall'utente
  Future<List<DeckModel>> getDecks() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final List<String>? rawList = prefs.getStringList(_storageKeyDecks);

      if (rawList == null || rawList.isEmpty) {
        return [];
      }

      final decks = rawList.map((itemStr) {
        final Map<String, dynamic> jsonMap = jsonDecode(itemStr);
        return DeckModel.fromJson(jsonMap);
      }).toList();

      decks.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return decks;
    } catch (e) {
      return [];
    }
  }

  /// Salva o aggiorna un mazzo (locale + Firestore)
  Future<bool> saveDeck(DeckModel deck) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final List<DeckModel> currentDecks = await getDecks();

      currentDecks.removeWhere((d) => d.id == deck.id);
      currentDecks.insert(0, deck);

      final List<String> encodedList = currentDecks
          .map((d) => jsonEncode(d.toJson()))
          .toList();

      final ok = await prefs.setStringList(_storageKeyDecks, encodedList);
      if (ok) {
        SyncService.instance.pushDeck(deck);
        SyncService.instance.notifyDataChanged();
      }
      return ok;
    } catch (e) {
      return false;
    }
  }

  /// Elimina un mazzo dato il suo ID (locale + Firestore)
  Future<bool> deleteDeck(String id) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final List<DeckModel> currentDecks = await getDecks();

      currentDecks.removeWhere((d) => d.id == id);

      final List<String> encodedList = currentDecks
          .map((d) => jsonEncode(d.toJson()))
          .toList();

      final ok = await prefs.setStringList(_storageKeyDecks, encodedList);
      if (ok) {
        SyncService.instance.deleteRemoteDeck(id);
        SyncService.instance.notifyDataChanged();
      }
      return ok;
    } catch (e) {
      return false;
    }
  }

  /// Aggiorna solo la cache locale dei mazzi (usato dai listener real-time Firestore)
  Future<void> replaceAllDecksLocalOnly(List<DeckModel> decks) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final sorted = List<DeckModel>.from(decks)
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      final encodedList = sorted.map((d) => jsonEncode(d.toJson())).toList();
      await prefs.setStringList(_storageKeyDecks, encodedList);
    } catch (_) {}
  }

  // ==================== GESTIONE LOCATION ====================

  /// Recupera tutte le location salvate dall'utente
  Future<List<LocationModel>> getLocations() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final List<String>? rawList = prefs.getStringList(_storageKeyLocations);

      if (rawList == null || rawList.isEmpty) {
        return [];
      }

      final locations = rawList.map((itemStr) {
        final Map<String, dynamic> jsonMap = jsonDecode(itemStr);
        return LocationModel.fromJson(jsonMap);
      }).toList();

      locations.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      return locations;
    } catch (e) {
      return [];
    }
  }

  /// Salva o aggiorna una location (locale + Firestore)
  Future<bool> saveLocation(LocationModel location) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final List<LocationModel> currentLocations = await getLocations();

      currentLocations.removeWhere((l) => l.id == location.id);
      currentLocations.insert(0, location);

      final List<String> encodedList = currentLocations
          .map((l) => jsonEncode(l.toJson()))
          .toList();

      final ok = await prefs.setStringList(_storageKeyLocations, encodedList);
      if (ok) {
        SyncService.instance.pushLocation(location);
        SyncService.instance.notifyDataChanged();
      }
      return ok;
    } catch (e) {
      return false;
    }
  }

  /// Elimina una location dato il suo ID (locale + Firestore)
  Future<bool> deleteLocation(String id) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final List<LocationModel> currentLocations = await getLocations();

      currentLocations.removeWhere((l) => l.id == id);

      final List<String> encodedList = currentLocations
          .map((l) => jsonEncode(l.toJson()))
          .toList();

      final ok = await prefs.setStringList(_storageKeyLocations, encodedList);
      if (ok) {
        SyncService.instance.deleteRemoteLocation(id);
        SyncService.instance.notifyDataChanged();
      }
      return ok;
    } catch (e) {
      return false;
    }
  }

  /// Aggiorna solo la cache locale delle location (usato dai listener real-time Firestore)
  Future<void> replaceAllLocationsLocalOnly(List<LocationModel> locations) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final sorted = List<LocationModel>.from(locations)
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      final encodedList = sorted.map((l) => jsonEncode(l.toJson())).toList();
      await prefs.setStringList(_storageKeyLocations, encodedList);
    } catch (_) {}
  }
}
