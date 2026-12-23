import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// Спин, отправленный на сервер, но ещё не показанный игроку.
final class PendingSpin {
  const PendingSpin({required this.id, required this.bet});

  final String id;
  final int bet;

  Map<String, Object?> toJson() => {'id': id, 'bet': bet};

  static PendingSpin? tryParse(String? raw) {
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw) as Map<String, Object?>;
      return PendingSpin(
        id: json['id']! as String,
        bet: (json['bet']! as num).toInt(),
      );
    } on Object {
      return null; // битая запись не должна ломать запуск
    }
  }
}

/// То, что переживает перезапуск: id игрока и незавершённый спин.
abstract interface class LocalStore {
  /// `X-Client-Id`: создаётся при первом запуске.
  String get clientId;

  PendingSpin? get pendingSpin;

  Future<void> savePendingSpin(PendingSpin spin);

  Future<void> clearPendingSpin();
}

/// shared_preferences: на iOS — NSUserDefaults, на Web — localStorage.
final class PrefsLocalStore implements LocalStore {
  PrefsLocalStore._(this._prefs, this.clientId);

  static const _clientIdKey = 'client_id';
  static const _pendingKey = 'pending_spin';

  static Future<PrefsLocalStore> open() async {
    final prefs = await SharedPreferencesWithCache.create(
      cacheOptions: const SharedPreferencesWithCacheOptions(
        allowList: {_clientIdKey, _pendingKey},
      ),
    );
    var clientId = prefs.getString(_clientIdKey);
    if (clientId == null) {
      clientId = const Uuid().v4();
      await prefs.setString(_clientIdKey, clientId);
    }
    return PrefsLocalStore._(prefs, clientId);
  }

  final SharedPreferencesWithCache _prefs;

  @override
  final String clientId;

  @override
  PendingSpin? get pendingSpin =>
      PendingSpin.tryParse(_prefs.getString(_pendingKey));

  @override
  Future<void> savePendingSpin(PendingSpin spin) =>
      _prefs.setString(_pendingKey, jsonEncode(spin.toJson()));

  @override
  Future<void> clearPendingSpin() => _prefs.remove(_pendingKey);
}
