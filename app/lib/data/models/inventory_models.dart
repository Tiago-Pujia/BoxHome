/// Modelos tipados en Dart correspondientes al esquema SQLite de 4 tablas
/// definido en `docs/base_de_datos.md` (`snake_case` + fechas ISO-8601 UTC).
library;

import 'dart:convert';

String formatUtcIso8601([DateTime? instant]) {
  final utc = (instant ?? DateTime.now()).toUtc();
  final y = utc.year.toString().padLeft(4, '0');
  final m = utc.month.toString().padLeft(2, '0');
  final d = utc.day.toString().padLeft(2, '0');
  final hh = utc.hour.toString().padLeft(2, '0');
  final mm = utc.minute.toString().padLeft(2, '0');
  final ss = utc.second.toString().padLeft(2, '0');
  return '$y-$m-${d}T$hh:$mm:${ss}Z';
}

List<String> decodeFotosJson(Object? raw) {
  if (raw == null) return const [];
  final text = raw.toString().trim();
  if (text.isEmpty) return const [];
  final decoded = jsonDecode(text);
  if (decoded is! List) return const [];
  return decoded
      .where((e) => e != null && e.toString().trim().isNotEmpty)
      .map((e) => e.toString().trim())
      .toList(growable: false);
}

String? encodeFotosJson(List<String>? fotos) {
  if (fotos == null || fotos.isEmpty) return '[]';
  final clean = fotos
      .map((f) => f.trim())
      .where((f) => f.isNotEmpty)
      .toList(growable: false);
  return jsonEncode(clean);
}

class AlmacenRecord {
  const AlmacenRecord({
    required this.idAlmacen,
    required this.ubicacion,
    this.descripcion,
    this.fotos = const [],
    required this.fechaAlta,
    required this.fechaModificacion,
    this.fechaBaja,
  });

  final int idAlmacen;
  final String ubicacion;
  final String? descripcion;
  final List<String> fotos;
  final String fechaAlta;
  final String fechaModificacion;
  final String? fechaBaja;

  bool get isActive => fechaBaja == null;

  factory AlmacenRecord.fromRow(Map<String, Object?> row) {
    return AlmacenRecord(
      idAlmacen: row['id_almacen']! as int,
      ubicacion: row['ubicacion']! as String,
      descripcion: row['descripcion'] as String?,
      fotos: decodeFotosJson(row['fotos']),
      fechaAlta: row['fecha_alta']! as String,
      fechaModificacion: row['fecha_modificacion']! as String,
      fechaBaja: row['fecha_baja'] as String?,
    );
  }
}

class CajaRecord {
  const CajaRecord({
    required this.idCaja,
    required this.nombre,
    this.descripcion,
    this.fotos = const [],
    required this.fechaAlta,
    required this.fechaModificacion,
    this.fechaBaja,
    required this.idAlmacen,
  });

  final int idCaja;
  final String nombre;
  final String? descripcion;
  final List<String> fotos;
  final String fechaAlta;
  final String fechaModificacion;
  final String? fechaBaja;
  final int idAlmacen;

  bool get isActive => fechaBaja == null;

  factory CajaRecord.fromRow(Map<String, Object?> row) {
    return CajaRecord(
      idCaja: row['id_caja']! as int,
      nombre: row['nombre']! as String,
      descripcion: row['descripcion'] as String?,
      fotos: decodeFotosJson(row['fotos']),
      fechaAlta: row['fecha_alta']! as String,
      fechaModificacion: row['fecha_modificacion']! as String,
      fechaBaja: row['fecha_baja'] as String?,
      idAlmacen: row['id_almacen']! as int,
    );
  }
}

class CatalogoRecord {
  const CatalogoRecord({
    required this.idCatalogo,
    required this.nombre,
    this.descripcion,
    required this.fechaAlta,
    required this.fechaModificacion,
    this.fechaBaja,
  });

