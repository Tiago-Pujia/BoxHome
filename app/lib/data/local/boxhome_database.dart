import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

import '../models/inventory_models.dart';
import 'schema_sql.dart';

/// Excepción lanzada cuando `PRAGMA user_version` del archivo `inventario.db`
/// supera la versión soportada por el binario instalado (protección hacia adelante).
class UnsupportedSchemaVersionException implements Exception {
  const UnsupportedSchemaVersionException({
    required this.foundVersion,
    required this.supportedVersion,
  });

  final int foundVersion;
  final int supportedVersion;

  @override
  String toString() =>
      'Esquema SQLite más reciente no soportado: '
      'user_version=$foundVersion (soportado hasta $supportedVersion). '
      'Actualizá BoxHome desde GitHub Releases.';
}

/// Excepción lanzada cuando `PRAGMA integrity_check` detecta corrupción en `.db`.
class CorruptDatabaseException implements Exception {
  const CorruptDatabaseException(this.details);

  final String details;

  @override
  String toString() =>
      'Integridad SQLite inválida (PRAGMA integrity_check): $details';
}

class DatabaseInspection {
  const DatabaseInspection({
    required this.userVersion,
    required this.hasSchemaTables,
  });

  final int userVersion;
  final bool hasSchemaTables;

  bool requiresForwardUpgrade(int supportedVersion) =>
      userVersion > supportedVersion;

  bool requiresMigration(int supportedVersion) =>
      hasSchemaTables && userVersion < supportedVersion;
}

String stripDiacritics(String input) {
  const map = <String, String>{
    'á': 'a',
    'à': 'a',
    'ä': 'a',
    'â': 'a',
    'ã': 'a',
    'é': 'e',
    'è': 'e',
    'ë': 'e',
    'ê': 'e',
    'í': 'i',
    'ì': 'i',
    'ï': 'i',
    'î': 'i',
    'ó': 'o',
    'ò': 'o',
    'ö': 'o',
    'ô': 'o',
    'õ': 'o',
    'ú': 'u',
    'ù': 'u',
    'ü': 'u',
    'û': 'u',
    'ñ': 'n',
    'ç': 'c',
  };
  final lower = input.toLowerCase().trim();
  final sb = StringBuffer();
  for (final rune in lower.runes) {
    final ch = String.fromCharCode(rune);
    sb.write(map[ch] ?? ch);
  }
  return sb.toString();
}

/// Gestor principal de SQLite local (`inventario.db`) con invariantes estrictas:
/// - `PRAGMA foreign_keys = ON` en toda conexión.
/// - Validación `PRAGMA integrity_check`.
/// - Protección hacia adelante y migraciones incrementales vía `PRAGMA user_version`.
/// - Índice virtual `FTS5` (`fts_inventario`) mantenido por triggers sobre activos.
class BoxHomeDatabase {
  BoxHomeDatabase._(this._db, {required this.filePath});

  final Database _db;
  final String? filePath;
  bool _closed = false;

  bool get isClosed => _closed;

  Database get rawDb {
    if (_closed) {
      throw StateError('La conexión SQLite de BoxHome ya fue cerrada.');
    }
    return _db;
  }

  /// Inspecciona un archivo `.db` en disco sin modificarlo.
  static DatabaseInspection inspectFile(String path) {
    final file = File(path);
    if (!file.existsSync() || file.lengthSync() == 0) {
      return const DatabaseInspection(userVersion: 0, hasSchemaTables: false);
    }

    final Database db;
    try {
      db = sqlite3.open(path, mode: OpenMode.readOnly);
    } on SqliteException catch (e) {
      throw CorruptDatabaseException(e.toString());
    }
    try {
      _assertIntegrity(db);
      final uv = db.select('PRAGMA user_version;').first.values.first! as int;
      final tbls = db.select(
        "SELECT count(*) AS c FROM sqlite_master WHERE type = 'table' AND name = 'tbl_almacen';",
      );
      final hasTables = (tbls.first['c']! as int) > 0;
      return DatabaseInspection(userVersion: uv, hasSchemaTables: hasTables);
    } on SqliteException catch (e) {
      throw CorruptDatabaseException(e.toString());
    } finally {
      db.close();
    }
  }

  static BoxHomeDatabase open(
    String path, {
    int supportedVersion = kSupportedDbUserVersion,
    List<SqliteMigrationStep> migrations = const [],
    DateTime Function()? clock,
  }) {
    final parent = File(path).parent;
    if (!parent.existsSync()) {
      parent.createSync(recursive: true);
    }
    final db = sqlite3.open(path);
    try {
      _initializeConnection(
        db,
        supportedVersion: supportedVersion,
        migrations: migrations,
      );
      return BoxHomeDatabase._(db, filePath: path).._clock = clock;
    } catch (_) {
      db.close();
      rethrow;
    }
  }

  static BoxHomeDatabase openInMemory({
    int supportedVersion = kSupportedDbUserVersion,
    List<SqliteMigrationStep> migrations = const [],
    DateTime Function()? clock,
  }) {
    final db = sqlite3.openInMemory();
    try {
      _initializeConnection(
        db,
        supportedVersion: supportedVersion,
        migrations: migrations,
      );
      return BoxHomeDatabase._(db, filePath: null).._clock = clock;
    } catch (_) {
      db.close();
      rethrow;
    }
  }

  DateTime Function()? _clock;

  String _nowIso() => formatUtcIso8601(_clock?.call());

