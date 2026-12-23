import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:slot/game/slot_game.dart';
import 'package:slot/session/slot_controller.dart';
import 'package:slot/session/slot_state.dart';
import 'package:slot/ui/big_win_overlay.dart';
import 'package:slot/ui/slot_screen.dart';

import 'fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'файл анимации: без предупреждений, длится как показ выигрыша',
    () async {
      final composition = await BigWinOverlay.preload();
      expect(composition.warnings, isEmpty);
      expect(composition.duration, SlotGame.bigWinDuration);
      expect(
        composition.bounds.width / composition.bounds.height,
        SlotGame.worldSize.x / SlotGame.worldSize.y,
      );
    },
  );

  testWidgets('уменьшение движения: неподвижный кадр', (tester) async {
    await tester.runAsync(BigWinOverlay.preload);
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: BigWinOverlay(),
        ),
      ),
    );
    await tester.pump();
    final lottie = tester.widget<LottieBuilder>(find.byType(LottieBuilder));
    expect(lottie.controller?.value, 0.5);
    expect(tester.hasRunningAnimations, isFalse);
  });

  group('SlotScreen', () {
    late SlotController controller;

    Future<SlotReady> open(WidgetTester tester, {bool demo = false}) async {
      tester.view.physicalSize = const Size(520, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      controller = SlotController(
        api: FakeApi(),
        store: MemoryLocalStore(),
        reels: FakeReels(),
        sleep: (_) async {},
      );
      await controller.load();
      await tester.pumpWidget(
        MaterialApp(
          home: SlotScreen(
            controller: controller,
            game: SlotGame(),
            demo: demo,
          ),
        ),
      );
      return controller.value as SlotReady;
    }

    testWidgets('видна только при крупном выигрыше, спин её прерывает', (
      tester,
    ) async {
      final s = await open(tester);
      final overlay = find.byType(BigWinOverlay);
      expect(overlay, findsNothing);

      final won = s.copyWith(phase: SpinPhase.celebrating, lastWin: 100);
      controller.value = won;
      await tester.pump();
      expect(overlay, findsNothing);

      controller.value = won.copyWith(bigWin: true);
      await tester.pump();
      expect(overlay, findsOneWidget);

      controller.value = won.copyWith(phase: SpinPhase.spinning);
      await tester.pump();
      expect(overlay, findsNothing);
    });

    testWidgets('демо не трогает баланс и само заканчивается', (tester) async {
      await open(tester, demo: true);
      final before = controller.value;

      await tester.tap(find.byTooltip('Демо: BIG WIN'));
      await tester.pump();
      expect(find.byType(BigWinOverlay), findsOneWidget);

      await tester.pump(SlotGame.bigWinDuration);
      expect(find.byType(BigWinOverlay), findsNothing);
      expect(controller.value, same(before));
    });

    testWidgets('без демо кнопки нет', (tester) async {
      await open(tester);
      expect(find.byTooltip('Демо: BIG WIN'), findsNothing);
    });
  });
}
