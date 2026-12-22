import 'dart:async';

import 'package:flutter/foundation.dart';

import 'protocol.dart';

/// Связь с игрой. Реализация отвечает за то, что [messages] — только
/// от самой игры, а не от чужого окна.
abstract interface class GameChannel {
  Stream<Object?> get messages;

  void send(String message);

  void dispose();
}

enum MinigamePhase { loading, playing, finished, failed }

@immutable
final class MinigameState {
  const MinigameState(this.phase, {this.score = 0, this.error});

  final MinigamePhase phase;
  final int score;

  /// Причина для [MinigamePhase.failed].
  final String? error;
}

/// Сценарий мини-игры: `ready` → `init` → `score`… → `gameOver`.
///
/// Очки остаются здесь и на баланс не влияют: игра работает на клиенте,
/// и результат легко подделать.
class MinigameSession extends ValueNotifier<MinigameState> {
  MinigameSession(
    this._channel, {
    this.duration = const Duration(seconds: 30),
    Duration readyTimeout = const Duration(seconds: 15),
  }) : super(const MinigameState(MinigamePhase.loading)) {
    _messages = _channel.messages.listen(_onMessage);
    _timeout = Timer(readyTimeout, () => _fail('игра не ответила'));
  }

  final GameChannel _channel;
  final Duration duration;
  late final StreamSubscription<Object?> _messages;
  late final Timer _timeout;

  /// Ещё раз, без перезагрузки игры.
  void restart() {
    if (value.phase == MinigamePhase.finished) _start();
  }

  void pause() {
    if (value.phase == MinigamePhase.playing) _channel.send(GameCommand.pause);
  }

  void resume() {
    if (value.phase == MinigamePhase.playing) _channel.send(GameCommand.resume);
  }

  @override
  void dispose() {
    _timeout.cancel();
    unawaited(_messages.cancel());
    _channel.dispose();
    super.dispose();
  }

  void _start() {
    value = const MinigameState(MinigamePhase.playing);
    _channel.send(GameCommand.init(duration: duration));
  }

  void _onMessage(Object? raw) {
    final playing = value.phase == MinigamePhase.playing;
    switch (GameEvent.parse(raw)) {
      case GameReady() when value.phase == MinigamePhase.loading:
        _timeout.cancel();
        _start();
      case GameScore(:final score) when playing:
        value = MinigameState(MinigamePhase.playing, score: score);
      case GameOver(:final score) when playing:
        value = MinigameState(MinigamePhase.finished, score: score);
      case GameFailed(:final message):
        _fail(message);
      default:
        // Не по протоколу или не вовремя.
        debugPrint('minigame: message ignored in ${value.phase.name}');
    }
  }

  void _fail(String error) {
    _timeout.cancel();
    debugPrint('minigame failed: $error');
    value = MinigameState(MinigamePhase.failed, error: error);
  }
}
