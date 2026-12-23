import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../session/slot_state.dart';
import 'palette.dart';

/// Число, которое плавно докручивается до нового значения.
class AnimatedCount extends StatelessWidget {
  const AnimatedCount(
    this.value, {
    super.key,
    required this.style,
    this.from,
    this.duration = const Duration(milliseconds: 500),
  });

  final int value;

  /// С чего начать при первом показе; дальше — от прошлого значения.
  final int? from;
  final TextStyle style;
  final Duration duration;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: from?.toDouble(), end: value.toDouble()),
    duration: duration,
    curve: Curves.easeOutCubic,
    builder: (context, v, _) => Text(
      formatCredits(v.round()),
      style: style.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
    ),
  );
}

class BalanceBar extends StatelessWidget {
  const BalanceBar({
    super.key,
    required this.balance,
    required this.onPaytable,
    required this.onReset,
    this.onMinigame,
    this.showMinigame = false,
    this.onDemo,
  });

  final int balance;
  final VoidCallback onPaytable;

  /// null — недоступно (идёт спин).
  final VoidCallback? onReset;

  /// null — недоступно (идёт спин).
  final VoidCallback? onMinigame;

  /// Есть ли мини-игра на этой платформе.
  final bool showMinigame;

  /// Показать BIG WIN без спина. null — не демо-сборка.
  final VoidCallback? onDemo;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      const _Coin(),
      const SizedBox(width: 10),
      Semantics(
        label: 'Баланс',
        child: AnimatedCount(
          balance,
          style: const TextStyle(
            color: Palette.text,
            fontSize: 26,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      const Spacer(),
      if (onDemo != null)
        IconButton(
          tooltip: 'Демо: BIG WIN',
          onPressed: onDemo,
          icon: const Icon(Icons.auto_awesome, color: Palette.textDim),
        ),
      if (showMinigame)
        IconButton(
          tooltip: 'Мини-игра',
          onPressed: onMinigame,
          icon: const Icon(Icons.sports_esports, color: Palette.textDim),
        ),
      IconButton(
        tooltip: 'Таблица выплат',
        onPressed: onPaytable,
        icon: const Icon(Icons.info_outline, color: Palette.textDim),
      ),
      IconButton(
        tooltip: 'Сбросить баланс',
        onPressed: onReset,
        icon: const Icon(Icons.restart_alt, color: Palette.textDim),
      ),
    ],
  );
}

class _Coin extends StatelessWidget {
  const _Coin();

  @override
  Widget build(BuildContext context) => Container(
    width: 26,
    height: 26,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: const RadialGradient(
        center: Alignment(-0.3, -0.3),
        colors: [Palette.goldLight, Palette.gold, Color(0xFF8A6418)],
      ),
      border: Border.all(color: const Color(0xFF8A6418), width: 1.5),
    ),
  );
}

/// Строка под барабанами: выигрыш последнего спина.
class WinLine extends StatelessWidget {
  const WinLine({super.key, required this.state});

  final SlotReady state;

  @override
  Widget build(BuildContext context) {
    final win = state.lastWin;
    final Widget child;
    if (win > 0 && state.phase != SpinPhase.spinning) {
      // Чем крупнее выигрыш, тем дольше счётчик: от 0,5 до 2 с.
      final ms = (500 + 30 * win / max(state.bet, 1)).clamp(500, 2000).round();
      child = Column(
        key: ValueKey(state.spinCount),
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'ВЫИГРЫШ',
            style: TextStyle(
              color: Palette.textDim,
              fontSize: 13,
              fontWeight: FontWeight.w800,
              letterSpacing: 2,
            ),
          ),
          AnimatedCount(
            win,
            from: 0,
            duration: Duration(milliseconds: ms),
            style: const TextStyle(
              color: Palette.goldLight,
              fontSize: 30,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      );
    } else if (state.spinCount == 0 && state.phase == SpinPhase.idle) {
      child = const Text(
        'Выберите ставку и нажмите SPIN',
        key: ValueKey('hint'),
        style: TextStyle(color: Palette.textDim),
      );
    } else {
      child = const SizedBox.shrink(key: ValueKey('empty'));
    }
    return SizedBox(
      height: 76,
      // scaleDown: метрики шрифтов на iOS и Web разные, строка не должна вылезать.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: child,
        ),
      ),
    );
  }
}

class BetSelector extends StatelessWidget {
  const BetSelector({
    super.key,
    required this.bets,
    required this.bet,
    required this.balance,
    required this.enabled,
    required this.onSelect,
  });

  final List<int> bets;
  final int bet;
  final int balance;
  final bool enabled;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      const Text(
        'СТАВКА',
        style: TextStyle(
          color: Palette.textDim,
          fontSize: 12,
          letterSpacing: 2,
        ),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 10,
        alignment: WrapAlignment.center,
        children: [
          for (final b in bets)
            _BetChip(
              value: b,
              selected: b == bet,
              affordable: b <= balance,
              onTap: enabled && b <= balance ? () => onSelect(b) : null,
            ),
        ],
      ),
    ],
  );
}

