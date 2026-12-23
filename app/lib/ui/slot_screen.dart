import 'dart:async';

import 'package:flame/game.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/api_client.dart';
import '../game/slot_game.dart';
import '../minigame/embedded_game.dart';
import '../session/slot_controller.dart';
import '../session/slot_state.dart';
import 'big_win_overlay.dart';
import 'hud.dart';
import 'minigame_screen.dart';
import 'palette.dart';
import 'paytable_sheet.dart';

/// Единственный экран: HUD на Flutter вокруг барабанов на Flame.
class SlotScreen extends StatefulWidget {
  const SlotScreen({
    super.key,
    required this.controller,
    required this.game,
    this.demo = false,
  });

  final SlotController controller;
  final SlotGame game;

  /// Показывать кнопку, которая проигрывает BIG WIN без спина.
  final bool demo;

  @override
  State<SlotScreen> createState() => _SlotScreenState();
}

class _SlotScreenState extends State<SlotScreen> {
  // Один экземпляр: перестройки HUD не трогают GameWidget.
  late final Widget _gameView = GameWidget(game: widget.game, autofocus: false);

  @override
  Widget build(BuildContext context) => Scaffold(
    body: DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Palette.bgTop, Palette.bgBottom],
        ),
      ),
      child: SafeArea(
        child: ValueListenableBuilder(
          valueListenable: widget.controller,
          builder: (context, state, _) => switch (state) {
            SlotLoading() => const _Loading(),
            SlotLoadFailed(:final error) => _LoadFailed(
              error: error,
              onRetry: widget.controller.load,
            ),
            final SlotReady s => _table(context, s),
          },
        ),
      ),
    ),
  );

  /// Номер спина, после которого запустили демо: следующий спин его
  /// отменяет. null — демо не идёт.
  int? _demoAfterSpin;
  Timer? _demoTimer;

  @override
  void dispose() {
    _demoTimer?.cancel();
    super.dispose();
  }

  void _playDemo(SlotReady s) {
    if (s.phase != SpinPhase.idle || _demoAfterSpin == s.spinCount) return;
    widget.game.showCoins();
    setState(() => _demoAfterSpin = s.spinCount);
    _demoTimer?.cancel();
    _demoTimer = Timer(SlotGame.bigWinDuration, () {
      if (mounted) setState(() => _demoAfterSpin = null);
    });
  }

  bool _showBigWin(SlotReady s) => switch (s.phase) {
    SpinPhase.celebrating => s.bigWin,
    SpinPhase.idle => _demoAfterSpin == s.spinCount,
    SpinPhase.spinning => false,
  };

  Future<void> _openMinigame() async {
    // Слот не виден: два игровых цикла разом отнимали бы кадры друг у друга.
    widget.game.pauseEngine();
    await MinigameScreen.open(context);
    widget.game.resumeEngine();
  }

  Widget _table(BuildContext context, SlotReady s) {
    final c = widget.controller;
    final spinning = s.phase == SpinPhase.spinning;
    // Кредиты кончились, а сервер об этом ещё не сказал: показываем сами.
    final broke = !s.hasPending && s.balance < s.config.bets.first;
    final notice =
        s.notice ??
        (broke && !spinning ? const Notice(NoticeKind.noFunds) : null);
    final VoidCallback? onSpin = spinning
        ? c.quickStop
        : (s.canSpin ? c.spin : null);

    return CallbackShortcuts(
      bindings: {
        // Web: пробел — SPIN, во время вращения — STOP.
        const SingleActivator(LogicalKeyboardKey.space): () => onSpin?.call(),
      },
      child: Focus(
        autofocus: true,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                children: [
                  BalanceBar(
                    balance: s.balance,
                    onPaytable: () => showPaytable(context, s.config, s.bet),
                    onReset: spinning || s.hasPending ? null : c.resetBalance,
                    showMinigame: minigameSupported,
                    onDemo: widget.demo ? () => _playDemo(s) : null,
                    onMinigame: spinning ? null : _openMinigame,
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: Center(
                      child: AspectRatio(
                        aspectRatio:
                            SlotGame.worldSize.x / SlotGame.worldSize.y,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            _gameView,
                            if (_showBigWin(s)) const BigWinOverlay(),
                          ],
                        ),
                      ),
                    ),
                  ),
                  WinLine(state: s),
                  NoticeBanner(
                    notice: notice,
                    onReset: c.resetBalance,
                    onDismiss: c.dismissNotice,
                  ),
                  const SizedBox(height: 12),
                  BetSelector(
                    bets: s.config.bets,
                    bet: s.bet,
                    balance: s.balance,
                    enabled: s.canChangeBet,
                    onSelect: c.setBet,
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const SizedBox(width: 112),
                      SpinButton(spinning: spinning, onPressed: onSpin),
                      SizedBox(
                        width: 112,
                        child: AutoplayButton(
                          left: s.autoLeft,
                          win: s.autoWin,
                          onPressed: s.autoLeft > 0
                              ? c.stopAutoplay
                              : (spinning || !s.canSpin
                                    ? null
                                    : () => c.startAutoplay(10)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircularProgressIndicator(color: Palette.gold),
        SizedBox(height: 16),
        Text(
          'Подключаемся к серверу…',
          style: TextStyle(color: Palette.textDim),
        ),
      ],
    ),
  );
}

class _LoadFailed extends StatelessWidget {
  const _LoadFailed({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final (title, hint) = switch (error) {
      ApiException(status: 401) => (
        'Неверный APP_TOKEN',
        'Проверьте --dart-define=APP_TOKEN: он должен совпадать с сервером.',
      ),
      NetworkException() => (
        'Сервер недоступен',
        'Запущен ли сервер и верен ли --dart-define=API_URL?',
      ),
      _ => ('Не удалось загрузить слот', '$error'),
    };
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, size: 48, color: Palette.textDim),
            const SizedBox(height: 16),
            Text(
              title,
              style: const TextStyle(
                color: Palette.text,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              hint,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Palette.textDim),
            ),
            const SizedBox(height: 24),
            FilledButton(onPressed: onRetry, child: const Text('Повторить')),
          ],
        ),
      ),
    );
  }
}