  static void _initializeConnection(
    Database db, {
    required int supportedVersion,
    required List<SqliteMigrationStep> migrations,
  }) {
    _assertIntegrity(db);
    db.execute('PRAGMA foreign_keys = ON;');

    final currentVersion =
        db.select('PRAGMA user_version;').first.values.first! as int;

    if (currentVersion > supportedVersion) {
      throw UnsupportedSchemaVersionException(
        foundVersion: currentVersion,
        supportedVersion: supportedVersion,
      );
    }

    if (currentVersion == 0) {
      db.execute('BEGIN IMMEDIATE;');
      try {
        for (final sql in kSchemaV1Statements) {
          db.execute(sql);
        }
        var ver = 1;
        while (ver < supportedVersion) {
          final step = _findStep(migrations, ver);
          for (final stmt in step.statements) {
            db.execute(stmt);
          }
          ver = step.toVersion;
        }
        db.execute('PRAGMA user_version = $supportedVersion;');
        db.execute('COMMIT;');
      } catch (_) {
        db.execute('ROLLBACK;');
        rethrow;
      }
    } else if (currentVersion < supportedVersion) {
      db.execute('BEGIN IMMEDIATE;');
      try {
        var ver = currentVersion;
        while (ver < supportedVersion) {
          final step = _findStep(migrations, ver);
          for (final stmt in step.statements) {
            db.execute(stmt);
          }
          ver = step.toVersion;
        }
        db.execute('PRAGMA user_version = $supportedVersion;');
        db.execute('COMMIT;');
      } catch (_) {
        db.execute('ROLLBACK;');
        rethrow;
      }
      _assertIntegrity(db);
    }
  }

  static SqliteMigrationStep _findStep(
    List<SqliteMigrationStep> steps,
    int fromVersion,
  ) {
    for (final step in steps) {
      if (step.fromVersion == fromVersion && step.toVersion > fromVersion) {
        return step;
      }
    }
    throw StateError(
      'No se encontró paso de migración SQLite desde user_version=$fromVersion.',
    );
  }

  static void _assertIntegrity(Database db) {
    final ResultSet rows;
    try {
      rows = db.select('PRAGMA integrity_check;');
    } on SqliteException catch (e) {
      throw CorruptDatabaseException(e.toString());
    }
    if (rows.isEmpty) {
      throw const CorruptDatabaseException('Respuesta vacía.');
    }
    final messages = rows
        .map((r) => r.values.first?.toString() ?? '')
        .toList(growable: false);
    if (messages.length != 1 || messages.first.toLowerCase() != 'ok') {
      throw CorruptDatabaseException(messages.join('; '));
    }
  }

  int get userVersion =>
      rawDb.select('PRAGMA user_version;').first.values.first! as int;

  bool get foreignKeysEnabled =>
      (rawDb.select('PRAGMA foreign_keys;').first.values.first! as int) == 1;

  bool verifyIntegrity() {
    _assertIntegrity(rawDb);
    return true;
  }

  T runInTransaction<T>(T Function() action) {
    rawDb.execute('BEGIN IMMEDIATE;');
    try {
      final res = action();
      rawDb.execute('COMMIT;');
      return res;
    } catch (_) {
      rawDb.execute('ROLLBACK;');
      rethrow;
    }
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _db.close();
  }

  // ================= LECTURAS =================

  List<AlmacenRecord> getActiveAlmacenes() {
    final rows = rawDb.select('''
      SELECT * FROM tbl_almacen
      WHERE fecha_baja IS NULL
      ORDER BY id_almacen ASC;
    ''');
    return rows.map(AlmacenRecord.fromRow).toList(growable: false);
  }

  AlmacenRecord? getAlmacenById(int idAlmacen) {
    final rows = rawDb.select(
      'SELECT * FROM tbl_almacen WHERE id_almacen = ? LIMIT 1;',
      [idAlmacen],
    );
    return rows.isEmpty ? null : AlmacenRecord.fromRow(rows.first);
  }

  List<CajaRecord> getActiveCajas({int? idAlmacen}) {
    if (idAlmacen != null) {
      final rows = rawDb.select(
        '''
        SELECT c.* FROM tbl_caja c
        INNER JOIN tbl_almacen a ON a.id_almacen = c.id_almacen
        WHERE c.fecha_baja IS NULL
          AND a.fecha_baja IS NULL
          AND c.id_almacen = ?
        ORDER BY c.id_caja ASC;
        ''',
        [idAlmacen],
      );
      return rows.map(CajaRecord.fromRow).toList(growable: false);
    }

    final rows = rawDb.select('''
      SELECT c.* FROM tbl_caja c
      INNER JOIN tbl_almacen a ON a.id_almacen = c.id_almacen
      WHERE c.fecha_baja IS NULL
        AND a.fecha_baja IS NULL
      ORDER BY c.id_caja ASC;
    ''');
    return rows.map(CajaRecord.fromRow).toList(growable: false);
  }

  CajaRecord? getCajaById(int idCaja) {
    final rows = rawDb.select(
      'SELECT * FROM tbl_caja WHERE id_caja = ? LIMIT 1;',
      [idCaja],
    );
    return rows.isEmpty ? null : CajaRecord.fromRow(rows.first);
  }

  List<CatalogoRecord> getActiveCatalogo() {
    final rows = rawDb.select('''
      SELECT * FROM tbl_catalogo
      WHERE fecha_baja IS NULL
      ORDER BY nombre COLLATE NOCASE ASC, id_catalogo ASC;
    ''');
    return rows.map(CatalogoRecord.fromRow).toList(growable: false);
  }

  CatalogoRecord? getCatalogoById(int idCatalogo) {
    final rows = rawDb.select(
      'SELECT * FROM tbl_catalogo WHERE id_catalogo = ? LIMIT 1;',
      [idCatalogo],
    );
    return rows.isEmpty ? null : CatalogoRecord.fromRow(rows.first);
  }

