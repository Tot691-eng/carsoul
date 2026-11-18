import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/shop_listing.dart';

class AddShopListingScreen extends StatefulWidget {
  final ShopListing? editing;

  const AddShopListingScreen({super.key, this.editing});

  @override
  State<AddShopListingScreen> createState() => _AddShopListingScreenState();
}

class _AddShopListingScreenState extends State<AddShopListingScreen> {
  final _titleController = TextEditingController();
  final _priceController = TextEditingController();
  final _descController = TextEditingController();
  final List<File> _images = [];
  bool _saving = false;
  List<String> _previousImagePaths = const [];
  String _kind = ShopListing.kindSale;
  String _category = ShopListing.categoryPart;

  bool get _isEditing => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    if (e != null) {
      _titleController.text = e.title;
      _priceController.text = e.priceLabel;
      _descController.text = e.description;
      final norm = ShopListing.normalizeKindCategory(
        rawKind: e.kind,
        rawCategory: e.category,
      );
      _kind = norm.kind;
      _category = norm.category;
      _previousImagePaths = List<String>.from(e.imagePaths);
      for (final path in e.imagePaths) {
        final f = File(path);
        if (f.existsSync()) _images.add(f);
      }
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _priceController.dispose();
    _descController.dispose();
    super.dispose();
  }

