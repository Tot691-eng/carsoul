import 'dart:async';

import 'package:flutter/material.dart';

/// Элемент справочника: [value] уходит в поле, [label] показывается в списке.
class VehicleCatalogPickItem {
  final String value;
  final String label;

  const VehicleCatalogPickItem({required this.value, String? label})
      : label = label ?? value;
}

/// Поиск и выбор из списка (марка / модель / поколение / год).
/// Список грузится один раз, поиск фильтрует локально (без лагов на каждый символ).
Future<String?> showVehicleCatalogPicker({
  required BuildContext context,
  required String title,
  required Future<List<String>> Function(String query) loadItems,
  String? current,
  String searchHint = 'Поиск…',
  bool allowCustom = true,
}) async {
  return showVehicleCatalogPickerItems(
    context: context,
    title: title,
    loadItems: (q) async {
      final list = await loadItems(q);
      return list.map((e) => VehicleCatalogPickItem(value: e)).toList();
    },
    current: current,
    searchHint: searchHint,
    allowCustom: allowCustom,
  );
}

Future<String?> showVehicleCatalogPickerItems({
  required BuildContext context,
  required String title,
  required Future<List<VehicleCatalogPickItem>> Function(String query) loadItems,
  String? current,
  String searchHint = 'Поиск…',
  bool allowCustom = true,
}) async {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) {
      return _VehicleCatalogPickerSheet(
        title: title,
        loadItems: loadItems,
        current: current,
        searchHint: searchHint,
        allowCustom: allowCustom,
      );
    },
  );
}

class _VehicleCatalogPickerSheet extends StatefulWidget {
  final String title;
  final Future<List<VehicleCatalogPickItem>> Function(String query) loadItems;
  final String? current;
  final String searchHint;
  final bool allowCustom;

  const _VehicleCatalogPickerSheet({
    required this.title,
    required this.loadItems,
    this.current,
    required this.searchHint,
    required this.allowCustom,
  });

  @override
  State<_VehicleCatalogPickerSheet> createState() =>
      _VehicleCatalogPickerSheetState();
}

class _VehicleCatalogPickerSheetState extends State<_VehicleCatalogPickerSheet> {
  final _query = TextEditingController();
  List<VehicleCatalogPickItem> _all = const [];
  List<VehicleCatalogPickItem> _items = const [];
  bool _loading = true;
  String? _error;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // Один сетевой запрос без query — дальше фильтр в памяти.
      final list = await widget.loadItems('');
      if (!mounted) return;
      setState(() {
        _all = list;
        _items = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _onQueryChanged(String raw) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 180), () {
      if (!mounted) return;
      final q = raw.trim().toLowerCase();
      if (q.isEmpty) {
        setState(() => _items = _all);
        return;
      }
      setState(() {
        _items = _all
            .where(
              (e) =>
                  e.label.toLowerCase().contains(q) ||
                  e.value.toLowerCase().contains(q),
            )
            .toList();
      });
    });
  }

  void _submitCustom() {
    final v = _query.text.trim();
    if (v.isEmpty) return;
    Navigator.of(context).pop(v);
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height * 0.72;
    return SizedBox(
      height: h,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _query,
              autofocus: true,
              decoration: InputDecoration(
                hintText: widget.searchHint,
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(),
                isDense: true,
                suffixIcon: widget.allowCustom
                    ? IconButton(
                        tooltip: 'Своё значение',
                        onPressed: _submitCustom,
                        icon: const Icon(Icons.check),
                      )
                    : null,
              ),
              onChanged: _onQueryChanged,
              onSubmitted: (_) {
                if (widget.allowCustom) _submitCustom();
              },
            ),
          ),
          if (_loading)
            const Expanded(child: Center(child: CircularProgressIndicator()))
          else if (_error != null)
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(_error!, textAlign: TextAlign.center),
                ),
              ),
            )
          else if (_items.isEmpty)
            Expanded(
              child: Center(
                child: Text(
                  widget.allowCustom
                      ? 'Ничего не найдено — введите своё и нажмите ✓'
                      : 'Ничего не найдено',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else
            Expanded(
              child: ListView.separated(
                itemCount: _items.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, i) {
                  final item = _items[i];
                  final selected = widget.current != null &&
                      widget.current!.toLowerCase() == item.value.toLowerCase();
                  return ListTile(
                    title: Text(item.label),
                    trailing: selected
                        ? Icon(
                            Icons.check,
                            color: Theme.of(context).colorScheme.primary,
                          )
                        : null,
                    onTap: () => Navigator.of(context).pop(item.value),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