  List<CatalogoRecord> searchCatalogo(String rawQuery) {
    final q = stripDiacritics(rawQuery);
    final active = getActiveCatalogo();
    if (q.isEmpty) return active;
    return active
        .where(
          (c) =>
              stripDiacritics(c.nombre).contains(q) ||
              stripDiacritics(c.descripcion ?? '').contains(q),
        )
        .toList(growable: false);
  }

  CatalogUsageSummary getCatalogoUsage(int idCatalogo) {
    final rows = rawDb.select(
      '''
      SELECT
        p.id_producto_x_caja,
        p.nombre AS p_nombre,
        p.descripcion AS p_descripcion,
        p.fotos AS p_fotos,
        p.mostrar_cantidad,
        p.cantidad,
        p.fecha_alta AS p_fecha_alta,
        p.fecha_modificacion AS p_fecha_modificacion,
        p.fecha_baja AS p_fecha_baja,
        p.id_catalogo,
        p.id_caja,
        c.nombre AS c_nombre,
        c.descripcion AS c_descripcion,
        c.fotos AS c_fotos,
        c.fecha_alta AS c_fecha_alta,
        c.fecha_modificacion AS c_fecha_modificacion,
        c.fecha_baja AS c_fecha_baja,
        c.id_almacen,
        a.ubicacion,
        a.descripcion AS a_descripcion,
        a.fotos AS a_fotos,
        a.fecha_alta AS a_fecha_alta,
        a.fecha_modificacion AS a_fecha_modificacion,
        a.fecha_baja AS a_fecha_baja
      FROM tbl_producto_x_caja p
      INNER JOIN tbl_caja c ON c.id_caja = p.id_caja
      INNER JOIN tbl_almacen a ON a.id_almacen = c.id_almacen
      WHERE p.id_catalogo = ?
        AND p.fecha_baja IS NULL
        AND c.fecha_baja IS NULL
        AND a.fecha_baja IS NULL
      ORDER BY c.id_caja ASC, p.id_producto_x_caja ASC;
      ''',
      [idCatalogo],
    );

    final matches = rows.map(_mapProductoConUbicacion).toList(growable: false);
    final totalUnits = matches.fold<int>(
      0,
      (acc, m) => acc + m.item.cantidad,
    );
    final hasCounted = matches.any((m) => m.item.mostrarCantidad);

    return CatalogUsageSummary(
      itemsCount: matches.length,
      totalUnits: totalUnits,
      hasCountedItems: hasCounted,
      boxes: matches,
    );
  }

  List<ProductoXCajaRecord> getActiveItemsInCaja(int idCaja) {
    final rows = rawDb.select(
      '''
      SELECT * FROM tbl_producto_x_caja
      WHERE id_caja = ? AND fecha_baja IS NULL
      ORDER BY id_producto_x_caja ASC;
      ''',
      [idCaja],
    );
    return rows.map(ProductoXCajaRecord.fromRow).toList(growable: false);
  }

  ProductoXCajaRecord? getItemById(int idProductoXCaja) {
    final rows = rawDb.select(
      'SELECT * FROM tbl_producto_x_caja WHERE id_producto_x_caja = ? LIMIT 1;',
      [idProductoXCaja],
    );
    return rows.isEmpty ? null : ProductoXCajaRecord.fromRow(rows.first);
  }

  int countActiveBoxesInAlmacen(int idAlmacen) {
    final rows = rawDb.select(
      '''
      SELECT count(*) AS total
      FROM tbl_caja c
      INNER JOIN tbl_almacen a ON a.id_almacen = c.id_almacen
      WHERE c.id_almacen = ?
        AND c.fecha_baja IS NULL
        AND a.fecha_baja IS NULL;
      ''',
      [idAlmacen],
    );
    return rows.first['total']! as int;
  }

  int countActiveItemsInAlmacen(int idAlmacen) {
    final rows = rawDb.select(
      '''
      SELECT count(*) AS total
      FROM tbl_producto_x_caja p
      INNER JOIN tbl_caja c ON c.id_caja = p.id_caja
      INNER JOIN tbl_almacen a ON a.id_almacen = c.id_almacen
      WHERE c.id_almacen = ?
        AND p.fecha_baja IS NULL
        AND c.fecha_baja IS NULL
        AND a.fecha_baja IS NULL;
      ''',
      [idAlmacen],
    );
    return rows.first['total']! as int;
  }

  int countAllActiveItems() {
    final rows = rawDb.select('''
      SELECT count(*) AS total
      FROM tbl_producto_x_caja p
      INNER JOIN tbl_caja c ON c.id_caja = p.id_caja
      INNER JOIN tbl_almacen a ON a.id_almacen = c.id_almacen
      WHERE p.fecha_baja IS NULL
        AND c.fecha_baja IS NULL
        AND a.fecha_baja IS NULL;
    ''');
    return rows.first['total']! as int;
  }

