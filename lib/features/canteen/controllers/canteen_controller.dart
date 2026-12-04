import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../../../core/utils/local_storage_helper.dart';
import '../data/mock_canteen_data.dart';
import '../models/canteen_model.dart';
import '../models/menu_item_model.dart';

class CanteenController extends ChangeNotifier {
  static const String _savedMenusStorageKey = 'kantinq_saved_menus_v1';
  static const String _deletedMenuIdsStorageKey = 'kantinq_deleted_menu_ids_v1';
  List<CanteenModel> _canteens = [];
  List<MenuItemModel> _allMenus = [];
  String _selectedCategory = 'Semua';
  String? _selectedCanteenId;
  String _searchQuery = '';
  final Set<String> _favoriteMenuIds = {'m1', 'm5'};
  bool _isLoading = false;
  String? _errorMessage;

  CanteenController() {
    loadData();
  }

  List<CanteenModel> get canteens => _canteens;
  List<MenuItemModel> get allMenus => _allMenus;
  String get selectedCategory => _selectedCategory;
  String? get selectedCanteenId => _selectedCanteenId;
  String get searchQuery => _searchQuery;
  Set<String> get favoriteMenuIds => _favoriteMenuIds;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  List<String> get categories => [
    'Semua',
    'Nasi & Lauk',
    'Mie & Bakso',
    'Dimsum & Snack',
    'Minuman',
    'Snack & Cemilan',
    'Paket Hemat',
  ];

  List<MenuItemModel> get popularMenus {
    return _allMenus.where((m) => m.isBestSeller).toList();
  }

  List<MenuItemModel> get filteredMenus {
    return _allMenus.where((menu) {
      final matchesCategory = _selectedCategory == 'Semua' || menu.category == _selectedCategory;
      final matchesCanteen = _selectedCanteenId == null || menu.canteenId == _selectedCanteenId;
      final matchesSearch = _searchQuery.isEmpty ||
          menu.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          menu.canteenName.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          menu.description.toLowerCase().contains(_searchQuery.toLowerCase());
      return matchesCategory && matchesCanteen && matchesSearch;
    }).toList();
  }

  void selectCanteen(String? canteenId) {
    _selectedCanteenId = canteenId;
    notifyListeners();
  }

