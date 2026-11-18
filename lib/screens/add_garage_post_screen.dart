import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/garage_post.dart';
import '../models/saved_route.dart';
import '../models/garage_route_compose_result.dart';

class AddGaragePostScreen extends StatefulWidget {
  /// Если задан — экран редактирования существующего поста.
  final GaragePost? editing;

  /// Новый пост с маршрутом: обложка — карта трека, GPX уходит при публикации снаружи.
  final SavedRoute? composeRoute;
  final String? composeCoverPath;
  final String? composeInitialDescription;

  const AddGaragePostScreen({
    super.key,
    this.editing,
    this.composeRoute,
    this.composeCoverPath,
    this.composeInitialDescription,
  });

  @override
  State<AddGaragePostScreen> createState() => _AddGaragePostScreenState();
}

class _AddGaragePostScreenState extends State<AddGaragePostScreen> {
  final _descController = TextEditingController();
  /// Локальные пути или https URL.
  final List<String> _images = [];
  bool _saving = false;
  List<String> _previousImagePaths = const [];

  bool get _isEditing => widget.editing != null;

  bool get _isRouteCompose => widget.composeRoute != null;

  bool _isNetwork(String p) => p.startsWith('http://') || p.startsWith('https://');

  bool _isLockedRouteCover(int index) =>
      _isRouteCompose && index == 0 && _images.isNotEmpty;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    if (e != null) {
      _descController.text = e.description;
      _previousImagePaths = List<String>.from(e.imagePaths);
      for (final path in e.imagePaths) {
        if (_isNetwork(path)) {
          _images.add(path);
        } else {
          final f = File(path);
          if (f.existsSync()) _images.add(path);
        }
      }
    } else if (_isRouteCompose) {
      _descController.text = widget.composeInitialDescription?.trim() ?? '';
      final cover = widget.composeCoverPath?.trim();
      if (cover != null && cover.isNotEmpty && File(cover).existsSync()) {
        _images.add(cover);
      }
    }
  }

  @override
  void dispose() {
    _descController.dispose();
    super.dispose();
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

  void _pushSnack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _showPhotoSourceSheet() async {
    if (_saving) return;
    if (_images.length >= 5) {
      _pushSnack('Можно добавить максимум 5 фото.');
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

  Future<void> _pickFromGallery() async {
    if (_saving) return;
    if (_images.length >= 5) {
      _pushSnack('Можно добавить максимум 5 фото.');
      return;
    }
    if (!await _ensureGalleryPermission()) {
      _pushSnack('Нужен доступ к фото (разрешите в настройках).');
      return;
    }
    final picker = ImagePicker();
    final picked = await picker.pickMultiImage(
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 88,
    );
    if (picked.isEmpty || !mounted) return;
    final remain = 5 - _images.length;
    final take = picked.take(remain);
    setState(() {
      _images.addAll(take.map((x) => x.path));
    });
  }

  Future<void> _pickFromCamera() async {
    if (_saving) return;
    if (_images.length >= 5) {
      _pushSnack('Можно добавить максимум 5 фото.');
      return;
    }
    if (!await _ensureCameraPermission()) {
      _pushSnack('Нужен доступ к камере (разрешите в настройках).');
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
    setState(() => _images.add(x.path));
  }

  Future<List<String>> _persistLocalImages() async {
    final dir = await getApplicationDocumentsDirectory();
    final baseDir = Directory('${dir.path}/my_garage');
    if (!await baseDir.exists()) {
      await baseDir.create(recursive: true);
    }
    final out = <String>[];
    for (final path in _images) {
      if (_isNetwork(path)) {
        out.add(path);
        continue;
      }
      final f = File(path);
      final name = 'post_${DateTime.now().millisecondsSinceEpoch}_${out.length}.jpg';
      final dest = File('${baseDir.path}/$name');
      await dest.writeAsBytes(await f.readAsBytes(), flush: true);
      out.add(dest.path);
    }
    for (final old in _previousImagePaths) {
      if (_isNetwork(old)) continue;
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
    final desc = _descController.text.trim();
    if (_images.isEmpty) {
      _pushSnack('Добавьте хотя бы одно фото.');
      return;
    }
    setState(() => _saving = true);
    try {
      // Для remote-редактирования оставляем URL как есть; локальные — как пути.
      // Для локального режима копируем файлы в documents.
      final paths = (widget.editing?.isRemote == true)
          ? List<String>.from(_images)
          : await _persistLocalImages();
      if (_isRouteCompose) {
        final route = widget.composeRoute!;
        if (!mounted) return;
        Navigator.of(context).pop(
          GarageRouteComposeResult(
            description: desc,
            localImagePaths: paths,
            route: route,
          ),
        );
        return;
      }
      final post = _isEditing
          ? widget.editing!.copyWith(
              description: desc,
              imagePaths: paths,
            )
          : GaragePost(
              id: DateTime.now().millisecondsSinceEpoch.toString(),
              createdAtIso: DateTime.now().toIso8601String(),
              description: desc,
              imagePaths: paths,
              likeCount: 0,
              commentCount: 0,
              isLiked: false,
            );
      if (!mounted) return;
      Navigator.of(context).pop(post);
    } catch (e) {
      _pushSnack('Не удалось сохранить пост: $e');
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _thumb(String path) {
    if (_isNetwork(path)) {
      return Image.network(path, fit: BoxFit.cover, errorBuilder: (_, __, ___) {
        return const Icon(Icons.broken_image_outlined);
      });
    }
    return Image.file(File(path), fit: BoxFit.cover, errorBuilder: (_, __, ___) {
      return const Icon(Icons.broken_image_outlined);
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isEditing
              ? 'Редактировать пост'
              : (_isRouteCompose ? 'Маршрут в «Мой гараж»' : 'Новый пост'),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: Text(
              _isEditing ? 'Сохранить' : 'Опубликовать',
              style: TextStyle(
                color: _saving ? cs.onSurface.withOpacity(0.4) : cs.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 96,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: 5,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (context, i) {
                    final has = i < _images.length;
                    final border = Border.all(color: Colors.black.withOpacity(0.08));
                    return GestureDetector(
                      onTap: _saving
                          ? null
                          : () {
                              if (has) {
                                if (_isLockedRouteCover(i)) {
                                  _pushSnack(
                                    'Карта маршрута — главное фото. Можно добавить снимки с поездки.',
                                  );
                                  return;
                                }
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
                          border: border,
                        ),
                        clipBehavior: Clip.antiAlias,
                        alignment: Alignment.center,
                        child: has
                            ? Stack(
                                fit: StackFit.expand,
                                children: [
                                  _thumb(_images[i]),
                                  if (_isLockedRouteCover(i))
                                    Positioned(
                                      left: 6,
                                      bottom: 6,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withOpacity(0.55),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: const Text(
                                          'Маршрут',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    )
                                  else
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
              if (_isRouteCompose) ...[
                Text(
                  '${widget.composeRoute!.title} · '
                  '${widget.composeRoute!.distanceKm.toStringAsFixed(1)} км · '
                  '${widget.composeRoute!.track.length} тчк.',
                  style: TextStyle(
                    color: cs.onSurface.withOpacity(0.65),
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'GPX попадёт в ленту — его можно скачать в «Маршруты».',
                  style: TextStyle(
                    color: cs.onSurface.withOpacity(0.5),
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 10),
              ],
              TextField(
                controller: _descController,
                minLines: 4,
                maxLines: 8,
                textInputAction: TextInputAction.newline,
                decoration: InputDecoration(
                  hintText: _isRouteCompose
                      ? 'Сезон, сложность, что взять с собой…'
                      : 'Описание: путешествие, ремонт, тюнинг…',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                _isRouteCompose
                    ? 'Первое фото — карта маршрута. «+» — снимки с телефона.'
                    : 'Тап по «+» — добавить фото (галерея или камера); по фото — удалить.',
                style: TextStyle(color: cs.onSurface.withOpacity(0.55), fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
