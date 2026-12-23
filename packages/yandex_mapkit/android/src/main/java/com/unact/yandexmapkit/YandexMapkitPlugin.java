package com.unact.yandexmapkit;

import androidx.annotation.NonNull;

import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.embedding.engine.plugins.activity.ActivityAware;
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding;

/**
 * Каждый FlutterEngine получает свой Init.
 * Общий singleton ломал каналы и ронял процесс, когда WorkManager или FCM
 * поднимали второй engine и затем уничтожали его, пока открыта главная.
 */
public class YandexMapkitPlugin implements FlutterPlugin, ActivityAware {
  private final Init init = createInit();

  private static Init createInit() {
    try {
      Class<?> full = Class.forName("com.unact.yandexmapkit.full.InitFull");
      return (Init) full.getDeclaredConstructor().newInstance();
    } catch (Throwable ignored) {
      return new com.unact.yandexmapkit.lite.InitLite();
    }
  }

  @Override
  public void onAttachedToEngine(@NonNull FlutterPluginBinding binding) {
    init.onAttachedToEngine(binding);
  }

  @Override
  public void onDetachedFromEngine(@NonNull FlutterPluginBinding binding) {
    init.onDetachedFromEngine(binding);
  }

  @Override
  public void onAttachedToActivity(@NonNull ActivityPluginBinding binding) {
    init.onAttachedToActivity(binding);
  }

  @Override
  public void onDetachedFromActivityForConfigChanges() {
    init.onDetachedFromActivityForConfigChanges();
  }

  @Override
  public void onReattachedToActivityForConfigChanges(@NonNull ActivityPluginBinding binding) {
    init.onReattachedToActivityForConfigChanges(binding);
  }

  @Override
  public void onDetachedFromActivity() {
    init.onDetachedFromActivity();
  }
}
