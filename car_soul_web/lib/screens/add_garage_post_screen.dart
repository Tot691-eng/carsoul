import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../models/route_difficulty.dart';
import '../services/garage_route_compose_flow.dart';
import '../services/trip_map_thumb_cache.dart';
import '../session.dart';
import '../ui/hub_theme.dart';

/// Новый пост в гараж: текст + фото; опционально compose маршрута.
class AddGaragePostScreen extends StatefulWidget {
  const AddGaragePostScreen({
    super.key,
    this.composeRouteTitle,
    this.composeInitialDescription,
    this.composeTrack,
    this.composeDifficulty = RouteDifficulty.medium,
  });

  final String? composeRouteTitle;
  final String? composeInitialDescription;
  final List<({double lat, double lon})>? composeTrack;
  final RouteDifficulty composeDifficulty;

  @override
  State<AddGaragePostScreen> createState() => _AddGaragePostScreenState();
}

class _AddGaragePostScreenState extends State<AddGaragePostScreen> {
  late final TextEditingController _desc;
  final _picker = ImagePicker();
  final List<XFile> _images = [];
  late RouteDifficulty _difficulty;
  bool _saving = false;

  bool get _composeMode =>
      widget.composeTrack != null && widget.composeTrack!.length >= 2;

  @override
  void initState() {
    super.initState();
    _desc = TextEditingController(
      text: widget.composeInitialDescription ?? '',
    );
    _difficulty = widget.composeDifficulty;
  }

  @override
  void dispose() {
    _desc.dispose();
    super.dispose();
  }

  void _snack(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _pick() async {
    if (_saving) return;
    if (_images.length >= 5) {
      _snack('Можно добавить максимум 5 фото.');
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
        maxWidth: 1920,
      );
      if (file == null || !mounted) return;
      setState(() => _images.add(file));
    } catch (e) {
      _snack('Не удалось выбрать фото: $e');
    }
  }

  Future<void> _publish() async {
    final text = _desc.text.trim();
    if (text.isEmpty) {
      _snack('Напишите текст записи.');
      return;
    }
    if (_composeMode) {
      Navigator.pop(
        context,
        GarageRouteComposeResult(description: text, difficulty: _difficulty),
      );
      return;
    }
    if (_images.isEmpty) {
      _snack('Добавьте хотя бы одно фото.');
      return;
    }
    setState(() => _saving = true);
    final api = context.read<Session>().api;
    final car = context.read<Session>().selectedCar;
    final carId = car?['id'] is int
        ? car!['id'] as int
        : int.tryParse('${car?['id']}');
    try {
      final urls = <String>[];
      for (var i = 0; i < _images.length; i++) {
        final bytes = await _images[i].readAsBytes();
        final name = _images[i].name.isNotEmpty
            ? _images[i].name
            : 'post_$i.jpg';
        final url = await api.uploadMediaBytes(
          bytes,
          filename: name,
          purpose: 'posts',
        );
        urls.add(url);
      }
      await api.createSocialPost(
        content: text,
        photos: urls,
        carId: carId,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      _snack('Не удалось опубликовать: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        backgroundColor: HubTheme.pageOf(context),
        surfaceTintColor: Colors.transparent,
        title: Text(_composeMode ? 'Маршрут в гараж' : 'Новая запись'),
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
          if (_composeMode) ...[
            Center(
              child: TripMapThumbCache.buildThumb(
                key: 'compose_${widget.composeRouteTitle}',
                track: widget.composeTrack!,
                size: 120,
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<RouteDifficulty>(
              initialValue: _difficulty,
              decoration: const InputDecoration(labelText: 'Сложность'),
              items: [
                for (final d in RouteDifficulty.values)
                  DropdownMenuItem(value: d, child: Text(d.label)),
              ],
              onChanged: (v) {
                if (v == null) return;
                setState(() => _difficulty = v);
              },
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _desc,
            maxLines: 6,
            decoration: InputDecoration(
              hintText: _composeMode
                  ? 'Описание маршрута'
                  : 'Что нового у машины?',
              border: const OutlineInputBorder(),
            ),
          ),
          if (!_composeMode) ...[
            const SizedBox(height: 14),
            Text(
              'Фото (обязательно, до 5)',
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
                                child: const Center(
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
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
                if (_images.length < 5)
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
        ],
      ),
    );
  }
}
