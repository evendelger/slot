import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../domain/slot.dart';
import 'symbol_painter.dart';

/// Все символы, растеризованные один раз в одну картинку. Барабан рисует
/// ячейку одним `drawImageRect`: без путей и градиентов в каждом кадре.
///
/// Строка 0 — чёткие символы, строка 1 — размытые по вертикали:
/// их барабан рисует на полной скорости. Размытие посчитано заранее,
/// блюр в каждом кадре стоил бы дороже.
final class SymbolAtlas {
  SymbolAtlas._(this.image);

  /// Сторона ячейки в пикселях: с запасом под Retina и масштаб вьюпорта.
  static const cell = 256.0;

  final ui.Image image;
  final _paint = Paint()..filterQuality = FilterQuality.medium;

  static Future<SymbolAtlas> create() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    for (final s in SlotSymbol.values) {
      final x = s.index * cell;
      canvas
        ..save()
        ..translate(x, 0);
      paintSymbol(canvas, s, cell);
      canvas
        ..restore()
        // Размытый вариант: чуть вытянут и размыт по вертикали.
        ..save()
        ..clipRect(Rect.fromLTWH(x, cell, cell, cell))
        ..translate(x, cell)
        ..saveLayer(
          const Rect.fromLTWH(0, 0, cell, cell),
          Paint()
            ..imageFilter = ui.ImageFilter.blur(
              sigmaX: 1,
              sigmaY: 14,
              tileMode: TileMode.decal,
            ),
        )
        ..translate(cell / 2, cell / 2)
        ..scale(1, 1.15)
        ..translate(-cell / 2, -cell / 2);
      paintSymbol(canvas, s, cell);
      canvas
        ..restore()
        ..restore();
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      (cell * SlotSymbol.values.length).toInt(),
      (cell * 2).toInt(),
    );
    picture.dispose();
    return SymbolAtlas._(image);
  }

  void render(
    Canvas canvas,
    SlotSymbol symbol,
    Rect dst, {
    bool blurred = false,
    Paint? paint,
  }) {
    final src = Rect.fromLTWH(
      symbol.index * cell,
      blurred ? cell : 0,
      cell,
      cell,
    );
    canvas.drawImageRect(image, src, dst, paint ?? _paint);
  }

  void dispose() => image.dispose();
}