  ArchivedEntitiesBundle getArchivedEntities() {
    final almRows = rawDb.select('''
      SELECT * FROM tbl_almacen
      WHERE fecha_baja IS NOT NULL
      ORDER BY fecha_baja DESC, id_almacen DESC;
    ''');
    final cajaRows = rawDb.select('''
      SELECT * FROM tbl_caja
      WHERE fecha_baja IS NOT NULL
      ORDER BY fecha_baja DESC, id_caja DESC;
    ''');
    final prodRows = rawDb.select('''
      SELECT * FROM tbl_producto_x_caja
      WHERE fecha_baja IS NOT NULL
      ORDER BY fecha_baja DESC, id_producto_x_caja DESC;
    ''');
    final catRows = rawDb.select('''
      SELECT * FROM tbl_catalogo
      WHERE fecha_baja IS NOT NULL
      ORDER BY fecha_baja DESC, id_catalogo DESC;
    ''');

    return ArchivedEntitiesBundle(
      almacenes: almRows.map(AlmacenRecord.fromRow).toList(growable: false),
      cajas: cajaRows.map(CajaRecord.fromRow).toList(growable: false),
      productos: prodRows
          .map(ProductoXCajaRecord.fromRow)
          .toList(growable: false),
      catalogo: catRows.map(CatalogoRecord.fromRow).toList(growable: false),
    );
  }

  // ================= BÚSQUEDA RÁPIDA FTS5 =================

  FtsSearchResults searchFts5(String rawQuery) {
    final trimmed = rawQuery.trim();
    if (trimmed.isEmpty) {
      return const FtsSearchResults();
    }

    final almIds = <int>[];
    final almSeen = <int>{};
    final cajaIds = <int>[];
    final cajaSeen = <int>{};
    final prodIds = <int>[];
    final prodSeen = <int>{};

    // Acceso rápido por #ID numérico directo (ej. "#14" o "14")
    final numericCandidate = trimmed.startsWith('#')
        ? trimmed.substring(1).trim()
        : trimmed;
    final directId = int.tryParse(numericCandidate);
    if (directId != null) {
      final caja = getCajaById(directId);
      if (caja != null && caja.isActive) {
        final alm = getAlmacenById(caja.idAlmacen);
        if (alm != null && alm.isActive && cajaSeen.add(caja.idCaja)) {
          cajaIds.add(caja.idCaja);
        }
      }
      final alm = getAlmacenById(directId);
      if (alm != null && alm.isActive && almSeen.add(alm.idAlmacen)) {
        almIds.add(alm.idAlmacen);
      }
    }

    final tokens = RegExp(r'[\p{L}\p{N}]+', unicode: true)
        .allMatches(trimmed)
        .map((m) => m.group(0)!)
        .where((t) => t.isNotEmpty)
        .toList(growable: false);

    if (tokens.isNotEmpty) {
      final matchExpr = tokens.map((t) => '"$t"*').join(' AND ');
      final ftsRows = rawDb.select(
        '''
        SELECT tipo_entidad, CAST(id_referencia AS INTEGER) AS ref_id
        FROM fts_inventario
        WHERE fts_inventario MATCH ?
        ORDER BY bm25(fts_inventario)
        LIMIT 120;
        ''',
        [matchExpr],
      );

      for (final row in ftsRows) {
        final tipo = row['tipo_entidad'] as String?;
        final refId = row['ref_id'] as int?;
        if (tipo == null || refId == null) continue;
        switch (tipo) {
          case 'almacen':
            if (almSeen.add(refId)) almIds.add(refId);
          case 'caja':
            if (cajaSeen.add(refId)) cajaIds.add(refId);
          case 'producto':
            if (prodSeen.add(refId)) prodIds.add(refId);
        }
      }
    }

    final almacenes = <AlmacenRecord>[];
    for (final id in almIds) {
      final a = getAlmacenById(id);
      if (a != null && a.isActive) almacenes.add(a);
    }

    final cajas = <CajaRecord>[];
    for (final id in cajaIds) {
      final c = getCajaById(id);
      if (c != null && c.isActive) {
        final a = getAlmacenById(c.idAlmacen);
        if (a != null && a.isActive) cajas.add(c);
      }
    }

    final productos = <ProductoConUbicacion>[];
    for (final id in prodIds) {
      final p = getItemById(id);
      if (p == null || !p.isActive) continue;
      final c = getCajaById(p.idCaja);
      if (c == null || !c.isActive) continue;
      final a = getAlmacenById(c.idAlmacen);
      if (a == null || !a.isActive) continue;
      productos.add(ProductoConUbicacion(item: p, caja: c, almacen: a));
    }

    return FtsSearchResults(
      almacenes: almacenes,
      cajas: cajas,
      productos: productos,
    );
  }

  ProductoConUbicacion _mapProductoConUbicacion(Map<String, Object?> row) {
    final item = ProductoXCajaRecord(
      idProductoXCaja: row['id_producto_x_caja']! as int,
      nombre: row['p_nombre']! as String,
      descripcion: row['p_descripcion'] as String?,
      fotos: decodeFotosJson(row['p_fotos']),
      mostrarCantidad: (row['mostrar_cantidad']! as int) != 0,
      cantidad: row['cantidad']! as int,
      fechaAlta: row['p_fecha_alta']! as String,
      fechaModificacion: row['p_fecha_modificacion']! as String,
      fechaBaja: row['p_fecha_baja'] as String?,
      idCatalogo: row['id_catalogo'] as int?,
      idCaja: row['id_caja']! as int,
    );
    final caja = CajaRecord(
      idCaja: row['id_caja']! as int,
      nombre: row['c_nombre']! as String,
      descripcion: row['c_descripcion'] as String?,
      fotos: decodeFotosJson(row['c_fotos']),
      fechaAlta: row['c_fecha_alta']! as String,
      fechaModificacion: row['c_fecha_modificacion']! as String,
      fechaBaja: row['c_fecha_baja'] as String?,
      idAlmacen: row['id_almacen']! as int,
    );
    final almacen = AlmacenRecord(
      idAlmacen: row['id_almacen']! as int,
      ubicacion: row['ubicacion']! as String,
      descripcion: row['a_descripcion'] as String?,
      fotos: decodeFotosJson(row['a_fotos']),
      fechaAlta: row['a_fecha_alta']! as String,
      fechaModificacion: row['a_fecha_modificacion']! as String,
      fechaBaja: row['a_fecha_baja'] as String?,
    );
    return ProductoConUbicacion(item: item, caja: caja, almacen: almacen);
  }

