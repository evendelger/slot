import '../domain/slot.dart';

/// Барабаны глазами контроллера. Реализует `SlotGame`; в тестах — фейк.
///
/// Контроллер решает, когда крутить и где остановиться, барабаны только
/// анимируют. Future завершаются, когда анимация доиграла.
abstract interface class ReelsView {
  /// Ленты из `GET /api/slot`. Можно менять и во время вращения.
  void setStrips(List<List<SlotSymbol>> strips);

  /// Разгон. Барабаны крутятся, пока не придёт [stopAt] или [abort].
  void startSpin();

  /// Барабаны по очереди встают так, что на линии выплат `strips[i][stops[i]]`.
  Future<void> stopAt(List<int> stops);

  /// Быстрая остановка (кнопка STOP): без пауз между барабанами.
  /// Действует до следующего [startSpin].
  void hurry();

  /// Остановиться на ближайшей ячейке: результата нет.
  Future<void> abort();

  /// Подсветить первые [reels] барабанов на линии; [big] — крупный выигрыш.
  Future<void> showWin({required int reels, required bool big});
}
