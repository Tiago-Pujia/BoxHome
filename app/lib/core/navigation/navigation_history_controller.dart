import 'package:flutter/foundation.dart';

enum BoxHomeView {
  almacenes,
  almacenDetail,
  cajaDetail,
  qrScanner,
  pdfLabels,
  trash,
  settings,
}

enum HomeModeTab { almacenes, catalogo }

const int kMaxNavigationHistoryEntries = 80;
const double kMinUiZoomScale = 0.8;
const double kMaxUiZoomScale = 1.5;
const double kUiZoomStep = 0.1;

double normalizeUiZoomScale(double raw) {
  final clamped = raw.clamp(kMinUiZoomScale, kMaxUiZoomScale);
  return (clamped * 100).round() / 100.0;
}

/// Instantánea inmutable de la ubicación interna de sesión (*bfcache* ligero)
/// para restaurar vista, pestaña, filtros e `id` activos junto al `scrollOffset`
/// sin disparar tráfico de red redundante ni tomar `inventario.db.lock`.
@immutable
class NavigationSnapshot {
  const NavigationSnapshot({
    this.view = BoxHomeView.almacenes,
    this.homeTab = HomeModeTab.almacenes,
    this.selectedAlmacenId = 1,
    this.selectedCajaId = 14,
    this.searchQuery = '',
    this.trashFilter = 'all',
    this.scrollOffset = 0.0,
  });

  final BoxHomeView view;
  final HomeModeTab homeTab;
  final int selectedAlmacenId;
  final int selectedCajaId;
  final String searchQuery;
  final String trashFilter;
  final double scrollOffset;

  /// Compara la identidad lógica de navegación (ignorando `scrollOffset`) para
  /// deduplicar entradas consecutivas idénticas en la pila Back / Forward.
  bool sameLocationAs(NavigationSnapshot other) {
    if (view != other.view) return false;
    return switch (view) {
      BoxHomeView.almacenes =>
        homeTab == other.homeTab && searchQuery.trim() == other.searchQuery.trim(),
      BoxHomeView.almacenDetail => selectedAlmacenId == other.selectedAlmacenId,
      BoxHomeView.cajaDetail => selectedCajaId == other.selectedCajaId,
      BoxHomeView.trash => trashFilter == other.trashFilter,
      BoxHomeView.qrScanner ||
      BoxHomeView.pdfLabels ||
      BoxHomeView.settings => true,
    };
  }

  NavigationSnapshot copyWith({
    BoxHomeView? view,
    HomeModeTab? homeTab,
    int? selectedAlmacenId,
    int? selectedCajaId,
    String? searchQuery,
    String? trashFilter,
    double? scrollOffset,
  }) {
    return NavigationSnapshot(
      view: view ?? this.view,
      homeTab: homeTab ?? this.homeTab,
      selectedAlmacenId: selectedAlmacenId ?? this.selectedAlmacenId,
      selectedCajaId: selectedCajaId ?? this.selectedCajaId,
      searchQuery: searchQuery ?? this.searchQuery,
      trashFilter: trashFilter ?? this.trashFilter,
      scrollOffset: scrollOffset ?? this.scrollOffset,
    );
  }

  @override
  String toString() =>
      'NavigationSnapshot(view=${view.name}, tab=${homeTab.name}, '
      'alm=$selectedAlmacenId, caja=$selectedCajaId, q="$searchQuery", '
      'trash=$trashFilter, scroll=${scrollOffset.toStringAsFixed(1)})';
}

/// Controlador lineal unificado del historial Back / Forward en sesión (`RNF-06`):
/// - Deduplicación consecutiva automática (`sameLocationAs`).
/// - Límite acotado de memoria (`maxEntries = 80`).
/// - Poda de rama `Forward` al realizar una nueva navegación.
/// - Limpieza total inmediata (`resetWithRoot`) al cambiar/desvincular carpeta Drive.
class NavigationHistoryController {
  NavigationHistoryController({
    this.maxEntries = kMaxNavigationHistoryEntries,
    NavigationSnapshot initial = const NavigationSnapshot(),
  }) : assert(maxEntries >= 2) {
    _entries.add(initial);
    _index = 0;
  }

  final int maxEntries;
  final List<NavigationSnapshot> _entries = <NavigationSnapshot>[];
  int _index = 0;

  List<NavigationSnapshot> get entries => List.unmodifiable(_entries);
  int get length => _entries.length;
  int get currentIndex => _index;
  NavigationSnapshot get current => _entries[_index];

  bool get canGoBack => _index > 0;
  bool get canGoForward => _index >= 0 && _index < _entries.length - 1;

  void recordCurrentScrollOffset(double offset) {
    if (_entries.isEmpty) return;
    final sanitized = offset < 0 ? 0.0 : offset;
    _entries[_index] = _entries[_index].copyWith(scrollOffset: sanitized);
  }

  void updateCurrentInPlace(NavigationSnapshot updated) {
    if (_entries.isEmpty) {
      _entries.add(updated);
      _index = 0;
      return;
    }
    _entries[_index] = updated;
  }

  void push(
    NavigationSnapshot next, {
    double? outgoingScrollOffset,
  }) {
    if (outgoingScrollOffset != null) {
      recordCurrentScrollOffset(outgoingScrollOffset);
    }

    if (_entries.isNotEmpty && _entries[_index].sameLocationAs(next)) {
      _entries[_index] = next;
      return;
    }

    if (_index < _entries.length - 1) {
      _entries.removeRange(_index + 1, _entries.length);
    }

    _entries.add(next);
    if (_entries.length > maxEntries) {
      final excess = _entries.length - maxEntries;
      _entries.removeRange(0, excess);
    }
    _index = _entries.length - 1;
  }

  NavigationSnapshot? goBack({double? outgoingScrollOffset}) {
    if (!canGoBack) return null;
    if (outgoingScrollOffset != null) {
      recordCurrentScrollOffset(outgoingScrollOffset);
    }
    _index -= 1;
    return _entries[_index];
  }

  NavigationSnapshot? goForward({double? outgoingScrollOffset}) {
    if (!canGoForward) return null;
    if (outgoingScrollOffset != null) {
      recordCurrentScrollOffset(outgoingScrollOffset);
    }
    _index += 1;
    return _entries[_index];
  }

  void resetWithRoot([
    NavigationSnapshot root = const NavigationSnapshot(),
  ]) {
    _entries
      ..clear()
      ..add(root);
    _index = 0;
  }
}

/// Registro ligero de formularios abiertos con cambios pendientes sin guardar
/// para interceptar navegación atrás/adelante, `F5`/`Ctrl+R`, `Esc` o `PopScope`.
class DraftDirtyRegistry {
  final Map<String, bool Function()> _callbacks = <String, bool Function()>{};

  void register(String formId, bool Function() isDirty) {
    _callbacks[formId] = isDirty;
  }

  void unregister(String formId) {
    _callbacks.remove(formId);
  }

  int get activeFormCount => _callbacks.length;

  bool get hasUnsavedChanges {
    for (final check in _callbacks.values) {
      if (check()) return true;
    }
    return false;
  }

  void clear() => _callbacks.clear();
}
