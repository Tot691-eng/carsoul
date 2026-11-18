import 'dart:io';
import 'dart:math' as math;

import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

import '../models/car.dart';
import 'avatar_manager.dart';
import 'car_reference_image_service.dart';
import 'cartoon_image_processor.dart';

/// Аватар из РЕАЛЬНОГО фото машины (своё или Wikipedia) + лицо в стиле «Тачки».
/// Не использует общий mood PNG как основу — силуэт всегда вашей модели.
class CartoonAvatarBuilder {
  CartoonAvatarBuilder._();

  static const int outputSize = 512;

  static Future<Map<String, File>> buildForCar({
    required int carId,
    required Car car,
    File? imageFile,
    bool preferWebReference = false,
  }) async {
    final reference = await _loadReference(
      car: car,
      imageFile: imageFile,
      preferWebReference: preferWebReference,
    );
    if (reference == null) {
      throw StateError(
        preferWebReference
            ? 'Не найдено фото ${car.brand} ${car.model}. Проверьте марку/модель.'
            : 'Не удалось прочитать фото. Выберите другое или «По модели из интернета».',
      );
    }

    final body = CartoonImageProcessor.stylizeWithBackgroundRemoval(reference);
    final dir = await getApplicationDocumentsDirectory();
    final out = <String, File>{};

    for (final mood in AvatarManager.moodKeys) {
      final framed = _composeCharacter(body, mood);
      final file = File('${dir.path}/${AvatarManager.moodFileName(carId, mood)}');
      await file.writeAsBytes(img.encodeJpg(framed, quality: 92), flush: true);
      out[mood] = file;
    }

    return out;
  }

  static Future<img.Image?> _loadReference({
    required Car car,
    File? imageFile,
    required bool preferWebReference,
  }) async {
    if (!preferWebReference && imageFile != null) {
      final user = CartoonImageProcessor.decodeFile(imageFile);
      if (user != null) return user;
    }

    final webBytes = await CarReferenceImageService.fetchForCar(car);
    if (webBytes != null) {
      final web = CartoonImageProcessor.decodeBytes(webBytes);
      if (web != null) return web;
    }

    if (imageFile != null) {
      return CartoonImageProcessor.decodeFile(imageFile);
    }
    return null;
  }

  /// Кузов + небосфера + глаза/рот по настроению.
  static img.Image _composeCharacter(img.Image body, String mood) {
    final canvas = img.Image(width: outputSize, height: outputSize);
    _fillSky(canvas);

    // Машина чуть ниже центра — место под «лицо» в верхней трети кузова.
    final carSize = (outputSize * 0.92).round();
    final car = img.copyResize(
      body,
      width: carSize,
      height: carSize,
      interpolation: img.Interpolation.cubic,
    );
    final ox = (outputSize - carSize) ~/ 2;
    final oy = (outputSize - carSize) ~/ 2 + 8;
    img.compositeImage(canvas, car, dstX: ox, dstY: oy);

    _drawFace(canvas, mood);
    return _applyMoodGrade(canvas, mood);
  }

  static void _fillSky(img.Image canvas) {
    for (var y = 0; y < canvas.height; y++) {
      final t = y / (canvas.height - 1);
      final r = (155 + 55 * t).round();
      final g = (205 + 25 * t).round();
      final b = (240 - 35 * t).round();
      for (var x = 0; x < canvas.width; x++) {
        canvas.setPixelRgba(x, y, r, g, b, 255);
      }
    }
    // Тень/асфальт снизу.
    final roadY = (canvas.height * 0.78).round();
    for (var y = roadY; y < canvas.height; y++) {
      final t = (y - roadY) / math.max(1, canvas.height - roadY);
      final v = (95 + 40 * t).round();
      for (var x = 0; x < canvas.width; x++) {
        canvas.setPixelRgba(x, y, v, v - 4, v - 8, 255);
      }
    }
  }

