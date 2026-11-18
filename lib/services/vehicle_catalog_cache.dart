/// In-memory cache for vehicle catalog lists (brands / models).
class VehicleCatalogCache {
  VehicleCatalogCache._();

  static List<String>? _brands;
  static final Map<String, List<String>> _modelsByBrand = {};

  static List<String>? brands() => _brands;

  static void setBrands(List<String> items) {
    _brands = List<String>.from(items);
  }

  static List<String>? models(String brand) {
    final key = brand.trim().toLowerCase();
    if (key.isEmpty) return null;
    return _modelsByBrand[key];
  }

  static void setModels(String brand, List<String> items) {
    final key = brand.trim().toLowerCase();
    if (key.isEmpty) return;
    _modelsByBrand[key] = List<String>.from(items);
  }

  static void clear() {
    _brands = null;
    _modelsByBrand.clear();
  }
}
