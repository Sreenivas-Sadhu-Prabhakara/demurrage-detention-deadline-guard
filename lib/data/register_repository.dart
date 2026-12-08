import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/register.dart';

/// Reads and writes the whole register to the phone's own storage: one JSON
/// document under one key. An importer's live containers run to dozens, not
/// millions, so a database engine would add parts for no gain.
///
/// There is no server and no sync. Nothing in this class opens a socket.
class RegisterRepository {
  RegisterRepository(SharedPreferences prefs) : _prefs = prefs;

  /// For a phone that would not hand over its storage. The app still counts;
  /// it just cannot keep anything, and says so.
  RegisterRepository.unavailable() : _prefs = null;

  /// Versioned, so a future format change can migrate instead of guessing.
  static const String storageKey = 'ddguard.register.v1';

  final SharedPreferences? _prefs;

  bool get isPersistent => _prefs != null;

  /// A missing or corrupt document opens as an empty register rather than an
  /// error screen.
  Register load() {
    final raw = _prefs?.getString(storageKey);
    if (raw == null || raw.isEmpty) return Register.empty;
    try {
      return Register.fromJson(jsonDecode(raw));
    } on FormatException {
      return Register.empty;
    }
  }

  /// Returns false if the platform refused to store it.
  Future<bool> save(Register register) async {
    final prefs = _prefs;
    if (prefs == null) return false;
    return prefs.setString(storageKey, jsonEncode(register.toJson()));
  }

  Future<bool> clear() async => await _prefs?.remove(storageKey) ?? true;
}
