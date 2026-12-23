import 'package:flutter/widgets.dart';

import 'minigame_session.dart';

const bool minigameSupported = false;

final class EmbeddedGame {
  EmbeddedGame(String url) {
    throw UnsupportedError('mini-games are not supported here: $url');
  }

  GameChannel get channel => throw UnimplementedError();

  Widget get view => throw UnimplementedError();

  set interactive(bool value) => throw UnimplementedError();
}