  final int idCatalogo;
  final String nombre;
  final String? descripcion;
  final String fechaAlta;
  final String fechaModificacion;
  final String? fechaBaja;

  bool get isActive => fechaBaja == null;

  factory CatalogoRecord.fromRow(Map<String, Object?> row) {
    return CatalogoRecord(
      idCatalogo: row['id_catalogo']! as int,
      nombre: row['nombre']! as String,
      descripcion: row['descripcion'] as String?,
      fechaAlta: row['fecha_alta']! as String,
      fechaModificacion: row['fecha_modificacion']! as String,
      fechaBaja: row['fecha_baja'] as String?,
    );
  }
}

class ProductoXCajaRecord {
  const ProductoXCajaRecord({
    required this.idProductoXCaja,
    required this.nombre,
    this.descripcion,
    this.fotos = const [],
    this.mostrarCantidad = false,
    this.cantidad = 1,
    required this.fechaAlta,
    required this.fechaModificacion,
    this.fechaBaja,
    this.idCatalogo,
    required this.idCaja,
  });

  final int idProductoXCaja;
  final String nombre;
  final String? descripcion;
  final List<String> fotos;
  final bool mostrarCantidad;
  final int cantidad;
  final String fechaAlta;
  final String fechaModificacion;
  final String? fechaBaja;
  final int? idCatalogo;
  final int idCaja;

  bool get isActive => fechaBaja == null;

  factory ProductoXCajaRecord.fromRow(Map<String, Object?> row) {
    return ProductoXCajaRecord(
      idProductoXCaja: row['id_producto_x_caja']! as int,
      nombre: row['nombre']! as String,
      descripcion: row['descripcion'] as String?,
      fotos: decodeFotosJson(row['fotos']),
      mostrarCantidad: (row['mostrar_cantidad']! as int) != 0,
      cantidad: row['cantidad']! as int,
      fechaAlta: row['fecha_alta']! as String,
      fechaModificacion: row['fecha_modificacion']! as String,
      fechaBaja: row['fecha_baja'] as String?,
      idCatalogo: row['id_catalogo'] as int?,
      idCaja: row['id_caja']! as int,
    );
  }
}

class ProductoConUbicacion {
  const ProductoConUbicacion({
    required this.item,
    required this.caja,
    required this.almacen,
  });

  final ProductoXCajaRecord item;
  final CajaRecord caja;
  final AlmacenRecord almacen;
}

class FtsSearchResults {
  const FtsSearchResults({
    this.almacenes = const [],
    this.cajas = const [],
    this.productos = const [],
  });

  final List<AlmacenRecord> almacenes;
  final List<CajaRecord> cajas;
  final List<ProductoConUbicacion> productos;

  int get totalCount => almacenes.length + cajas.length + productos.length;
}

class CatalogUsageSummary {
  const CatalogUsageSummary({
    required this.itemsCount,
    required this.totalUnits,
    required this.hasCountedItems,
    required this.boxes,
  });

  final int itemsCount;
  final int totalUnits;
  final bool hasCountedItems;
  final List<ProductoConUbicacion> boxes;

  String formatLabel() {
    if (itemsCount == 0) return 'Sin unidades en cajas';
    final boxWord = boxes.length == 1 ? '1 caja' : '${boxes.length} cajas';
    if (hasCountedItems) {
      return '$totalUnits unid. en $boxWord';
    }
    return 'En $boxWord';
  }
}

class ArchivedEntitiesBundle {
  const ArchivedEntitiesBundle({
    this.almacenes = const [],
    this.cajas = const [],
    this.productos = const [],
    this.catalogo = const [],
  });

  final List<AlmacenRecord> almacenes;
  final List<CajaRecord> cajas;
  final List<ProductoXCajaRecord> productos;
  final List<CatalogoRecord> catalogo;

  int get totalCount =>
      almacenes.length + cajas.length + productos.length + catalogo.length;
}