  // ================= ESCRITURAS TRANSACCIONALES =================

  AlmacenRecord createAlmacen({
    required String ubicacion,
    String? descripcion,
    List<String> fotos = const [],
  }) {
    return runInTransaction(() {
      final ts = _nowIso();
      rawDb.execute(
        '''
        INSERT INTO tbl_almacen (ubicacion, descripcion, fotos, fecha_alta, fecha_modificacion, fecha_baja)
        VALUES (?, ?, ?, ?, ?, NULL);
        ''',
        [
          ubicacion.trim(),
          (descripcion ?? '').trim(),
          encodeFotosJson(fotos),
          ts,
          ts,
        ],
      );
      return getAlmacenById(rawDb.lastInsertRowId)!;
    });
  }

  AlmacenRecord? updateAlmacen({
    required int idAlmacen,
    required String ubicacion,
    String? descripcion,
    List<String>? fotos,
  }) {
    return runInTransaction(() {
      final existing = getAlmacenById(idAlmacen);
      if (existing == null) return null;
      final ts = _nowIso();
      rawDb.execute(
        '''
        UPDATE tbl_almacen
        SET ubicacion = ?, descripcion = ?, fotos = ?, fecha_modificacion = ?
        WHERE id_almacen = ?;
        ''',
        [
          ubicacion.trim(),
          (descripcion ?? '').trim(),
          encodeFotosJson(fotos ?? existing.fotos),
          ts,
          idAlmacen,
        ],
      );
      return getAlmacenById(idAlmacen);
    });
  }

  AlmacenRecord? archiveAlmacen(int idAlmacen) {
    return runInTransaction(() {
      final ts = _nowIso();
      rawDb.execute(
        'UPDATE tbl_almacen SET fecha_baja = ?, fecha_modificacion = ? WHERE id_almacen = ?;',
        [ts, ts, idAlmacen],
      );
      return getAlmacenById(idAlmacen);
    });
  }

  AlmacenRecord? restoreAlmacen(int idAlmacen) {
    return runInTransaction(() {
      final ts = _nowIso();
      rawDb.execute(
        'UPDATE tbl_almacen SET fecha_baja = NULL, fecha_modificacion = ? WHERE id_almacen = ?;',
        [ts, idAlmacen],
      );
      return getAlmacenById(idAlmacen);
    });
  }

  CajaRecord createCaja({
    required int idAlmacen,
    required String nombre,
    String? descripcion,
    List<String> fotos = const [],
  }) {
    return runInTransaction(() {
      final ts = _nowIso();
      rawDb.execute(
        '''
        INSERT INTO tbl_caja (nombre, descripcion, fotos, fecha_alta, fecha_modificacion, fecha_baja, id_almacen)
        VALUES (?, ?, ?, ?, ?, NULL, ?);
        ''',
        [
          nombre.trim(),
          (descripcion ?? '').trim(),
          encodeFotosJson(fotos),
          ts,
          ts,
          idAlmacen,
        ],
      );
      return getCajaById(rawDb.lastInsertRowId)!;
    });
  }

  CajaRecord? updateCaja({
    required int idCaja,
    required String nombre,
    String? descripcion,
    int? idAlmacen,
    List<String>? fotos,
  }) {
    return runInTransaction(() {
      final existing = getCajaById(idCaja);
      if (existing == null) return null;
      final ts = _nowIso();
      rawDb.execute(
        '''
        UPDATE tbl_caja
        SET nombre = ?, descripcion = ?, fotos = ?, id_almacen = ?, fecha_modificacion = ?
        WHERE id_caja = ?;
        ''',
        [
          nombre.trim(),
          (descripcion ?? '').trim(),
          encodeFotosJson(fotos ?? existing.fotos),
          idAlmacen ?? existing.idAlmacen,
          ts,
          idCaja,
        ],
      );
      return getCajaById(idCaja);
    });
  }

  CajaRecord? archiveCaja(int idCaja) {
    return runInTransaction(() {
      final ts = _nowIso();
      rawDb.execute(
        'UPDATE tbl_caja SET fecha_baja = ?, fecha_modificacion = ? WHERE id_caja = ?;',
        [ts, ts, idCaja],
      );
      return getCajaById(idCaja);
    });
  }

  CajaRecord? restoreCaja(int idCaja) {
    return runInTransaction(() {
      final box = getCajaById(idCaja);
      if (box == null) return null;
      final ts = _nowIso();
      final alm = getAlmacenById(box.idAlmacen);
      if (alm != null && !alm.isActive) {
        rawDb.execute(
          'UPDATE tbl_almacen SET fecha_baja = NULL, fecha_modificacion = ? WHERE id_almacen = ?;',
          [ts, alm.idAlmacen],
        );
      }
      rawDb.execute(
        'UPDATE tbl_caja SET fecha_baja = NULL, fecha_modificacion = ? WHERE id_caja = ?;',
        [ts, idCaja],
      );
      return getCajaById(idCaja);
    });
  }

