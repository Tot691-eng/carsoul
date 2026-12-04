import 'package:flutter/material.dart';

import '../local_store.dart';
import '../ui/hub_theme.dart';

/// Три вводных слайда перед первым входом — паритет Android AppIntroScreen.
class AppIntroScreen extends StatefulWidget {
  const AppIntroScreen({super.key, required this.onFinished});

  final VoidCallback onFinished;

  @override
  State<AppIntroScreen> createState() => _AppIntroScreenState();
}

class _AppIntroScreenState extends State<AppIntroScreen> {
  final _page = PageController();
  int _index = 0;

  static const _slides = [
    (
      'Диалог с машиной',
      'Car Soul связывает чат, телематику и сервисные данные в один поток. '
          'Машина отвечает с учётом характера, настроения и пробега — '
          'от спокойных напоминаний до живых реплик в стиле вашего авто.',
      Icons.chat_bubble_outline_rounded,
      'Технический слой',
    ),
    (
      'Карта, трек, сервис',
      'GPS и трек за час, сутки или неделю. Датчики, зажигание, пробег. '
          'Подбор запчастей. Расходы, история обслуживания, '
          'SOS и геозоны — всё в одном интерфейсе, без переключения между сервисами.',
      Icons.map_outlined,
      'Функции',
    ),
    (
      'Связь, которая крепнет',
      'Каждая поездка, забота о машине и разговор в чате оставляют след в вашей общей истории. '
          'Со временем авто узнаёт ваш ритм — напомнит о сервисе, '
          'предложит маршрут на выходные, поделится свежей автоновостью.',
      Icons.favorite_border_rounded,
      'Связь',
    ),
  ];

  Future<void> _complete() async {
    await LocalStore.saveAppIntroCompleted(true);
    if (!mounted) return;
    widget.onFinished();
  }

  void _next() {
    if (_index >= _slides.length - 1) {
      _complete();
      return;
    }
    _page.nextPage(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  void _skip() => _complete();

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final muted = HubTheme.mutedTextOf(context);
    final text = HubTheme.textOf(context);
    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _skip,
                child: Text('Пропустить', style: TextStyle(color: muted)),
              ),
            ),
            Image.asset(
              'assets/logo_carsoul.png',
              height: 48,
              errorBuilder: (_, __, ___) => const Text(
                'Car Soul',
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                  color: HubTheme.primary,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Автомобиль с душой и данными',
              style: TextStyle(color: muted, fontSize: 15),
            ),
            Expanded(
              child: PageView.builder(
                controller: _page,
                itemCount: _slides.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (context, i) {
                  final s = _slides[i];
                  return SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 28,
                      vertical: 20,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 112,
                          height: 112,
                          decoration: BoxDecoration(
                            color: HubTheme.softFill,
                            borderRadius: BorderRadius.circular(28),
                            border: Border.all(
                              color: HubTheme.hairlineOf(context),
                            ),
                          ),
                          child: Icon(s.$3, size: 52, color: HubTheme.primary),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: HubTheme.softFill,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: HubTheme.hairlineOf(context),
                            ),
                          ),
                          child: Text(
                            s.$4,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.4,
                              color: muted,
                            ),
                          ),
                        ),
                        const SizedBox(height: 22),
                        Text(
                          s.$1,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                            color: text,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          s.$2,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 16,
                            height: 1.5,
                            color: muted,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                _slides.length,
                (i) => AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: _index == i ? 22 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: _index == i
                        ? HubTheme.primary
                        : HubTheme.softFill,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _next,
                  style: FilledButton.styleFrom(
                    backgroundColor: HubTheme.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    _index >= _slides.length - 1 ? 'Начать' : 'Далее',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
