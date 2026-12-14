import 'dart:typed_data';
import 'dart:ui' as ui;

/// Объёмная стрелка навигатора: две грани (свет/тень), боковая стенка,
/// белый кант и мягкая тень на дороге. Рисуется «носом вверх».
class NavArrowPainter {
  NavArrowPainter._();

  /// Логический размер рисунка (dp) вместе с полями под тень.
  static const double logicalWidth = 56;
  static const double logicalHeight = 68;

  /// Точка позы = кончик стрелки (как в Я.Навигаторе).
  /// Раньше якорь был в середине тела (0.52): round-cap линии и геометрия
  /// cut торчали из-за плоского основания — «хвост» на скрине.
  static const double anchorX = 0.5;
  static const double anchorY = 0.10;

  // Фирменный красный #B30000: светлая грань выше, теневая ниже него.
  static const ui.Color _lightTop = ui.Color(0xFFFF6257);
  static const ui.Color _lightBottom = ui.Color(0xFFD41C1C);
  static const ui.Color _darkTop = ui.Color(0xFFC21212);
  static const ui.Color _darkBottom = ui.Color(0xFF860000);
  static const ui.Color _wallLeft = ui.Color(0xFF740000);
  static const ui.Color _wallRight = ui.Color(0xFF4E0000);
  static const ui.Color _rim = ui.Color(0xFFFFFFFF);

  /// PNG под плотность экрана: 1 px картинки = 1 физический px.
  static Future<Uint8List> renderPng({required double pixelRatio}) async {
    final dpr = pixelRatio.clamp(1.0, 4.0);
    final w = (logicalWidth * dpr).ceil();
    final h = (logicalHeight * dpr).ceil();
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.scale(dpr);
    paint(canvas, const ui.Size(logicalWidth, logicalHeight));
    final image = await recorder.endRecording().toImage(w, h);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data?.buffer.asUint8List() ?? Uint8List(0);
  }

  static void paint(ui.Canvas canvas, ui.Size size) {
    final w = size.width;
    final h = size.height;
    // Поля: тень и кант не должны обрезаться краем картинки.
    final padX = w * 0.13;
    final top = h * 0.07;
    final bw = w - padX * 2;
    final bh = h * 0.70;
    final depth = h * 0.085;

    final tip = ui.Offset(padX + bw * 0.5, top);
    final left = ui.Offset(padX, top + bh);
    final right = ui.Offset(padX + bw, top + bh);
    final notch = ui.Offset(padX + bw * 0.5, top + bh * 0.72);
    final down = ui.Offset(0, depth);

    final body = ui.Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(right.dx, right.dy)
      ..lineTo(notch.dx, notch.dy)
      ..lineTo(left.dx, left.dy)
      ..close();
    // Силуэт вместе со стенкой — для тени и канта.
    final solid = ui.Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(right.dx, right.dy)
      ..lineTo(right.dx, right.dy + depth)
      ..lineTo(notch.dx, notch.dy + depth)
      ..lineTo(left.dx, left.dy + depth)
      ..lineTo(left.dx, left.dy)
      ..close();

    // Мягкая тень на дороге.
    canvas.drawPath(
      solid.shift(ui.Offset(0, depth * 0.9)),
      ui.Paint()
        ..color = const ui.Color(0x66000000)
        ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, w * 0.055),
    );

    // Белый кант: стрелка читается на любой ленте и подложке.
    canvas.drawPath(
      solid,
      ui.Paint()
        ..color = _rim
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = w * 0.085
        ..strokeJoin = ui.StrokeJoin.round,
    );

    // Боковая стенка (толщина тела), видна со стороны хвоста.
    final wallL = ui.Path()
      ..moveTo(left.dx, left.dy)
      ..lineTo(notch.dx, notch.dy)
      ..lineTo(notch.dx, notch.dy + depth)
      ..lineTo(left.dx, left.dy + depth)
      ..close();
    final wallR = ui.Path()
      ..moveTo(notch.dx, notch.dy)
      ..lineTo(right.dx, right.dy)
      ..lineTo(right.dx, right.dy + depth)
      ..lineTo(notch.dx, notch.dy + depth)
      ..close();
    canvas.drawPath(wallL, ui.Paint()..color = _wallLeft);
    canvas.drawPath(wallR, ui.Paint()..color = _wallRight);

    // Верхние грани: левая освещена, правая в тени — «пирамидка».
    final faceL = ui.Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(notch.dx, notch.dy)
      ..lineTo(left.dx, left.dy)
      ..close();
    final faceR = ui.Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(right.dx, right.dy)
      ..lineTo(notch.dx, notch.dy)
      ..close();
    canvas.drawPath(
      faceL,
      ui.Paint()
        ..shader = ui.Gradient.linear(tip, left, [_lightTop, _lightBottom]),
    );
    canvas.drawPath(
      faceR,
      ui.Paint()
        ..shader = ui.Gradient.linear(tip, right, [_darkTop, _darkBottom]),
    );

    // Блик вдоль ребра и по левой кромке.
    final glint = ui.Paint()
      ..style = ui.PaintingStyle.stroke
      ..strokeCap = ui.StrokeCap.round
      ..strokeWidth = w * 0.022
      ..shader = ui.Gradient.linear(tip, notch, const [
        ui.Color(0xB3FFFFFF),
        ui.Color(0x00FFFFFF),
      ]);
    canvas.drawLine(tip + down * 0.35, notch, glint);
    canvas.save();
    canvas.clipPath(body);
    canvas.drawLine(
      tip,
      left,
      ui.Paint()
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = w * 0.05
        ..shader = ui.Gradient.linear(tip, left, const [
          ui.Color(0x66FFFFFF),
          ui.Color(0x00FFFFFF),
        ]),
    );
    canvas.restore();
  }
}
