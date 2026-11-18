import '../models/shop_listing.dart';
import 'api_service.dart';

class ListingsRemoteStore {
  ListingsRemoteStore._();

  static bool _isNetwork(String path) =>
      path.startsWith('http://') || path.startsWith('https://');

  static Future<List<ShopListing>> loadListings(
    ApiService api, {
    int? userId,
  }) async {
    final raw = await api.getMarketplaceListings(userId: userId);
    return raw.map(ShopListing.fromApi).toList();
  }

  static Future<ShopListing> create(ApiService api, ShopListing draft) async {
    final urls = <String>[];
    for (final path in draft.imagePaths.take(5)) {
      if (_isNetwork(path)) {
        urls.add(path);
      } else {
        urls.add(await api.uploadGarageMedia(path));
      }
    }
    final created = await api.createMarketplaceListing(
      title: draft.title.trim(),
      description: draft.description.trim(),
      priceLabel: draft.priceLabel.trim(),
      kind: draft.kind,
      category: draft.category,
      photos: urls,
    );
    return ShopListing.fromApi(created);
  }

  static Future<ShopListing> update(ApiService api, ShopListing listing) async {
    final id = int.tryParse(listing.id);
    if (id == null) throw Exception('Некорректный id объявления');
    final urls = <String>[];
    for (final path in listing.imagePaths.take(5)) {
      if (_isNetwork(path)) {
        urls.add(path);
      } else {
        urls.add(await api.uploadGarageMedia(path));
      }
    }
    final updated = await api.updateMarketplaceListing(
      id,
      title: listing.title.trim(),
      description: listing.description.trim(),
      priceLabel: listing.priceLabel.trim(),
      kind: listing.kind,
      category: listing.category,
      photos: urls,
    );
    return ShopListing.fromApi(updated);
  }

  static Future<void> delete(ApiService api, String listingId) async {
    final id = int.tryParse(listingId);
    if (id == null) throw Exception('Некорректный id объявления');
    await api.deleteMarketplaceListing(id);
  }
}
