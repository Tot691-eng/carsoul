import 'dart:async';

import 'package:flutter/material.dart';

import '../ui/hub_theme.dart';

class VehicleCatalogPickItem {
  const VehicleCatalogPickItem({required this.value, String? label})
      : label = label ?? value;

  final String value;
  final String label;
}

/// Поиск и выбор из справочника (как Android vehicle_catalog_picker).
Future<String?> showVehicleCatalogPicker({
  required BuildContext context,
  required String title,
  required Future<List<String>> Function(String query) loadItems,
  String? current,
  String searchHint = 'Поиск…',
  bool allowCustom = true,
}) {
  return showVehicleCatalogPickerItems(
    context: context,
    title: title,
    current: current,
    searchHint: searchHint,
    allowCustom: allowCustom,
    loadItems: (q) async {
      final list = await loadItems(q);
      return list.map((e) => VehicleCatalogPickItem(value: e)).toList();
    },
  );
}

Future<String?> showVehicleCatalogPickerItems({
  required BuildContext context,
  required String title,
  required Future<List<VehicleCatalogPickItem>> Function(String query)
      loadItems,
  String? current,
  String searchHint = 'Поиск…',
  bool allowCustom = true,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => _VehicleCatalogPickerSheet(
      title: title,
      loadItems: loadItems,
      current: current,
      searchHint: searchHint,
      allowCustom: allowCustom,
    ),
  );
}

class _VehicleCatalogPickerSheet extends StatefulWidget {
  const _VehicleCatalogPickerSheet({
    required this.title,
    required this.loadItems,
    required this.searchHint,
    required this.allowCustom,
    this.current,
  });

  final String title;
  final Future<List<VehicleCatalogPickItem>> Function(String query) loadItems;
  final String? current;
  final String searchHint;
  final bool allowCustom;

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
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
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
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Theme.of(context).colorScheme.error),
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: HubTheme.primary,
                        ),
                        onPressed: _loadInitial,
                        child: const Text('Повторить'),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else if (_items.isEmpty)
            Expanded(
              child: Center(
                child: Text(
                  widget.allowCustom
                      ? 'Ничего не найдено. Можно ввести своё значение выше.'
                      : 'Ничего не найдено.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: HubTheme.mutedTextOf(context)),
                ),
              ),
            )
          else
            Expanded(
              child: ListView.builder(
                itemCount: _items.length,
                itemBuilder: (context, i) {
                  final item = _items[i];
                  final selected = widget.current != null &&
                      widget.current!.trim() == item.value;
                  return ListTile(
                    title: Text(item.label),
                    trailing: selected
                        ? const Icon(Icons.check, color: HubTheme.primary)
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
