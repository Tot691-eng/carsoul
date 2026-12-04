import 'package:flutter/material.dart';

import '../ui/hub_theme.dart';

/// Детали объявления (Stage 3.75) — описание, бейджи, фото.
Future<void> showShopListingDetailSheet(
  BuildContext context,
  Map<String, dynamic> listing,
) {
  final title = (listing['title'] ?? listing['name'] ?? 'Объявление').toString();
  final price = (listing['price_label'] ??
          listing['priceLabel'] ??
          listing['price'] ??
          '')
      .toString()
      .trim();
  final condition = (listing['condition'] ?? listing['state'] ?? '')
      .toString()
      .trim();
  final kind = (listing['kind'] ?? '').toString().trim();
  final cat = (listing['category'] ?? '').toString().trim();
  final desc = (listing['description'] ?? listing['body'] ?? '').toString();
  final photos = (listing['photos'] is List)
      ? [
          for (final e in (listing['photos'] as List))
            if ('$e'.startsWith('http')) '$e',
        ]
      : const <String>[];

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: HubTheme.panelOf(context),
    builder: (ctx) {
      final maxH = MediaQuery.sizeOf(ctx).height * 0.78;
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        child: SizedBox(
          height: maxH,
          child: ListView(
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (price.isNotEmpty)
                    _Badge(label: price, icon: Icons.payments_outlined),
                  if (condition.isNotEmpty)
                    _Badge(
                      label: condition,
                      icon: Icons.verified_outlined,
                    ),
                  if (kind.isNotEmpty)
                    _Badge(label: kind, icon: Icons.category_outlined),
                  if (cat.isNotEmpty)
                    _Badge(label: cat, icon: Icons.label_outline),
                ],
              ),
              if (photos.isNotEmpty) ...[
                const SizedBox(height: 14),
                SizedBox(
                  height: 160,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: photos.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, i) => ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(
                        photos[i],
                        width: 200,
                        height: 160,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          width: 200,
                          height: 160,
                          color: Colors.black12,
                          child: const Icon(Icons.broken_image_outlined),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
              if (desc.trim().isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(desc, style: const TextStyle(height: 1.35)),
              ],
            ],
          ),
        ),
      );
    },
  );
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.icon});
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: HubTheme.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: HubTheme.hairlineOf(context)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: HubTheme.primary),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13,
              color: HubTheme.primary,
            ),
          ),
        ],
      ),
    );
  }
}