import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:convert';

import '../utils/feature_flags.dart';

/// Один пункт фазы из JSON
class _PhaseItem {
  final bool done;
  final String text;
  _PhaseItem({required this.done, required this.text});
  factory _PhaseItem.fromJson(Map<String, dynamic> j) {
    return _PhaseItem(
      done: j['done'] as bool? ?? false,
      text: j['text'] as String? ?? '',
    );
  }
}

/// Одна фаза из JSON
class _Phase {
  final int id;
  final String title;
  final String subtitle;
  final List<_PhaseItem> items;
  _Phase({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.items,
  });
  factory _Phase.fromJson(Map<String, dynamic> j) {
    final list = j['items'] as List<dynamic>? ?? [];
    return _Phase(
      id: j['id'] as int? ?? 0,
      title: j['title'] as String? ?? '',
      subtitle: j['subtitle'] as String? ?? '',
      items: list.map((e) => _PhaseItem.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
    );
  }
}

/// Экран «Фазы разработки» — данные из assets/phases.json
class PhasesScreen extends StatelessWidget {
  const PhasesScreen({super.key});

  static Future<List<_Phase>> _loadPhases() async {
    final str = await rootBundle.loadString('assets/phases.json');
    final map = json.decode(str) as Map<String, dynamic>;
    final list = map['phases'] as List<dynamic>? ?? [];
    return list.map((e) => _Phase.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }

  @override
  Widget build(BuildContext context) {
    // Только белый список / тестовые аккаунты.
    if (!FeatureFlags.showIncompleteFeaturesWatch(context)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) Navigator.of(context).maybePop();
      });
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Фазы разработки'),
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Colors.white,
      ),
      body: FutureBuilder<List<_Phase>>(
        future: _loadPhases(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Не удалось загрузить данные: ${snapshot.error}',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final phases = snapshot.data!;
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: phases.length,
            itemBuilder: (context, index) {
              final phase = phases[index];
              return Card(
                margin: const EdgeInsets.only(bottom: 16),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Фаза ${phase.id}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              phase.title,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (phase.subtitle.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            phase.subtitle,
                            style: TextStyle(
                              fontSize: 13,
                              color: Theme.of(context).colorScheme.onSurface.withOpacity(0.7),
                            ),
                          ),
                        ),
                      const SizedBox(height: 12),
                      ...phase.items.map((item) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                item.done ? Icons.check_circle : Icons.radio_button_unchecked,
                                size: 22,
                                color: item.done
                                    ? Colors.green
                                    : Theme.of(context).colorScheme.onSurface.withOpacity(0.5),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  item.text,
                                  style: TextStyle(
                                    fontSize: 14,
                                    decoration: item.done ? TextDecoration.lineThrough : null,
                                    color: item.done
                                        ? Theme.of(context).colorScheme.onSurface.withOpacity(0.6)
                                        : null,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
