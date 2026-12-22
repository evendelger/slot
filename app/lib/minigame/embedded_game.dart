/// Игра, встроенная в приложение: виджет и канал связи с ней.
/// Пока только Web. На iOS тот же протокол пойдёт через WebView.
library;

export 'embedded_game_stub.dart'
    if (dart.library.js_interop) 'embedded_game_web.dart';
