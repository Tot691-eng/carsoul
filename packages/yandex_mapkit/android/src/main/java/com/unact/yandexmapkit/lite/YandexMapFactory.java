package com.unact.yandexmapkit.lite;

import android.content.Context;

import androidx.annotation.NonNull;

import java.util.Map;

import com.yandex.mapkit.MapKitFactory;

import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.StandardMessageCodec;
import io.flutter.plugin.platform.PlatformView;
import io.flutter.plugin.platform.PlatformViewFactory;

public class YandexMapFactory extends PlatformViewFactory {
  private final BinaryMessenger messenger;
  private final InitLite.LifecycleProvider lifecycleProvider;

  public YandexMapFactory(BinaryMessenger messenger, InitLite.LifecycleProvider lifecycleProvider) {
    super(StandardMessageCodec.INSTANCE);
    this.messenger = messenger;
    this.lifecycleProvider = lifecycleProvider;
  }

  @NonNull
  @Override
  @SuppressWarnings({"unchecked"})
  public PlatformView create(Context context, int id, Object args) {
    // Карта может создаться до onAttachedToActivity. Фоновый engine сюда не заходит.
    MapKitFactory.initialize(context.getApplicationContext());
    return new YandexMapController(id, context, messenger, (Map<String, Object>) args, lifecycleProvider);
  }
}
