import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import 'minigame_session.dart';

const bool minigameSupported = true;

/// Игра в iframe с `sandbox="allow-scripts"`: без `allow-same-origin` у неё
/// нет доступа к странице, localStorage и cookie приложения, даже когда
/// файлы лежат на том же домене.
final class EmbeddedGame {
  EmbeddedGame(String url) {
    _iframe
      ..setAttribute('sandbox', 'allow-scripts')
      ..setAttribute('referrerpolicy', 'no-referrer')
      ..title = 'Мини-игра'
      ..src = url;
    _iframe.style
      ..border = 'none'
      ..width = '100%'
      ..height = '100%';
  }

  final _iframe = web.HTMLIFrameElement();

  late final GameChannel channel = IframeChannel(_iframe);

  /// Один экземпляр: повторная вставка iframe в DOM перезагрузила бы игру.
  late final Widget view = HtmlElementView.fromTagName(
    tagName: 'div',
    onElementCreated: (element) => (element as web.HTMLElement).append(_iframe),
  );

  /// Получает ли игра касания. Когда поверх неё кнопки Flutter — нет:
  /// iframe забрал бы нажатия себе.
  set interactive(bool value) =>
      _iframe.style.pointerEvents = value ? 'auto' : 'none';
}

/// postMessage в обе стороны.
final class IframeChannel implements GameChannel {
  IframeChannel(this._iframe) {
    web.window.addEventListener('message', _listener);
  }

  final web.HTMLIFrameElement _iframe;
  final _messages = StreamController<Object?>();
  late final JSFunction _listener = _onMessage.toJS;

  @override
  Stream<Object?> get messages => _messages.stream;

  @override
  void send(String message) {
    // '*': у страницы в sandbox origin — "null", указать его нельзя.
    // Секретов в сообщениях нет.
    _iframe.contentWindow?.postMessage(message.toJS, '*'.toJS);
  }

  @override
  void dispose() {
    web.window.removeEventListener('message', _listener);
    unawaited(_messages.close());
  }

  void _onMessage(web.MessageEvent event) {
    // Написать в это окно может любая страница, а origin у sandbox всегда
    // "null". Поэтому сверяем само окно-отправитель.
    final source = event.source as JSAny?;
    final game = _iframe.contentWindow as JSAny?;
    if (source == null || !source.strictEquals(game).toDart) return;
    final data = event.data;
    _messages.add(data.isA<JSString>() ? (data as JSString).toDart : null);
  }
}
