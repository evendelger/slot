import 'package:flutter/widgets.dart';
import 'package:lottie/lottie.dart';

/// Анимация крупного выигрыша поверх барабанов. Исчезает вместе с фазой
/// `celebrating`, поэтому новый спин её прерывает.
class BigWinOverlay extends StatelessWidget {
  const BigWinOverlay({super.key});

  /// Собирается скриптом `tool/lottie/big_win.py`.
  static final _asset = AssetLottie('assets/lottie/big_win.json');

  /// Кадр, на котором все буквы уже на месте.
  static const _stillFrame = 0.5;

  /// Разбирает анимацию заранее: иначе первый BIG WIN дёрнул бы кадр.
  static Future<LottieComposition> preload() => _asset.load();

  @override
  Widget build(BuildContext context) {
    // «Уменьшение движения» в настройках системы: надпись без анимации.
    final still = MediaQuery.disableAnimationsOf(context);
    return IgnorePointer(
      child: Semantics(
        label: 'Крупный выигрыш',
        child: LottieBuilder(
          lottie: _asset,
          controller: still
              ? const AlwaysStoppedAnimation<double>(_stillFrame)
              : null,
          repeat: false,
          fit: BoxFit.contain,
        ),
      ),
    );
  }
}
