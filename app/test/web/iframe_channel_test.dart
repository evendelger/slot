@TestOn('browser')
library;

import 'dart:js_interop';

import 'package:flutter_test/flutter_test.dart';
import 'package:slot/minigame/embedded_game_web.dart';
import 'package:web/web.dart' as web;

/// Настоящий iframe в Chrome: `flutter test --platform chrome test/web`.
void main() {
  late web.HTMLIFrameElement iframe;
  late IframeChannel channel;
  late List<Object?> received;

  setUp(() {
    iframe = web.HTMLIFrameElement();
    web.document.body!.append(iframe);
    channel = IframeChannel(iframe);
    received = [];
    channel.messages.listen(received.add);
  });

  tearDown(() {
    channel.dispose();
    iframe.remove();
  });

  void post(JSAny? data, web.Window? source) => web.window.dispatchEvent(
    web.MessageEvent(
      'message',
      web.MessageEventInit(data: data, source: source),
    ),
  );

  test('принимает сообщения только от своего iframe', () async {
    final other = web.HTMLIFrameElement();
    web.document.body!.append(other);

    post('own'.toJS, iframe.contentWindow);
    post('page'.toJS, web.window);
    post('other'.toJS, other.contentWindow);
    post('nobody'.toJS, null);
    await pumpEventQueue();

    expect(received, ['own']);
    other.remove();
  });

  test('не строка приходит как null', () async {
    post(42.toJS, iframe.contentWindow);
    await pumpEventQueue();
    expect(received, [null]);
  });

  test('после dispose не слушает', () async {
    channel.dispose();
    post('late'.toJS, iframe.contentWindow);
    await pumpEventQueue();
    expect(received, isEmpty);
  });
}
