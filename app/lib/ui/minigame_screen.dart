import 'package:material_ui/material_ui.dart';

import '../minigame/embedded_game.dart';
import '../minigame/minigame_session.dart';
import 'palette.dart';

/// Мини-игра на весь экран: игра в iframe, счёт и итог — на Flutter.
class MinigameScreen extends StatefulWidget {
  const MinigameScreen({super.key});

  /// Относительно `<base href>`, поэтому работает и в подпапке.
  static const url = 'games/coins/index.html';

  static Future<void> open(BuildContext context) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => const MinigameScreen()));

  @override
  State<MinigameScreen> createState() => _MinigameScreenState();
}

class _MinigameScreenState extends State<MinigameScreen> {
  final _game = EmbeddedGame(MinigameScreen.url);
  late final _session = MinigameSession(_game.channel);
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _session.addListener(_updateInteractive);
    _updateInteractive();
    _lifecycle = AppLifecycleListener(
      onHide: _session.pause,
      onShow: _session.resume,
    );
  }

  void _updateInteractive() =>
      _game.interactive = _session.value.phase == MinigamePhase.playing;

  @override
  void dispose() {
    _lifecycle.dispose();
    _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Palette.bgBottom,
    body: SafeArea(
      child: ValueListenableBuilder(
        valueListenable: _session,
        // child не перестраивается при каждом очке.
        child: _game.view,
        builder: (context, state, game) => Column(
          children: [
            _Header(score: state.score),
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  game!,
                  if (state.phase != MinigamePhase.playing)
                    MinigameOverlay(
                      state: state,
                      onRestart: _session.restart,
                      onClose: () => Navigator.of(context).pop(),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header({required this.score});

  final int score;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    child: Row(
      children: [
        IconButton(
          tooltip: 'Назад к слоту',
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back, color: Palette.text),
        ),
        const SizedBox(width: 8),
        const Text(
          'Лови монеты',
          style: TextStyle(
            color: Palette.text,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
        const Spacer(),
        Semantics(
          label: 'Очки',
          child: Text(
            '$score',
            style: const TextStyle(
              color: Palette.goldLight,
              fontSize: 24,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 16),
      ],
    ),
  );
}

/// Поверх игры: загрузка, итог или ошибка.
class MinigameOverlay extends StatelessWidget {
  const MinigameOverlay({
    super.key,
    required this.state,
    required this.onRestart,
    required this.onClose,
  });

  final MinigameState state;
  final VoidCallback onRestart;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xCC0E1024),
    child: Center(
      child: state.phase == MinigamePhase.loading
          ? const CircularProgressIndicator(color: Palette.gold)
          : _result(),
    ),
  );

  Widget _result() {
    final failed = state.phase == MinigamePhase.failed;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          failed ? 'Игра не запустилась' : 'Время вышло!',
          style: const TextStyle(
            color: Palette.text,
            fontSize: 24,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          failed ? state.error ?? '' : 'Очки: ${state.score}',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Palette.goldLight, fontSize: 20),
        ),
        const SizedBox(height: 24),
        if (!failed) ...[
          FilledButton(onPressed: onRestart, child: const Text('Ещё раз')),
          const SizedBox(height: 8),
        ],
        TextButton(onPressed: onClose, child: const Text('К слоту')),
      ],
    );
  }
}
