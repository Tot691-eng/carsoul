import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../services/avatar_manager.dart';
import '../ui/hub_theme.dart';

/// PNG-иллюстрации настроения или персональный мультяшный аватар машины.
class MoodCarIllustration extends StatefulWidget {
  const MoodCarIllustration({
    super.key,
    required this.moodKey,
    this.height = 96,
    this.carId,
  });

  final String moodKey;
  final double height;
  final int? carId;

  static String assetForKey(String moodKey) {
    switch (moodKey.trim().toLowerCase()) {
      case 'joyful':
        return 'assets/mood/mood_joyful.png';
      case 'calm':
        return 'assets/mood/mood_calm.png';
      case 'tired':
        return 'assets/mood/mood_tired.png';
      case 'alert':
        return 'assets/mood/mood_alert.png';
      case 'sleepy':
      default:
        return 'assets/mood/mood_sleepy.png';
    }
  }

  @override
  State<MoodCarIllustration> createState() => _MoodCarIllustrationState();
}

class _MoodCarIllustrationState extends State<MoodCarIllustration> {
  String? _customPath;
  int _loadToken = 0;

  @override
  void initState() {
    super.initState();
    _loadCustom();
  }

  @override
  void didUpdateWidget(covariant MoodCarIllustration oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.carId != widget.carId ||
        oldWidget.moodKey != widget.moodKey) {
      _loadCustom();
    }
  }

  Future<void> _loadCustom() async {
    final carId = widget.carId;
    if (carId == null || carId <= 0) {
      if (mounted) setState(() => _customPath = null);
      return;
    }
    final token = ++_loadToken;
    final path =
        await AvatarManager.getMoodAvatarPath(carId, widget.moodKey);
    if (!mounted || token != _loadToken) return;
    setState(() => _customPath = path);
  }

  int _cachePx(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return (widget.height * dpr).round().clamp(120, 720);
  }

  Widget _image(int cache, {Key? key}) {
    final custom = _customPath;
    if (custom != null) {
      return Image.file(
        File(custom),
        key: key ?? ValueKey('file_$custom'),
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        cacheHeight: cache,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => _fallbackAsset(cache),
      );
    }
    return _fallbackAsset(cache);
  }

  Widget _fallbackAsset(int cache) {
    return Image.asset(
      MoodCarIllustration.assetForKey(widget.moodKey),
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      cacheHeight: cache,
      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cache = _cachePx(context);
    final dark = Theme.of(context).brightness == Brightness.dark;

    return SizedBox(
      height: widget.height,
      width: double.infinity,
      child: dark
          ? _DarkSoftEdgeCar(
              bg: HubTheme.pageOf(context),
              imageBuilder: () => _image(cache),
            )
          : _image(cache),
    );
  }
}

/// В тёмной теме у PNG часто грубый светлый контур — смягчаем краем под фон.
class _DarkSoftEdgeCar extends StatelessWidget {
  const _DarkSoftEdgeCar({
    required this.bg,
    required this.imageBuilder,
  });

  final Color bg;
  final Widget Function() imageBuilder;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      alignment: Alignment.center,
      children: [
        // Размытый ореол цвета фона — убирает «пилу» по краю PNG.
        IgnorePointer(
          child: ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 7, sigmaY: 7),
            child: Opacity(
              opacity: 0.5,
              child: ColorFiltered(
                colorFilter: ColorFilter.mode(bg, BlendMode.srcATop),
                child: imageBuilder(),
              ),
            ),
          ),
        ),
        // Основная картинка с мягким растворением по периметру.
        ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (bounds) {
            return RadialGradient(
              center: Alignment.center,
              radius: 0.94,
              colors: const [
                Color(0xFFFFFFFF),
                Color(0xFFFFFFFF),
                Color(0x00FFFFFF),
              ],
              stops: const [0.0, 0.76, 1.0],
            ).createShader(bounds);
          },
          child: imageBuilder(),
        ),
        // Финальный виньет цветом страницы — без контрастной белой кромки.
        IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment.center,
                radius: 1.0,
                colors: [
                  Colors.transparent,
                  Colors.transparent,
                  bg.withValues(alpha: 0.28),
                  bg.withValues(alpha: 0.78),
                ],
                stops: const [0.0, 0.58, 0.84, 1.0],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
