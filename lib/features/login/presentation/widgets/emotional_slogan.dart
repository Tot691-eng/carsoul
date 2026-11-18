import 'package:flutter/material.dart';
import '../../data/phrase_repository.dart';

/// Эмоциональная фраза на экране входа: появляется с анимацией, не перекрывает поля ввода.
class EmotionalSlogan extends StatefulWidget {
  /// Отступ снизу от фразы до следующего элемента (например, поля email).
  final double bottomMargin;

  const EmotionalSlogan({super.key, this.bottomMargin = 16});

  @override
  State<EmotionalSlogan> createState() => _EmotionalSloganState();
}

class _EmotionalSloganState extends State<EmotionalSlogan>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeIn;

  String _phrase = '';
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _fadeIn = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );
    _loadAndShow();
  }

  Future<void> _loadAndShow() async {
    final carName = await PhraseRepository.getCarName();
    final phrase = await PhraseRepository.instance.getRandomPhrase(
      carName: carName,
    );
    if (mounted) {
      setState(() {
        _phrase = phrase;
        _ready = true;
      });
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // На экране логина больше не показываем отдельный цветной блок,
    // чтобы не отвлекать от полей ввода. Оставляем только отступ.
    return SizedBox(height: widget.bottomMargin);
  }
}