  CatalogoRecord createCatalogo({
    required String nombre,
    String? descripcion,
  }) {
    return runInTransaction(() {
      final ts = _nowIso();
      rawDb.execute(
        '''
        INSERT INTO tbl_catalogo (nombre, descripcion, fecha_alta, fecha_modificacion, fecha_baja)
        VALUES (?, ?, ?, ?, NULL);
        ''',
        [nombre.trim(), (descripcion ?? '').trim(), ts, ts],
      );
      return getCatalogoById(rawDb.lastInsertRowId)!;
    });
  }

  CatalogoRecord? updateCatalogo({
    required int idCatalogo,
    required String nombre,
    String? descripcion,
  }) {
    return runInTransaction(() {
      final ts = _nowIso();
      rawDb.execute(
        '''
        UPDATE tbl_catalogo
        SET nombre = ?, descripcion = ?, fecha_modificacion = ?
        WHERE id_catalogo = ?;
        ''',
        [nombre.trim(), (descripcion ?? '').trim(), ts, idCatalogo],
      );
      return getCatalogoById(idCatalogo);
    });
  }

  CatalogoRecord? archiveCatalogo(int idCatalogo) {
    return runInTransaction(() {
      final ts = _nowIso();
      rawDb.execute(
        'UPDATE tbl_catalogo SET fecha_baja = ?, fecha_modificacion = ? WHERE id_catalogo = ?;',
        [ts, ts, idCatalogo],
      );
      return getCatalogoById(idCatalogo);
    });
  }

  CatalogoRecord? restoreCatalogo(int idCatalogo) {
    return runInTransaction(() {
      final ts = _nowIso();
      rawDb.execute(
        'UPDATE tbl_catalogo SET fecha_baja = NULL, fecha_modificacion = ? WHERE id_catalogo = ?;',
        [ts, idCatalogo],
      );
      return getCatalogoById(idCatalogo);
    });
  }

  ProductoXCajaRecord addItemToCaja({
    required int idCaja,
    required String nombre,
    String? descripcion,
    List<String> fotos = const [],
    bool mostrarCantidad = false,
    int cantidad = 1,
    int? idCatalogo,
    bool saveToCatalog = false,
  }) {
    return runInTransaction(() {
      final ts = _nowIso();
      var resolvedCatalogId = idCatalogo;
      if (resolvedCatalogId == null && saveToCatalog) {
        rawDb.execute(
          '''
          INSERT INTO tbl_catalogo (nombre, descripcion, fecha_alta, fecha_modificacion, fecha_baja)
          VALUES (?, ?, ?, ?, NULL);
          ''',
          [nombre.trim(), (descripcion ?? '').trim(), ts, ts],
        );
        resolvedCatalogId = rawDb.lastInsertRowId;
      }

      final normalizedQty = mostrarCantidad ? (cantidad < 0 ? 0 : cantidad) : 1;
      rawDb.execute(
        '''
        INSERT INTO tbl_producto_x_caja (
          nombre, descripcion, fotos, mostrar_cantidad, cantidad,
          fecha_alta, fecha_modificacion, fecha_baja, id_catalogo, id_caja
        ) VALUES (?, ?, ?, ?, ?, ?, ?, NULL, ?, ?);
        ''',
        [
          nombre.trim(),
          (descripcion ?? '').trim(),
          encodeFotosJson(fotos),
          mostrarCantidad ? 1 : 0,
          normalizedQty,
          ts,
          ts,
          resolvedCatalogId,
          idCaja,
        ],
      );
      return getItemById(rawDb.lastInsertRowId)!;
    });
  }

  ProductoXCajaRecord? updateItem({
    required int idProductoXCaja,
    required String nombre,
    String? descripcion,
    List<String>? fotos,
    required bool mostrarCantidad,
    required int cantidad,
    int? idCatalogo,
    bool saveToCatalog = false,
  }) {
    return runInTransaction(() {
      final existing = getItemById(idProductoXCaja);
      if (existing == null) return null;
      final ts = _nowIso();
      var resolvedCatalogId = idCatalogo;
      if (resolvedCatalogId == null && saveToCatalog) {
        rawDb.execute(
          '''
          INSERT INTO tbl_catalogo (nombre, descripcion, fecha_alta, fecha_modificacion, fecha_baja)
          VALUES (?, ?, ?, ?, NULL);
          ''',
          [nombre.trim(), (descripcion ?? '').trim(), ts, ts],
        );
        resolvedCatalogId = rawDb.lastInsertRowId;
      }

      final normalizedQty = mostrarCantidad ? (cantidad < 0 ? 0 : cantidad) : 1;
      rawDb.execute(
        '''
        UPDATE tbl_producto_x_caja
        SET nombre = ?, descripcion = ?, fotos = ?, mostrar_cantidad = ?,
            cantidad = ?, id_catalogo = ?, fecha_modificacion = ?
        WHERE id_producto_x_caja = ?;
        ''',
        [
          nombre.trim(),
          (descripcion ?? '').trim(),
          encodeFotosJson(fotos ?? existing.fotos),
          mostrarCantidad ? 1 : 0,
          normalizedQty,
          resolvedCatalogId,
          ts,
          idProductoXCaja,
        ],
      );
      return getItemById(idProductoXCaja);
    });
  }

  ProductoXCajaRecord? adjustItemQty(int idProductoXCaja, int delta) {
    return runInTransaction(() {
      final item = getItemById(idProductoXCaja);
      if (item == null) return null;
      final nextQty = (item.cantidad + delta) < 0 ? 0 : (item.cantidad + delta);
      final ts = _nowIso();
      rawDb.execute(
        '''
        UPDATE tbl_producto_x_caja
        SET mostrar_cantidad = 1, cantidad = ?, fecha_modificacion = ?
        WHERE id_producto_x_caja = ?;
        ''',
        [nextQty, ts, idProductoXCaja],
      );
      return getItemById(idProductoXCaja);
    });
  }

