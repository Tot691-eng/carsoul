import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../session.dart';
import '../ui/hub_theme.dart';

/// Объявление в магазин гаража (sale/wanted + категория, до 3 фото).
class AddShopListingScreen extends StatefulWidget {
  const AddShopListingScreen({super.key});

  @override
  State<AddShopListingScreen> createState() => _AddShopListingScreenState();
}

class _AddShopListingScreenState extends State<AddShopListingScreen> {
  final _title = TextEditingController();
  final _price = TextEditingController();
  final _desc = TextEditingController();
  final _picker = ImagePicker();
  final List<XFile> _images = [];
  bool _saving = false;
  String _kind = 'sale';
  String _category = 'part';

  static const _kinds = [('sale', 'Продаю'), ('wanted', 'Куплю')];
  static const _cats = [
    ('part', 'Запчасть'),
    ('accessory', 'Аксессуар'),
    ('car', 'Автомобиль'),
    ('service', 'Услуга'),
  ];

  @override
  void dispose() {
    _title.dispose();
    _price.dispose();
    _desc.dispose();
    super.dispose();
  }

  void _snack(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _pick() async {
    if (_saving) return;
    if (_images.length >= 3) {
      _snack('Можно до 3 фото.');
      return;
    }
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Галерея'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Камера'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    try {
      final file = await _picker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1600,
      );
      if (file == null || !mounted) return;
      setState(() => _images.add(file));
    } catch (e) {
      _snack('Не удалось выбрать фото: $e');
    }
  }

  Future<void> _publish() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      _snack('Укажите название.');
      return;
    }
    setState(() => _saving = true);
    final api = context.read<Session>().api;
    try {
      final urls = <String>[];
      for (var i = 0; i < _images.length; i++) {
        final bytes = await _images[i].readAsBytes();
        final name = _images[i].name.isNotEmpty
            ? _images[i].name
            : 'listing_$i.jpg';
        urls.add(
          await api.uploadMediaBytes(
            bytes,
            filename: name,
            purpose: 'posts',
          ),
        );
      }
      await api.createMarketplaceListing(
        title: title,
        description: _desc.text.trim(),
        priceLabel: _price.text.trim().isEmpty
            ? 'Договорная'
            : _price.text.trim(),
        kind: _kind,
        category: _category,
        photos: urls,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      _snack('Не удалось создать объявление: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _chipRow({
    required List<(String, String)> items,
    required String selected,
    required ValueChanged<String> onSelect,
  }) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (id, label) in items)
          ChoiceChip(
            label: Text(label),
            selected: selected == id,
            onSelected: (_) => onSelect(id),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        backgroundColor: HubTheme.pageOf(context),
        surfaceTintColor: Colors.transparent,
        title: const Text('Новое объявление'),
        actions: [
          TextButton(
            onPressed: _saving ? null : _publish,
            child: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Опубликовать'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          Text('Тип', style: TextStyle(color: HubTheme.mutedTextOf(context))),
          _chipRow(
            items: _kinds,
            selected: _kind,
            onSelect: (v) => setState(() => _kind = v),
          ),
          const SizedBox(height: 10),
          Text(
            'Категория',
            style: TextStyle(color: HubTheme.mutedTextOf(context)),
          ),
          _chipRow(
            items: _cats,
            selected: _category,
            onSelect: (v) => setState(() => _category = v),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _title,
            decoration: const InputDecoration(
              labelText: 'Название',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _price,
            decoration: const InputDecoration(
              labelText: 'Цена',
              hintText: '15 000 ₽ или Договорная',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _desc,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Описание',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Фото (до 3, необязательно)',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: HubTheme.textOf(context),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < _images.length; i++)
                Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: FutureBuilder(
                        future: _images[i].readAsBytes(),
                        builder: (ctx, snap) {
                          if (!snap.hasData) {
                            return Container(
                              width: 96,
                              height: 96,
                              color: Colors.black12,
                            );
                          }
                          return Image.memory(
                            snap.data!,
                            width: 96,
                            height: 96,
                            fit: BoxFit.cover,
                          );
                        },
                      ),
                    ),
                    Positioned(
                      right: 0,
                      top: 0,
                      child: IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.black54,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.all(4),
                          minimumSize: const Size(28, 28),
                        ),
                        onPressed: _saving
                            ? null
                            : () => setState(() => _images.removeAt(i)),
                      ),
                    ),
                  ],
                ),
              if (_images.length < 3)
                InkWell(
                  onTap: _pick,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: HubTheme.hairlineOf(context)),
                      color: HubTheme.panelOf(context),
                    ),
                    child: const Icon(Icons.add_a_photo_outlined,
                        color: HubTheme.primary),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
