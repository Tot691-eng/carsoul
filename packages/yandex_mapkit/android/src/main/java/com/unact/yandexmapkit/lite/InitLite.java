package com.unact.yandexmapkit.lite;

import android.content.Context;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.lifecycle.Lifecycle;

import com.unact.yandexmapkit.Init;
import com.yandex.mapkit.MapKitFactory;


import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding;
import io.flutter.embedding.engine.plugins.lifecycle.FlutterLifecycleAdapter;
import io.flutter.plugin.common.BinaryMessenger;

public class InitLite extends Init {
  private static final String VIEW_TYPE = "yandex_mapkit/yandex_map";

  /** Сколько UI-engine сейчас держат MapKit в onStart. */
  private static int startedEngines = 0;

  @Nullable private Lifecycle lifecycle;
  @Nullable private Context appContext;
  private boolean mapKitReady = false;
  private boolean activityStarted = false;

  public void onAttachedToEngine(FlutterPlugin.FlutterPluginBinding binding) {
    appContext = binding.getApplicationContext();
    // MapKit не поднимаем здесь: фоновый engine WorkManager/FCM не имеет Activity
    // и не должен грузить нативные библиотеки на главном потоке.

    BinaryMessenger messenger = binding.getBinaryMessenger();
    binding.getPlatformViewRegistry().registerViewFactory(
        VIEW_TYPE,
        new YandexMapFactory(messenger, new LifecycleProvider())
    );
  }

  public void onDetachedFromEngine(@NonNull FlutterPlugin.FlutterPluginBinding binding) {}

  public void onAttachedToActivity(@NonNull ActivityPluginBinding binding) {
    lifecycle = FlutterLifecycleAdapter.getActivityLifecycle(binding);
    ensureMapKit();
    if (!activityStarted) {
      activityStarted = true;
      startedEngines++;
      if (startedEngines == 1) {
        MapKitFactory.getInstance().onStart();
      }
    }
  }

  public void onDetachedFromActivityForConfigChanges() {
    onDetachedFromActivity();
  }

  public void onReattachedToActivityForConfigChanges(@NonNull ActivityPluginBinding binding) {
    onAttachedToActivity(binding);
  }

  public void onDetachedFromActivity() {
    lifecycle = null;
    if (!activityStarted) return;
    activityStarted = false;
    startedEngines--;
    if (startedEngines <= 0) {
      startedEngines = 0;
      if (mapKitReady) {
        MapKitFactory.getInstance().onStop();
      }
    }
  }

  private void ensureMapKit() {
    if (mapKitReady || appContext == null) return;
    MapKitFactory.initialize(appContext);
    mapKitReady = true;
  }

  public class LifecycleProvider {
    @Nullable
    public Lifecycle getLifecycle() {
      return lifecycle;
    }
  }
}