  void moveItemUnits({
    required int idProductoXCaja,
    required int targetCajaId,
    required int qty,
  }) {
    runInTransaction(() {
      final src = getItemById(idProductoXCaja);
      if (src == null) {
        throw ArgumentError('Artículo no encontrado.');
      }
      if (targetCajaId == src.idCaja) {
        throw ArgumentError('Elegí una caja destino distinta.');
      }
      final amount = src.mostrarCantidad ? qty : 1;
      if (amount < 1 || amount > src.cantidad) {
        throw ArgumentError('Cantidad inválida para mover.');
      }

      final ts = _nowIso();
      final candidates = getActiveItemsInCaja(targetCajaId);
      ProductoXCajaRecord? existingTarget;
      for (final p in candidates) {
        if (src.idCatalogo != null && p.idCatalogo == src.idCatalogo) {
          existingTarget = p;
          break;
        }
        if (stripDiacritics(p.nombre) == stripDiacritics(src.nombre)) {
          existingTarget = p;
          break;
        }
      }

      if (existingTarget != null) {
        final mergedQty = existingTarget.cantidad + amount;
        final showQty =
            existingTarget.mostrarCantidad || src.mostrarCantidad || mergedQty > 1;
        final mergedFotos = <String>[
          ...existingTarget.fotos,
          for (final fid in src.fotos)
            if (!existingTarget.fotos.contains(fid)) fid,
        ];
        final cappedFotos = mergedFotos.length > 8
            ? mergedFotos.sublist(0, 8)
            : mergedFotos;
        rawDb.execute(
          '''
          UPDATE tbl_producto_x_caja
          SET cantidad = ?, mostrar_cantidad = ?, fotos = ?, fecha_modificacion = ?
          WHERE id_producto_x_caja = ?;
          ''',
          [
            mergedQty,
            showQty ? 1 : 0,
            encodeFotosJson(cappedFotos),
            ts,
            existingTarget.idProductoXCaja,
          ],
        );
      } else {
        rawDb.execute(
          '''
          INSERT INTO tbl_producto_x_caja (
            nombre, descripcion, fotos, mostrar_cantidad, cantidad,
            fecha_alta, fecha_modificacion, fecha_baja, id_catalogo, id_caja
          ) VALUES (?, ?, ?, ?, ?, ?, ?, NULL, ?, ?);
          ''',
          [
            src.nombre,
            src.descripcion,
            encodeFotosJson(src.fotos),
            src.mostrarCantidad ? 1 : 0,
            amount,
            ts,
            ts,
            src.idCatalogo,
            targetCajaId,
          ],
        );
      }

      if (amount == src.cantidad) {
        rawDb.execute(
          '''
          UPDATE tbl_producto_x_caja
          SET cantidad = 0, fecha_baja = ?, fecha_modificacion = ?
          WHERE id_producto_x_caja = ?;
          ''',
          [ts, ts, src.idProductoXCaja],
        );
      } else {
        rawDb.execute(
          '''
          UPDATE tbl_producto_x_caja
          SET cantidad = ?, fecha_modificacion = ?
          WHERE id_producto_x_caja = ?;
          ''',
          [src.cantidad - amount, ts, src.idProductoXCaja],
        );
      }
    });
  }

  ProductoXCajaRecord? archiveItem(int idProductoXCaja) {
    return runInTransaction(() {
      final ts = _nowIso();
      rawDb.execute(
        '''
        UPDATE tbl_producto_x_caja
        SET fecha_baja = ?, fecha_modificacion = ?
        WHERE id_producto_x_caja = ?;
        ''',
        [ts, ts, idProductoXCaja],
      );
      return getItemById(idProductoXCaja);
    });
  }

  ProductoXCajaRecord? restoreItem(int idProductoXCaja) {
    return runInTransaction(() {
      final item = getItemById(idProductoXCaja);
      if (item == null) return null;
      final ts = _nowIso();
      final box = getCajaById(item.idCaja);
      if (box != null) {
        final alm = getAlmacenById(box.idAlmacen);
        if (alm != null && !alm.isActive) {
          rawDb.execute(
            'UPDATE tbl_almacen SET fecha_baja = NULL, fecha_modificacion = ? WHERE id_almacen = ?;',
            [ts, alm.idAlmacen],
          );
        }
        if (!box.isActive) {
          rawDb.execute(
            'UPDATE tbl_caja SET fecha_baja = NULL, fecha_modificacion = ? WHERE id_caja = ?;',
            [ts, box.idCaja],
          );
        }
      }
      rawDb.execute(
        '''
        UPDATE tbl_producto_x_caja
        SET fecha_baja = NULL, fecha_modificacion = ?
        WHERE id_producto_x_caja = ?;
        ''',
        [ts, idProductoXCaja],
      );
      return getItemById(idProductoXCaja);
    });
  }

  /// Todos los `fileId` de fotos referenciados por filas activas o en papelera.
  Set<String> allReferencedPhotoIds() {
    final referenced = <String>{};
    for (final table in const [
      'tbl_almacen',
      'tbl_caja',
      'tbl_producto_x_caja',
    ]) {
      final rows = rawDb.select(
        'SELECT fotos FROM $table WHERE fotos IS NOT NULL;',
      );
      for (final r in rows) {
        referenced.addAll(decodeFotosJson(r['fotos']));
      }
    }
    return referenced;
  }