  Future<void> loadData() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await Future.delayed(const Duration(milliseconds: 300));
      _canteens = List.from(MockCanteenData.canteens);
      _allMenus = List.from(MockCanteenData.allMenus);
      _restoreSavedMenus();
      for (final canteen in _canteens) {
        _syncCanteenMenus(canteen.id);
      }
      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _isLoading = false;
      _errorMessage = 'Gagal memuat katalog kantin. Silakan coba lagi.';
      notifyListeners();
    }
  }

  void selectCategory(String category) {
    _selectedCategory = category;
    notifyListeners();
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  void toggleFavorite(String menuId) {
    if (_favoriteMenuIds.contains(menuId)) {
      _favoriteMenuIds.remove(menuId);
    } else {
      _favoriteMenuIds.add(menuId);
    }
    notifyListeners();
  }

  bool isFavorite(String menuId) => _favoriteMenuIds.contains(menuId);

  CanteenModel? getCanteenById(String id) {
    if (_canteens.isEmpty) return null;
    try {
      final canteen = _canteens.firstWhere((c) => c.id == id, orElse: () => _canteens.first);
      // Ensure menus reflect the latest _allMenus
      final canteenMenus = _allMenus.where((m) => m.canteenId == canteen.id).toList();
      return canteen.copyWith(menus: canteenMenus);
    } catch (_) {
      return _canteens.first;
    }
  }

  List<MenuItemModel> getMenusForCanteen(String canteenId) {
    return _allMenus.where((m) => m.canteenId == canteenId).toList();
  }

  void updateMenuStock(String menuId, int newStock) {
    final index = _allMenus.indexWhere((m) => m.id == menuId);
    if (index >= 0) {
      final safeStock = newStock < 0 ? 0 : newStock;
      _allMenus[index] = _allMenus[index].copyWith(
        stock: safeStock,
        isAvailable: safeStock > 0,
      );
      _persistMenu(_allMenus[index]);
      _syncCanteenMenus(_allMenus[index].canteenId);
      notifyListeners();
    }
  }

  void incrementStock(String menuId, int delta) {
    final index = _allMenus.indexWhere((m) => m.id == menuId);
    if (index >= 0) {
      final current = _allMenus[index].stock;
      final safeStock = (current + delta) < 0 ? 0 : (current + delta);
      _allMenus[index] = _allMenus[index].copyWith(
        stock: safeStock,
        isAvailable: safeStock > 0,
      );
      _persistMenu(_allMenus[index]);
      _syncCanteenMenus(_allMenus[index].canteenId);
      notifyListeners();
    }
  }

  void toggleMenuAvailability(String menuId) {
    final index = _allMenus.indexWhere((m) => m.id == menuId);
    if (index >= 0) {
      final current = _allMenus[index].isAvailable;
      final newAvailable = !current;
      _allMenus[index] = _allMenus[index].copyWith(
        isAvailable: newAvailable,
        stock: newAvailable && _allMenus[index].stock == 0 ? 10 : _allMenus[index].stock,
      );
      _persistMenu(_allMenus[index]);
      _syncCanteenMenus(_allMenus[index].canteenId);
      notifyListeners();
    }
  }

  void toggleCanteenOpen(String canteenId) {
    final index = _canteens.indexWhere((c) => c.id == canteenId);
    if (index >= 0) {
      final currentOpen = _canteens[index].isOpen;
      _canteens[index] = _canteens[index].copyWith(isOpen: !currentOpen);
      notifyListeners();
    }
  }

  bool addMenuItem(MenuItemModel item) {
    _allMenus.insert(0, item);
    _unmarkMenuDeleted(item.id);
    final savedOk = _persistMenu(item);
    _syncCanteenMenus(item.canteenId);
    notifyListeners();
    return savedOk;
  }

  bool updateMenuItem(MenuItemModel item) {
    final index = _allMenus.indexWhere((m) => m.id == item.id);
    if (index >= 0) {
      _allMenus[index] = item;
      final savedOk = _persistMenu(item);
      _syncCanteenMenus(item.canteenId);
      notifyListeners();
      return savedOk;
    }
    return false;
  }

  void deleteMenuItem(String menuId) {
    final index = _allMenus.indexWhere((m) => m.id == menuId);
    if (index >= 0) {
      final canteenId = _allMenus[index].canteenId;
      _allMenus.removeAt(index);
      _removePersistedMenu(menuId);
      _markMenuDeleted(menuId);
      _syncCanteenMenus(canteenId);
      notifyListeners();
    }
  }

  void _restoreSavedMenus() {
    final deletedRaw = readLocalStorage(_deletedMenuIdsStorageKey);
    if (deletedRaw != null && deletedRaw.isNotEmpty) {
      try {
        final deletedIds = (jsonDecode(deletedRaw) as List<dynamic>)
            .map((e) => e.toString())
            .toSet();
        _allMenus.removeWhere((m) => deletedIds.contains(m.id));
      } catch (_) {}
    }

    final savedRaw = readLocalStorage(_savedMenusStorageKey);
    if (savedRaw != null && savedRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(savedRaw) as List<dynamic>;
        for (final entry in decoded) {
          if (entry is Map<String, dynamic>) {
            final item = MenuItemModel.fromJson(entry);
            if (item.id.isEmpty) continue;
            final existingIdx = _allMenus.indexWhere((m) => m.id == item.id);
            if (existingIdx >= 0) {
              _allMenus[existingIdx] = item;
            } else {
              _allMenus.insert(0, item);
            }
          }
        }
      } catch (_) {}
    }
  }

  List<MenuItemModel> _readPersistedMenus() {
    final savedRaw = readLocalStorage(_savedMenusStorageKey);
    if (savedRaw == null || savedRaw.isEmpty) return [];
    try {
      final decoded = jsonDecode(savedRaw) as List<dynamic>;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(MenuItemModel.fromJson)
          .where((m) => m.id.isNotEmpty)
          .toList();
    } catch (_) {
      return [];
    }
  }

  bool _persistMenu(MenuItemModel item) {
    final saved = _readPersistedMenus();
    final idx = saved.indexWhere((m) => m.id == item.id);
    if (idx >= 0) {
      saved[idx] = item;
    } else {
      saved.add(item);
    }
    return writeLocalStorage(
      _savedMenusStorageKey,
      jsonEncode(saved.map((m) => m.toJson()).toList()),
    );
  }

  void _removePersistedMenu(String menuId) {
    final saved = _readPersistedMenus();
    saved.removeWhere((m) => m.id == menuId);
    writeLocalStorage(
      _savedMenusStorageKey,
      jsonEncode(saved.map((m) => m.toJson()).toList()),
    );
  }

  void _markMenuDeleted(String menuId) {
    final isDefaultMenu = MockCanteenData.allMenus.any((m) => m.id == menuId);
    if (!isDefaultMenu) return;
    final deletedRaw = readLocalStorage(_deletedMenuIdsStorageKey);
    final deletedIds = <String>{};
    if (deletedRaw != null && deletedRaw.isNotEmpty) {
      try {
        deletedIds.addAll(
          (jsonDecode(deletedRaw) as List<dynamic>).map((e) => e.toString()),
        );
      } catch (_) {}
    }
    deletedIds.add(menuId);
    writeLocalStorage(_deletedMenuIdsStorageKey, jsonEncode(deletedIds.toList()));
  }

  void _unmarkMenuDeleted(String menuId) {
    final deletedRaw = readLocalStorage(_deletedMenuIdsStorageKey);
    if (deletedRaw == null || deletedRaw.isEmpty) return;
    try {
      final deletedIds = (jsonDecode(deletedRaw) as List<dynamic>)
          .map((e) => e.toString())
          .toSet();
      if (deletedIds.remove(menuId)) {
        writeLocalStorage(_deletedMenuIdsStorageKey, jsonEncode(deletedIds.toList()));
      }
    } catch (_) {}
  }

  void deductStockForOrder(List<dynamic> items) {
    for (final item in items) {
      final menuId = item.menuItem.id;
      final qty = item.quantity as int;
      incrementStock(menuId, -qty);
    }
  }

  void restoreStockForOrder(List<dynamic> items) {
    for (final item in items) {
      final menuId = item.menuItem.id;
      final qty = item.quantity as int;
      incrementStock(menuId, qty);
    }
  }

  void _syncCanteenMenus(String canteenId) {
    final canteenIndex = _canteens.indexWhere((c) => c.id == canteenId);
    if (canteenIndex >= 0) {
      final updatedMenus = _allMenus.where((m) => m.canteenId == canteenId).toList();
      final updatedCategories = List<String>.from(_canteens[canteenIndex].categories);
      for (final menu in updatedMenus) {
        if (!updatedCategories.contains(menu.category)) {
          updatedCategories.add(menu.category);
        }
      }
      _canteens[canteenIndex] = _canteens[canteenIndex].copyWith(
        menus: updatedMenus,
        categories: updatedCategories,
      );
    }
  }
}