  static void _drawFace(img.Image canvas, String mood) {
    final w = canvas.width;
    final h = canvas.height;
    // Зона лобового стекла / «лица» — верхняя середина.
    final eyeY = (h * 0.38).round();
    final eyeRx = (w * 0.055).round();
    final eyeRy = (h * 0.07).round();
    final leftCx = (w * 0.38).round();
    final rightCx = (w * 0.62).round();

    switch (mood) {
      case 'sleepy':
        _drawClosedEye(canvas, leftCx, eyeY, eyeRx);
        _drawClosedEye(canvas, rightCx, eyeY, eyeRx);
        _drawMouth(canvas, w ~/ 2, (h * 0.52).round(), smile: 0.2, open: false);
      case 'tired':
        _drawEye(canvas, leftCx, eyeY + 2, eyeRx, eyeRy, pupilDy: 3);
        _drawEye(canvas, rightCx, eyeY + 2, eyeRx, eyeRy, pupilDy: 3);
        _drawMouth(canvas, w ~/ 2, (h * 0.52).round(), smile: -0.35, open: false);
      case 'alert':
        _drawEye(canvas, leftCx, eyeY, eyeRx, (eyeRy * 1.15).round(), pupilScale: 0.55);
        _drawEye(canvas, rightCx, eyeY, eyeRx, (eyeRy * 1.15).round(), pupilScale: 0.55);
        _drawMouth(canvas, w ~/ 2, (h * 0.51).round(), smile: -0.1, open: true);
      case 'joyful':
        _drawEye(canvas, leftCx, eyeY, eyeRx, eyeRy, pupilScale: 0.72);
        _drawEye(canvas, rightCx, eyeY, eyeRx, eyeRy, pupilScale: 0.72);
        _drawMouth(canvas, w ~/ 2, (h * 0.50).round(), smile: 0.85, open: true);
      default: // calm
        _drawEye(canvas, leftCx, eyeY, eyeRx, eyeRy);
        _drawEye(canvas, rightCx, eyeY, eyeRx, eyeRy);
        _drawMouth(canvas, w ~/ 2, (h * 0.51).round(), smile: 0.45, open: false);
    }
  }

  static void _drawEye(
    img.Image canvas,
    int cx,
    int cy,
    int rx,
    int ry, {
    int pupilDy = 0,
    double pupilScale = 0.62,
  }) {
    // Белок
    _fillEllipse(canvas, cx, cy, rx + 2, ry + 2, 20, 18, 16);
    _fillEllipse(canvas, cx, cy, rx, ry, 250, 250, 248);
    // Зрачок
    final pr = math.max(3, (math.min(rx, ry) * pupilScale).round());
    _fillEllipse(canvas, cx, cy + pupilDy, pr, pr, 28, 24, 22);
    // Блик
    _fillEllipse(canvas, cx - pr ~/ 3, cy + pupilDy - pr ~/ 3, math.max(2, pr ~/ 3), math.max(2, pr ~/ 3), 255, 255, 255);
  }

  static void _drawClosedEye(img.Image canvas, int cx, int cy, int rx) {
    for (var x = -rx; x <= rx; x++) {
      final y = cy + (x.abs() / rx * 2).round();
      for (var t = -1; t <= 1; t++) {
        final px = cx + x;
        final py = y + t;
        if (px >= 0 && py >= 0 && px < canvas.width && py < canvas.height) {
          canvas.setPixelRgba(px, py, 30, 26, 22, 255);
        }
      }
    }
  }

  static void _drawMouth(
    img.Image canvas,
    int cx,
    int cy, {
    required double smile,
    required bool open,
  }) {
    final half = (canvas.width * 0.09).round();
    for (var x = -half; x <= half; x++) {
      final t = x / half;
      final yOff = (smile * 10 * (1 - t * t)).round();
      final py = cy + yOff;
      final thickness = open ? 3 : 2;
      for (var dy = -thickness; dy <= thickness; dy++) {
        final px = cx + x;
        final yy = py + dy;
        if (px < 0 || yy < 0 || px >= canvas.width || yy >= canvas.height) continue;
        if (open && dy.abs() <= 1 && x.abs() < half - 2) {
          canvas.setPixelRgba(px, yy, 40, 20, 24, 255);
        } else {
          canvas.setPixelRgba(px, yy, 28, 22, 18, 255);
        }
      }
    }
  }

  static void _fillEllipse(
    img.Image canvas,
    int cx,
    int cy,
    int rx,
    int ry,
    int r,
    int g,
    int b,
  ) {
    for (var y = -ry; y <= ry; y++) {
      for (var x = -rx; x <= rx; x++) {
        if ((x * x) / (rx * rx) + (y * y) / (ry * ry) <= 1.0) {
          final px = cx + x;
          final py = cy + y;
          if (px >= 0 && py >= 0 && px < canvas.width && py < canvas.height) {
            canvas.setPixelRgba(px, py, r, g, b, 255);
          }
        }
      }
    }
  }

  static img.Image _applyMoodGrade(img.Image src, String mood) {
    switch (mood) {
      case 'joyful':
        return img.adjustColor(src, saturation: 1.15, brightness: 1.06);
      case 'tired':
        return img.adjustColor(src, saturation: 0.85, brightness: 0.92);
      case 'alert':
        return img.adjustColor(src, contrast: 1.08, saturation: 1.08);
      case 'sleepy':
        return img.adjustColor(src, saturation: 0.8, brightness: 0.88);
      default:
        return src;
    }
  }
}