  /// Devuelve únicamente los `fileId` de `candidateIds` que ya no están
  /// referenciados en ninguna fila activa ni archivada de SQLite.
  List<String> filterUnreferencedPhotoIds(Iterable<String> candidateIds) {
    final candidates = candidateIds
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet();
    if (candidates.isEmpty) return const [];

    final referenced = allReferencedPhotoIds();
    return candidates
        .where((fid) => !referenced.contains(fid))
        .toList(growable: false);
  }

  /// Calcula la cantidad total de fotos únicas asociadas a una entidad en
  /// papelera (incluyendo hijos en cascada para almacenes y cajas).
  int countCascadePhotosForEntity(String kind, int id) {
    final ids = <String>{};
    switch (kind) {
      case 'producto':
        final it = getItemById(id);
        if (it != null) ids.addAll(it.fotos);
      case 'caja':
        final box = getCajaById(id);
        if (box != null) {
          ids.addAll(box.fotos);
          final rows = rawDb.select(
            'SELECT fotos FROM tbl_producto_x_caja WHERE id_caja = ?;',
            [id],
          );
          for (final r in rows) {
            ids.addAll(decodeFotosJson(r['fotos']));
          }
        }
      case 'almacen':
        final alm = getAlmacenById(id);
        if (alm != null) {
          ids.addAll(alm.fotos);
          final boxes = rawDb.select(
            'SELECT id_caja, fotos FROM tbl_caja WHERE id_almacen = ?;',
            [id],
          );
          for (final b in boxes) {
            final cid = b['id_caja']! as int;
            ids.addAll(decodeFotosJson(b['fotos']));
            final items = rawDb.select(
              'SELECT fotos FROM tbl_producto_x_caja WHERE id_caja = ?;',
              [cid],
            );
            for (final r in items) {
              ids.addAll(decodeFotosJson(r['fotos']));
            }
          }
        }
    }
    return ids.length;
  }

  /// Purga físicamente un registro en papelera y devuelve la lista de `fileId`
  /// de fotos asociadas que quedaron sin referencias para su eliminación en Drive.
  List<String> purgeEntity(String kind, int id) {
    return runInTransaction(() {
      final candidates = _purgeEntityInternal(kind, id);
      return filterUnreferencedPhotoIds(candidates);
    });
  }

  List<String> purgeAllArchived({String filterKind = 'all'}) {
    return runInTransaction(() {
      final archived = getArchivedEntities();
      final deletedFileIds = <String>[];

      if (filterKind == 'all' || filterKind == 'producto') {
        for (final p in archived.productos) {
          deletedFileIds.addAll(
            _purgeEntityInternal('producto', p.idProductoXCaja),
          );
        }
      }
      if (filterKind == 'all' || filterKind == 'caja') {
        for (final c in archived.cajas) {
          deletedFileIds.addAll(_purgeEntityInternal('caja', c.idCaja));
        }
      }
      if (filterKind == 'all' || filterKind == 'almacen') {
        for (final a in archived.almacenes) {
          deletedFileIds.addAll(_purgeEntityInternal('almacen', a.idAlmacen));
        }
      }
      if (filterKind == 'all' || filterKind == 'catalogo') {
        for (final cat in archived.catalogo) {
          deletedFileIds.addAll(
            _purgeEntityInternal('catalogo', cat.idCatalogo),
          );
        }
      }
      return filterUnreferencedPhotoIds(deletedFileIds);
    });
  }

  List<String> _purgeEntityInternal(String kind, int id) {
    final photoIds = <String>[];
    switch (kind) {
      case 'catalogo':
        rawDb.execute(
          'UPDATE tbl_producto_x_caja SET id_catalogo = NULL WHERE id_catalogo = ?;',
          [id],
        );
        rawDb.execute('DELETE FROM tbl_catalogo WHERE id_catalogo = ?;', [id]);
      case 'producto':
        final item = getItemById(id);
        if (item != null) {
          photoIds.addAll(item.fotos);
          rawDb.execute(
            'DELETE FROM tbl_producto_x_caja WHERE id_producto_x_caja = ?;',
            [id],
          );
        }
      case 'caja':
        final box = getCajaById(id);
        if (box != null) {
          photoIds.addAll(box.fotos);
          final items = rawDb.select(
            'SELECT fotos FROM tbl_producto_x_caja WHERE id_caja = ?;',
            [id],
          );
          for (final r in items) {
            photoIds.addAll(decodeFotosJson(r['fotos']));
          }
          rawDb.execute(
            'DELETE FROM tbl_producto_x_caja WHERE id_caja = ?;',
            [id],
          );
          rawDb.execute('DELETE FROM tbl_caja WHERE id_caja = ?;', [id]);
        }
      case 'almacen':
        final alm = getAlmacenById(id);
        if (alm != null) {
          photoIds.addAll(alm.fotos);
          final boxes = rawDb.select(
            'SELECT id_caja, fotos FROM tbl_caja WHERE id_almacen = ?;',
            [id],
          );
          for (final b in boxes) {
            final cid = b['id_caja']! as int;
            photoIds.addAll(decodeFotosJson(b['fotos']));
            final items = rawDb.select(
              'SELECT fotos FROM tbl_producto_x_caja WHERE id_caja = ?;',
              [cid],
            );
            for (final r in items) {
              photoIds.addAll(decodeFotosJson(r['fotos']));
            }
            rawDb.execute(
              'DELETE FROM tbl_producto_x_caja WHERE id_caja = ?;',
              [cid],
            );
          }
          rawDb.execute('DELETE FROM tbl_caja WHERE id_almacen = ?;', [id]);
          rawDb.execute(
            'DELETE FROM tbl_almacen WHERE id_almacen = ?;',
            [id],
          );
        }
    }
    return photoIds;
  }
}