  void _pushSnack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _showPhotoSourceSheet() async {
    if (_saving) return;
    if (_images.length >= 3) {
      _pushSnack('Можно до 3 фото.');
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Выбрать из галереи'),
              onTap: () {
                Navigator.pop(ctx);
                _pickFromGallery();
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Сфотографировать'),
              onTap: () {
                Navigator.pop(ctx);
                _pickFromCamera();
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<bool> _ensureCameraPermission() async {
    final r = await Permission.camera.request();
    return r.isGranted;
  }

  Future<bool> _ensureGalleryPermission() async {
    final st = await Permission.photos.status;
    if (st.isGranted) return true;
    final r = await Permission.photos.request();
    if (r.isGranted) return true;
    final legacy = await Permission.storage.request();
    return legacy.isGranted;
  }

  Future<void> _pickFromGallery() async {
    if (_saving) return;
    if (_images.length >= 3) {
      _pushSnack('Можно до 3 фото.');
      return;
    }
    if (!await _ensureGalleryPermission()) {
      _pushSnack('Нужен доступ к фото.');
      return;
    }
    final picker = ImagePicker();
    final picked = await picker.pickMultiImage(
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 88,
    );
    if (picked.isEmpty || !mounted) return;
    final remain = 3 - _images.length;
    setState(() => _images.addAll(picked.take(remain).map((x) => File(x.path))));
  }

  Future<void> _pickFromCamera() async {
    if (_saving) return;
    if (_images.length >= 3) {
      _pushSnack('Можно до 3 фото.');
      return;
    }
    if (!await _ensureCameraPermission()) {
      _pushSnack('Нужен доступ к камере.');
      return;
    }
    final picker = ImagePicker();
    final x = await picker.pickImage(
      source: ImageSource.camera,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 88,
    );
    if (x == null || !mounted) return;
    setState(() => _images.add(File(x.path)));
  }

  Future<List<String>> _persistImages({required List<String> pathsToRemoveIfReplaced}) async {
    final dir = await getApplicationDocumentsDirectory();
    final baseDir = Directory('${dir.path}/my_garage/shop');
    if (!await baseDir.exists()) {
      await baseDir.create(recursive: true);
    }
    final out = <String>[];
    for (final f in _images) {
      final name = 'shop_${DateTime.now().millisecondsSinceEpoch}_${out.length}.jpg';
      final dest = File('${baseDir.path}/$name');
      await dest.writeAsBytes(await f.readAsBytes(), flush: true);
      out.add(dest.path);
    }
    for (final old in pathsToRemoveIfReplaced) {
      if (out.contains(old)) continue;
      try {
        final of = File(old);
        if (await of.exists()) await of.delete();
      } catch (_) {}
    }
    return out;
  }

  Future<void> _save() async {
    if (_saving) return;
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      _pushSnack('Укажите название.');
      return;
    }
    setState(() => _saving = true);
    try {
      final paths = await _persistImages(
        pathsToRemoveIfReplaced: _isEditing ? _previousImagePaths : const [],
      );
      final listing = _isEditing
          ? widget.editing!.copyWith(
              title: title,
              priceLabel: _priceController.text.trim(),
              description: _descController.text.trim(),
              kind: _kind,
              category: _category,
              imagePaths: paths,
            )
          : ShopListing(
              id: DateTime.now().millisecondsSinceEpoch.toString(),
              createdAtIso: DateTime.now().toIso8601String(),
              title: title,
              description: _descController.text.trim(),
              priceLabel: _priceController.text.trim(),
              kind: _kind,
              category: _category,
              imagePaths: paths,
            );
      if (!mounted) return;
      Navigator.of(context).pop(listing);
    } catch (e) {
      _pushSnack('Не удалось сохранить: $e');
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Редактировать объявление' : 'Новое объявление'),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: Text(
              _isEditing ? 'Сохранить' : 'Разместить',
              style: TextStyle(
                color: _saving ? cs.onSurface.withOpacity(0.4) : cs.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Тип', style: TextStyle(fontWeight: FontWeight.w700, color: cs.onSurface.withOpacity(0.75))),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Продаю'),
                  selected: _kind == ShopListing.kindSale,
                  onSelected: _saving ? null : (_) => setState(() => _kind = ShopListing.kindSale),
                ),
                ChoiceChip(
                  label: const Text('Куплю'),
                  selected: _kind == ShopListing.kindWanted,
                  onSelected: _saving ? null : (_) => setState(() => _kind = ShopListing.kindWanted),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text('Категория', style: TextStyle(fontWeight: FontWeight.w700, color: cs.onSurface.withOpacity(0.75))),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final cat in [
                  ShopListing.categoryPart,
                  ShopListing.categoryAccessory,
                  ShopListing.categoryCar,
                  ShopListing.categoryService,
                ])
                  ChoiceChip(
                    label: Text(ShopListing.categoryTitleRu(cat)),
                    selected: _category == cat,
                    onSelected: _saving ? null : (_) => setState(() => _category = cat),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _titleController,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Название',
                hintText: 'Напр. тормозные колодки передние',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _priceController,
              keyboardType: TextInputType.text,
              decoration: InputDecoration(
                labelText: 'Цена',
                hintText: '15 000 руб., договорная, бесплатно…',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 96,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: 3,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, i) {
                  final has = i < _images.length;
                  return GestureDetector(
                    onTap: _saving
                        ? null
                        : () {
                            if (has) {
                              setState(() => _images.removeAt(i));
                            } else {
                              _showPhotoSourceSheet();
                            }
                          },
                    child: Container(
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(
                        color: cs.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.black.withOpacity(0.08)),
                      ),
                      clipBehavior: Clip.antiAlias,
                      alignment: Alignment.center,
                      child: has
                          ? Stack(
                              fit: StackFit.expand,
                              children: [
                                Image.file(_images[i], fit: BoxFit.cover),
                                Positioned(
                                  right: 6,
                                  top: 6,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: Colors.black.withOpacity(0.55),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    padding: const EdgeInsets.all(4),
                                    child: const Icon(Icons.close, size: 16, color: Colors.white),
                                  ),
                                ),
                              ],
                            )
                          : Icon(Icons.add_photo_alternate_outlined, color: cs.primary),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _descController,
              minLines: 4,
              maxLines: 10,
              decoration: InputDecoration(
                labelText: 'Описание',
                hintText: 'Состояние, совместимость, контакты…',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Фото не обязательны. Тап по «+» — добавить; по фото — удалить.',
              style: TextStyle(color: cs.onSurface.withOpacity(0.55), fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
