import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../utils/carsoul_distribution.dart';

/// Скачивание APK и вызов системного установщика (без браузера).
class AppApkDownloadService {
  AppApkDownloadService._();

  static const _minBytes = 5 * 1024 * 1024;
  static const _channel = MethodChannel('carsoul/package_info');

  static Future<({bool ok, String message})> downloadAndPromptInstall(
    String url, {
    void Function(double? progress)? onProgress,
  }) async {
    if (CarsoulDistribution.isPlayStore) {
      return (
        ok: false,
        message: 'В версии из Google Play обновления ставятся из магазина',
      );
    }
    if (!Platform.isAndroid) {
      return (ok: false, message: 'Обновление через APK только на Android');
    }
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !uri.hasScheme) {
      return (ok: false, message: 'Некорректная ссылка на APK');
    }

    final client = http.Client();
    try {
      onProgress?.call(0);
      final req = http.Request('GET', uri)
        ..headers['Cache-Control'] = 'no-cache'
        ..headers['Pragma'] = 'no-cache';
      final streamed = await client
          .send(req)
          .timeout(const Duration(minutes: 12));
      if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
        return (
          ok: false,
          message: 'Сервер ответил: ${streamed.statusCode}',
        );
      }

      final total = streamed.contentLength;
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/CarSoul-update.apk');
      if (await file.exists()) {
        await file.delete();
      }
      final sink = file.openWrite();
      var received = 0;
      await for (final chunk in streamed.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (total != null && total > 0) {
          onProgress?.call(received / total);
        }
      }
      await sink.flush();
      await sink.close();

      if (received < _minBytes || (total != null && received != total)) {
        return (
          ok: false,
          message: total == null
              ? 'Загрузка оборвалась ($received байт). Попробуйте ещё раз.'
              : 'Загрузка оборвалась ($received из $total байт). Попробуйте ещё раз.',
        );
      }
      if (!await _apkLooksComplete(file)) {
        return (
          ok: false,
          message: 'Скачанный файл повреждён. Попробуйте ещё раз.',
        );
      }
      onProgress?.call(1);

      try {
        await _channel.invokeMethod<void>('installApk', {'path': file.path});
      } on PlatformException catch (e) {
        return (
          ok: false,
          message: (e.message ?? '').trim().isNotEmpty
              ? e.message!
              : 'Не удалось открыть установку',
        );
      }
      return (ok: true, message: 'Подтвердите установку в системном окне');
    } on SocketException {
      return (ok: false, message: 'Нет сети или сервер недоступен');
    } catch (e) {
      return (ok: false, message: 'Ошибка загрузки: $e');
    } finally {
      client.close();
    }
  }

  /// ZIP начинается с PK и заканчивается каталогом. Обрезанный файл установщик
  /// называет недействительным пакетом.
  static Future<bool> _apkLooksComplete(File file) async {
    final length = await file.length();
    if (length < 22) return false;
    final raf = await file.open();
    try {
      final head = await raf.read(4);
      if (head.length < 2 || head[0] != 0x50 || head[1] != 0x4B) return false;
      final tailSize = length < 4096 ? length : 4096;
      await raf.setPosition(length - tailSize);
      final tail = await raf.read(tailSize);
      for (var i = tail.length - 22; i >= 0; i--) {
        if (tail[i] == 0x50 &&
            tail[i + 1] == 0x4B &&
            tail[i + 2] == 0x05 &&
            tail[i + 3] == 0x06) {
          return true;
        }
      }
      return false;
    } finally {
      await raf.close();
    }
  }
}
