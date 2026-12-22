/// Сообщения между приложением и мини-игрой: JSON-строки вида
/// `{"v": 1, "type": "...", ...}`.
///
/// Строки, а не объекты: iframe на Web и `JavaScriptChannel` в WebView
/// на iOS передают их одинаково.
library;

import 'dart:convert';

const protocolVersion = 1;

/// Событие от игры.
sealed class GameEvent {
  const GameEvent();

  /// null — сообщение не по протоколу. Игра — недоверенный код: такое
  /// пропускаем, а не роняем приложение.
  static GameEvent? parse(Object? raw) {
    if (raw is! String || raw.length > _maxLength) return null;
    final Object? json;
    try {
      json = jsonDecode(raw);
    } on FormatException {
      return null;
    }
    if (json is! Map || json['v'] != protocolVersion) return null;
    return switch (json['type']) {
      'ready' => const GameReady(),
      'score' => switch (_score(json['score'])) {
        final score? => GameScore(score),
        null => null,
      },
      'gameOver' => switch (_score(json['score'])) {
        final score? => GameOver(score),
        null => null,
      },
      'error' => GameFailed('${json['message'] ?? 'unknown'}'),
      _ => null,
    };
  }

  static const _maxLength = 2048;
  static const _maxScore = 100000;

  static int? _score(Object? v) =>
      v is num && v == v.truncate() && v >= 0 && v <= _maxScore
      ? v.toInt()
      : null;
}

/// Игра загрузилась и ждёт [GameCommand.init].
final class GameReady extends GameEvent {
  const GameReady();
}

final class GameScore extends GameEvent {
  const GameScore(this.score);

  final int score;
}

final class GameOver extends GameEvent {
  const GameOver(this.score);

  final int score;
}

final class GameFailed extends GameEvent {
  const GameFailed(this.message);

  final String message;
}

/// Команда игре.
abstract final class GameCommand {
  /// Начать новую игру. Работает и после [GameOver].
  static String init({required Duration duration}) =>
      _encode('init', {'durationMs': duration.inMilliseconds});

  static final pause = _encode('pause');
  static final resume = _encode('resume');

  static String _encode(
    String type, [
    Map<String, Object?> payload = const {},
  ]) => jsonEncode({'v': protocolVersion, 'type': type, ...payload});
}
