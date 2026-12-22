import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'config.dart';
import 'data/api_client.dart';
import 'data/local_store.dart';
import 'data/slot_api.dart';
import 'game/slot_game.dart';
import 'session/slot_controller.dart';
import 'ui/palette.dart';
import 'ui/slot_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]),
  );

  final config = AppConfig.fromEnvironment();
  final store = await PrefsLocalStore.open();
  final api = HttpSlotApi(
    ApiClient(
      baseUrl: config.apiUrl,
      token: config.appToken,
      clientId: store.clientId,
    ),
  );
  final game = SlotGame();
  final controller = SlotController(api: api, store: store, reels: game);

  runApp(SlotApp(controller: controller, game: game));
  unawaited(controller.load());
}

class SlotApp extends StatelessWidget {
  const SlotApp({super.key, required this.controller, required this.game});

  final SlotController controller;
  final SlotGame game;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Slot',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: Palette.gold,
        brightness: Brightness.dark,
      ),
    ),
    home: SlotScreen(controller: controller, game: game),
  );
}
