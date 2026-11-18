import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Сильная «мультяшная» обработка фото машины (силуэт модели сохраняется).
class CartoonImageProcessor {
  CartoonImageProcessor._();

  static const int outputSize = 512;

  static img.Image? decodeBytes(Uint8List bytes) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;
    return img.bakeOrientation(decoded);
  }

  static img.Image? decodeFile(File file) {
    try {
      return decodeBytes(file.readAsBytesSync());
    } catch (_) {
      return null;
    }
  }

  static img.Image squareCrop(img.Image src, {double verticalBias = 0.04}) {
    final side = math.min(src.width, src.height);
    final x = (src.width - side) ~/ 2;
    final maxY = math.max(0, src.height - side);
    final y = ((src.height - side) ~/ 2 + side * verticalBias)
        .round()
        .clamp(0, maxY);
    return img.copyCrop(src, x: x, y: y, width: side, height: side);
  }

  static img.Image removeBackground(img.Image src, {int threshold = 48}) {
    final out = img.Image.from(src);
    final samples = <img.Pixel>[
      src.getPixel(2, 2),
      src.getPixel(src.width - 3, 2),
      src.getPixel(2, src.height - 3),
      src.getPixel(src.width - 3, src.height - 3),
      src.getPixel(src.width ~/ 2, 2),
      src.getPixel(src.width ~/ 4, 2),
      src.getPixel(src.width * 3 ~/ 4, 2),
    ];
    final bgR =
        samples.map((p) => p.r.toDouble()).reduce((a, b) => a + b) / samples.length;
    final bgG =
        samples.map((p) => p.g.toDouble()).reduce((a, b) => a + b) / samples.length;
    final bgB =
        samples.map((p) => p.b.toDouble()).reduce((a, b) => a + b) / samples.length;

    for (var y = 0; y < out.height; y++) {
      for (var x = 0; x < out.width; x++) {
        final p = out.getPixel(x, y);
        final dr = (p.r - bgR).abs();
        final dg = (p.g - bgG).abs();
        final db = (p.b - bgB).abs();
        final edge = (x < 12 || y < 12 || x > out.width - 13 || y > out.height - 13)
            ? 22
            : 0;
        if (dr + dg + db < threshold + edge) {
          out.setPixelRgba(x, y, 0, 0, 0, 0);
        }
      }
    }
    return out;
  }

  static bool hasEnoughSubject(img.Image masked) {
    var opaque = 0;
    final step = math.max(1, masked.width ~/ 64);
    for (var y = 0; y < masked.height; y += step) {
      for (var x = 0; x < masked.width; x += step) {
        if (masked.getPixel(x, y).a > 40) opaque++;
      }
    }
    final samples =
        ((masked.width / step).ceil()) * ((masked.height / step).ceil());
    return opaque / samples > 0.10;
  }

  static img.Image applyPixarBackground(img.Image fg) {
    final out = img.Image(width: fg.width, height: fg.height);
    for (var y = 0; y < out.height; y++) {
      final t = y / math.max(1, out.height - 1);
      final skyR = (160 + 45 * t).round().clamp(0, 255);
      final skyG = (205 + 25 * t).round().clamp(0, 255);
      final skyB = (245 - 40 * t).round().clamp(0, 255);
      for (var x = 0; x < out.width; x++) {
        final p = fg.getPixel(x, y);
        final a = p.a / 255.0;
        if (a < 0.08) {
          out.setPixelRgba(x, y, skyR, skyG, skyB, 255);
        } else {
          out.setPixelRgba(
            x,
            y,
            (p.r * a + skyR * (1 - a)).round(),
            (p.g * a + skyG * (1 - a)).round(),
            (p.b * a + skyB * (1 - a)).round(),
            255,
          );
        }
      }
    }
    return out;
  }

  static img.Image posterize(img.Image src, {int levels = 6}) {
    final out = img.Image.from(src);
    final step = math.max(1, 255 ~/ (levels - 1));
    for (var y = 0; y < out.height; y++) {
      for (var x = 0; x < out.width; x++) {
        final p = out.getPixel(x, y);
        out.setPixelRgba(
          x,
          y,
          _q(p.r.toInt(), step),
          _q(p.g.toInt(), step),
          _q(p.b.toInt(), step),
          255,
        );
      }
    }
    return out;
  }

  static int _q(int v, int step) => ((v / step).round() * step).clamp(0, 255);

  /// Толстый контур по яркости соседей (комикс).
  static img.Image boldOutline(img.Image color, {int threshold = 38}) {
    final gray = img.grayscale(img.Image.from(color));
    final out = img.Image.from(color);
    for (var y = 1; y < out.height - 1; y++) {
      for (var x = 1; x < out.width - 1; x++) {
        final gx = (gray.getPixel(x + 1, y).r - gray.getPixel(x - 1, y).r).abs();
        final gy = (gray.getPixel(x, y + 1).r - gray.getPixel(x, y - 1).r).abs();
        if (gx + gy > threshold) {
          out.setPixelRgba(x, y, 22, 18, 14, 255);
          if (x + 1 < out.width) out.setPixelRgba(x + 1, y, 22, 18, 14, 255);
          if (y + 1 < out.height) out.setPixelRgba(x, y + 1, 22, 18, 14, 255);
        }
      }
    }
    return out;
  }

  static img.Image stylizeWithBackgroundRemoval(img.Image src) {
    var work = squareCrop(src);
    final longSide = math.max(work.width, work.height);
    if (longSide > 640) {
      final scale = 640 / longSide;
      work = img.copyResize(
        work,
        width: (work.width * scale).round(),
        height: (work.height * scale).round(),
        interpolation: img.Interpolation.average,
      );
    }

    final masked = removeBackground(work, threshold: 52);
    if (hasEnoughSubject(masked)) {
      work = applyPixarBackground(masked);
    }

    // Сильный cartoon look
    work = img.gaussianBlur(work, radius: 2);
    work = img.adjustColor(
      work,
      saturation: 1.75,
      contrast: 1.35,
      brightness: 1.08,
    );
    work = posterize(work, levels: 5);
    work = boldOutline(work, threshold: 42);
    work = img.adjustColor(work, saturation: 1.25, contrast: 1.1);

    return img.copyResize(
      work,
      width: outputSize,
      height: outputSize,
      interpolation: img.Interpolation.cubic,
    );
  }
}
