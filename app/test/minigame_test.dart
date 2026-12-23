import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:slot/minigame/minigame_session.dart';
import 'package:slot/minigame/protocol.dart';

String msg(String type, [Map<String, Object?> payload = const {}]) =>
    jsonEncode({'v': 1, 'type': type, ...payload});

class FakeChannel implements GameChannel {
  final incoming = StreamController<Object?>(sync: true);
  final sent = <Map<String, Object?>>[];
  var disposed = false;

  @override
  Stream<Object?> get messages => incoming.stream;

  @override
  void send(String message) =>
      sent.add((jsonDecode(message) as Map).cast<String, Object?>());

  @override
  void dispose() => disposed = true;
}

void main() {
  group('GameEvent.parse', () {
    test('события протокола', () {
      expect(GameEvent.parse(msg('ready')), isA<GameReady>());
      expect(
        GameEvent.parse(msg('score', {'score': 7})),
        isA<GameScore>().having((e) => e.score, 'score', 7),
      );
      expect(
        GameEvent.parse(msg('gameOver', {'score': 7.0})),
        isA<GameOver>().having((e) => e.score, 'score', 7),
      );
      expect(
        GameEvent.parse(msg('error', {'message': 'boom'})),
        isA<GameFailed>().having((e) => e.message, 'message', 'boom'),
      );
    });

    final invalid = <String, Object?>{
      'не строка': {'v': 1, 'type': 'ready'},
      'null': null,
      'не JSON': '{',
      'не объект': '[1]',
      'другая версия': '{"v":2,"type":"ready"}',
      'без версии': '{"type":"ready"}',
      'неизвестный тип': msg('credit', {'amount': 1000}),
      'очки не число': msg('score', {'score': '7'}),
      'дробные очки': msg('score', {'score': 1.5}),
      'отрицательные очки': msg('score', {'score': -1}),
      'слишком много очков': msg('gameOver', {'score': 1e9}),
      'слишком длинное': msg('error', {'message': 'x' * 5000}),
    };
    for (final MapEntry(key: name, value: raw) in invalid.entries) {
      test('пропускает: $name', () => expect(GameEvent.parse(raw), isNull));
    }
  });

  group('MinigameSession', () {
    late FakeChannel channel;
    late MinigameSession session;

    setUp(() {
      channel = FakeChannel();
      session = MinigameSession(channel);
    });

    test('ready → init → очки → итог → ещё раз', () {
      expect(session.value.phase, MinigamePhase.loading);

      channel.incoming.add(msg('ready'));
      expect(session.value.phase, MinigamePhase.playing);
      expect(channel.sent, [
        {'v': 1, 'type': 'init', 'durationMs': 30000},
      ]);

      channel.incoming.add(msg('score', {'score': 3}));
      expect(session.value.score, 3);
      channel.incoming.add(msg('gameOver', {'score': 4}));
      expect(session.value.phase, MinigamePhase.finished);
      expect(session.value.score, 4);

      session.restart();
      expect(session.value.phase, MinigamePhase.playing);
      expect(session.value.score, 0);
      expect(channel.sent.last['type'], 'init');
      session.dispose();
    });

    test('сообщения не вовремя не меняют состояние', () {
      channel.incoming.add(msg('gameOver', {'score': 99}));
      expect(session.value.phase, MinigamePhase.loading);

      channel.incoming
        ..add(msg('ready'))
        ..add(msg('gameOver', {'score': 1}))
        ..add(msg('score', {'score': 99}))
        ..add(msg('ready'));
      expect(session.value.phase, MinigamePhase.finished);
      expect(session.value.score, 1);
      session.dispose();
    });

    test('пауза и продолжение — только во время игры', () {
      session.pause();
      expect(channel.sent, isEmpty);
      channel.incoming.add(msg('ready'));
      session
        ..pause()
        ..resume();
      expect(channel.sent.map((m) => m['type']), ['init', 'pause', 'resume']);
      session.dispose();
    });

    test('ошибка игры', () {
      channel.incoming.add(msg('error', {'message': 'boom'}));
      expect(session.value.phase, MinigamePhase.failed);
      expect(session.value.error, 'boom');
      session.dispose();
      expect(channel.disposed, isTrue);
    });

    test('игра не ответила за отведённое время', () {
      session.dispose();
      fakeAsync((time) {
        final s = MinigameSession(FakeChannel());
        time.elapse(const Duration(seconds: 14));
        expect(s.value.phase, MinigamePhase.loading);
        time.elapse(const Duration(seconds: 2));
        expect(s.value.phase, MinigamePhase.failed);
        s.dispose();
      });
    });
  });
}
