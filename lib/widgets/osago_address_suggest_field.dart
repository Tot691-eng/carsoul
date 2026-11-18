import 'dart:async';

import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../ui/hub_theme.dart';

/// Подсказки адреса при вводе — как в Polis / Сравни / Тинькофф.
class OsagoAddressSuggestField extends StatefulWidget {
  final TextEditingController controller;
  final ApiService api;
  final ValueChanged<Map<String, dynamic>?> onSelected;
  final Map<String, dynamic>? selectedData;

  const OsagoAddressSuggestField({
    super.key,
    required this.controller,
    required this.api,
    required this.onSelected,
    this.selectedData,
  });

  @override
  State<OsagoAddressSuggestField> createState() =>
      _OsagoAddressSuggestFieldState();
}

class _OsagoAddressSuggestFieldState extends State<OsagoAddressSuggestField> {
  Timer? _debounce;
  int _seq = 0;
  bool _loading = false;
  List<Map<String, dynamic>> _items = const [];

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _onChanged(String raw) {
    final q = raw.trim();
    // Не сбрасываем выбранный адрес при программной подстановке того же текста.
    final selected = widget.selectedData;
    if (selected != null) {
      final house = '${selected['house'] ?? ''}'.trim();
      if (q.length >= 8 && house.isNotEmpty) {
        // Пользователь начал править — сбросим только если текст заметно другой.
        final city = '${selected['city'] ?? ''}'.trim();
        final street = '${selected['street'] ?? ''}'.trim();
        final looksSame = (city.isEmpty || q.contains(city)) &&
            (street.isEmpty || q.contains(street)) &&
            q.contains(house);
        if (looksSame) {
          _debounce?.cancel();
          return;
        }
      }
    }
    widget.onSelected(null);
    _debounce?.cancel();
    if (q.length < 4) {
      setState(() {
        _items = const [];
        _loading = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 450), () => _search(q));
  }

  Future<void> _search(String q) async {
    final seq = ++_seq;
    setState(() => _loading = true);
    try {
      final items = await widget.api.suggestPolisAddress(q);
      if (!mounted || seq != _seq) return;
      setState(() {
        _items = items;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _items = const [];
        _loading = false;
      });
    }
  }

  void _pick(Map<String, dynamic> item) {
    final value = '${item['value'] ?? ''}'.trim();
    final data = item['data'];
    widget.controller.text = value;
    widget.controller.selection = TextSelection.collapsed(offset: value.length);
    widget.onSelected(data is Map ? Map<String, dynamic>.from(data) : null);
    setState(() => _items = const []);
    FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final picked = widget.selectedData != null;
    final hasHouse = '${widget.selectedData?['house'] ?? ''}'.trim().isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: widget.controller,
            maxLines: 2,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              labelText: 'Адрес регистрации',
              hintText: 'Начните вводить: город, улица, дом',
              border: const OutlineInputBorder(),
              isDense: true,
              suffixIcon: _loading
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : Icon(
                      picked ? Icons.check_circle : Icons.location_on_outlined,
                      color: picked
                          ? (hasHouse ? Colors.green : Colors.orange)
                          : Colors.grey,
                    ),
            ),
            onChanged: _onChanged,
            validator: (v) {
              if ((v ?? '').trim().length < 8) {
                return 'Выберите адрес из списка подсказок';
              }
              if (!picked) {
                return 'Нажмите на подсказку ниже — так адрес примет Polis';
              }
              return null;
            },
          ),
          const SizedBox(height: 4),
          Text(
            picked
                ? (hasHouse
                    ? 'Адрес выбран из справочника'
                    : 'Выберите вариант с номером дома')
                : 'Начните вводить город, улицу и дом. Можно дописать «кв 10». '
                    'Квартиру также есть отдельным полем ниже.',
            style: TextStyle(fontSize: 12, color: HubTheme.mutedTextOf(context), height: 1.35),
          ),
          if (_items.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 6),
              decoration: BoxDecoration(
                border: Border.all(color: Colors.grey.shade300),
                borderRadius: BorderRadius.circular(8),
                color: Colors.white,
              ),
              constraints: const BoxConstraints(maxHeight: 240),
              child: ListView.separated(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                itemCount: _items.length,
                separatorBuilder: (_, __) => Divider(height: 1, color: Colors.grey.shade200),
                itemBuilder: (context, i) {
                  final item = _items[i];
                  final title = '${item['value'] ?? ''}'.trim();
                  final hasHouseItem = item['has_house'] == true;
                  return ListTile(
                    dense: true,
                    title: Text(title, style: const TextStyle(fontSize: 14, height: 1.3)),
                    trailing: hasHouseItem
                        ? const Icon(Icons.home_outlined, size: 18)
                        : Text(
                            'без дома',
                            style: TextStyle(fontSize: 11, color: Colors.orange.shade800),
                          ),
                    onTap: () => _pick(item),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