class _BetChip extends StatelessWidget {
  const _BetChip({
    required this.value,
    required this.selected,
    required this.affordable,
    required this.onTap,
  });

  final int value;
  final bool selected;
  final bool affordable;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: 'Ставка $value',
    child: Opacity(
      opacity: affordable ? 1 : 0.35,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 64,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: selected
                ? const LinearGradient(
                    colors: [Palette.goldLight, Palette.gold],
                  )
                : null,
            color: selected ? null : Palette.panel,
            border: Border.all(
              color: selected ? Palette.goldLight : const Color(0x33FFFFFF),
            ),
          ),
          child: Text(
            formatCredits(value),
            style: TextStyle(
              color: selected ? const Color(0xFF2A1E08) : Palette.text,
              fontWeight: FontWeight.w700,
              fontSize: 16,
            ),
          ),
        ),
      ),
    ),
  );
}

/// Круглая кнопка: SPIN, а во время вращения — STOP.
class SpinButton extends StatefulWidget {
  const SpinButton({
    super.key,
    required this.spinning,
    required this.onPressed,
  });

  final bool spinning;

  /// null — недоступна.
  final VoidCallback? onPressed;

  @override
  State<SpinButton> createState() => _SpinButtonState();
}

class _SpinButtonState extends State<SpinButton> {
  var _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final colors = enabled
        ? const [Palette.spinA, Palette.spinB]
        : const [Color(0xFF5A5A6A), Color(0xFF3A3A48)];
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.spinning ? 'Остановить' : 'Крутить',
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) => setState(() => _pressed = false),
        onTap: widget.onPressed,
        child: AnimatedScale(
          scale: _pressed ? 0.92 : 1,
          duration: const Duration(milliseconds: 90),
          child: Container(
            width: 96,
            height: 96,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: colors,
              ),
              border: Border.all(color: const Color(0x55FFFFFF), width: 2),
              boxShadow: enabled
                  ? const [
                      BoxShadow(
                        color: Color(0x88E8364F),
                        blurRadius: 24,
                        spreadRadius: 2,
                      ),
                    ]
                  : null,
            ),
            child: Text(
              widget.spinning ? 'STOP' : 'SPIN',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.5,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Запуск и остановка автоигры. Во время серии — остаток и её выигрыш.
class AutoplayButton extends StatelessWidget {
  const AutoplayButton({
    super.key,
    required this.left,
    required this.win,
    required this.onPressed,
  });

  final int left;
  final int win;

  /// null — недоступна.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(left > 0 ? 'СТОП $left' : 'АВТО'),
        if (win > 0)
          Text(
            '+${formatCredits(win)}',
            style: const TextStyle(color: Palette.goldLight),
          ),
      ],
    ),
  );
}

/// Плашка о сети, ошибках и нехватке средств.
class NoticeBanner extends StatelessWidget {
  const NoticeBanner({
    super.key,
    required this.notice,
    required this.onReset,
    required this.onDismiss,
  });

  final Notice? notice;
  final VoidCallback onReset;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final n = notice;
    // Место под плашку есть всегда: иначе барабаны прыгали бы при её появлении.
    return SizedBox(
      height: 64,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        child: n == null
            ? const SizedBox.expand(key: ValueKey('none'))
            : _card(n),
      ),
    );
  }

  Widget _card(Notice n) {
    final (Widget icon, String text, Widget? action) = switch (n.kind) {
      NoticeKind.retrying => (
        const SizedBox.square(
          dimension: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        'Нет связи, повторяем…',
        null,
      ),
      NoticeKind.connectionLost => (
        const Icon(Icons.wifi_off, color: Palette.spinA),
        'Нет связи с сервером. Ставка могла пройти: SPIN повторит тот же спин.',
        null,
      ),
      NoticeKind.noFunds => (
        const Icon(Icons.account_balance_wallet_outlined, color: Palette.gold),
        'Недостаточно кредитов',
        TextButton(onPressed: onReset, child: const Text('Сбросить баланс')),
      ),
      NoticeKind.recovered => (
        const Icon(Icons.history, color: Palette.gold),
        'Показываем незавершённый спин',
        _close(),
      ),
      NoticeKind.error => (
        const Icon(Icons.error_outline, color: Palette.spinB),
        n.message,
        _close(),
      ),
    };
    return Container(
      key: ValueKey(n.kind),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Palette.panel,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          icon,
          const SizedBox(width: 12),
          Expanded(
            child: Text(text, style: const TextStyle(color: Palette.text)),
          ),
          ?action,
        ],
      ),
    );
  }

  Widget _close() => IconButton(
    tooltip: 'Закрыть',
    onPressed: onDismiss,
    icon: const Icon(Icons.close, size: 18, color: Palette.textDim),
  );
}
