import 'dart:io';

import 'package:boxhome/data/local/boxhome_database.dart';
import 'package:boxhome/data/local/schema_sql.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

void main() {
  group('BoxHomeDatabase — Esquema SQLite, FTS5 y PRAGMA user_version', () {
    test('activa PRAGMA foreign_keys = ON, JSON validado y fechas ISO-8601 UTC', () {
      final db = BoxHomeDatabase.openInMemory(
        clock: () => DateTime.utc(2026, 12, 5, 20, 30, 0),
      );
      addTearDown(db.close);

      expect(db.foreignKeysEnabled, isTrue);
      expect(db.userVersion, equals(kSupportedDbUserVersion));
      expect(db.verifyIntegrity(), isTrue);

      final alm = db.createAlmacen(
        ubicacion: 'Galpón - Piso de arriba',
        descripcion: 'Estantería metálica',
      );
      expect(alm.fechaAlta, equals('2026-12-05T20:30:00Z'));

      // Integridad referencial: rechaza caja con id_almacen inexistente
      expect(
        () => db.createCaja(idAlmacen: 999, nombre: 'Caja Huérfana'),
        throwsA(isA<SqliteException>()),
      );

      // CHECK json_valid(fotos): rechaza JSON malformado directo
      expect(
        () => db.rawDb.execute(
          '''
          INSERT INTO tbl_almacen (ubicacion, fotos, fecha_alta, fecha_modificacion)
          VALUES ('Invalido', '{no-json', '2026-12-05T20:30:00Z', '2026-12-05T20:30:00Z');
          ''',
        ),
        throwsA(isA<SqliteException>()),
      );
    });

    test('mantiene índice FTS5 sin diacríticos solo sobre registros activos', () {
      final db = BoxHomeDatabase.openInMemory();
      addTearDown(db.close);

      final galpon = db.createAlmacen(
        ubicacion: 'Galpón - Piso de arriba',
        descripcion: 'Fondo superior',
      );
      final armario = db.createAlmacen(ubicacion: 'Armario Pasillo');
      final caja14 = db.createCaja(
        idAlmacen: galpon.idAlmacen,
        nombre: 'Cosas de Navidad',
        descripcion: 'Tapa roja',
      );
      final cajaOtra = db.createCaja(
        idAlmacen: armario.idAlmacen,
        nombre: 'Cables TV',
      );

      // Carga directa sin catálogo (id_catalogo = NULL) + carga con catálogo
      final arbol = db.addItemToCaja(
        idCaja: caja14.idCaja,
        nombre: 'Árbol navideño plegable',
        mostrarCantidad: false,
      );
      final luces = db.addItemToCaja(
        idCaja: caja14.idCaja,
        nombre: 'Luces LED cálidas',
        descripcion: 'Guirnaldas de 10m',
        mostrarCantidad: true,
        cantidad: 3,
        saveToCatalog: true,
      );
      expect(arbol.idCatalogo, isNull);
      expect(luces.idCatalogo, isNotNull);

      // Búsqueda sin tildes ("arbol", "calidas", "galpon")
      expect(db.searchFts5('arbol').productos.length, equals(1));
      expect(db.searchFts5('calidas').productos.length, equals(1));
      expect(db.searchFts5('galpon').almacenes.length, equals(1));
      expect(db.searchFts5('#${caja14.idCaja}').cajas.first.idCaja, caja14.idCaja);

      // Enviar ítem a papelera lo quita inmediatamente de FTS5
      db.archiveItem(arbol.idProductoXCaja);
      expect(db.searchFts5('arbol').productos, isEmpty);

      // Restaurar ítem lo reincorpora a FTS5
      db.restoreItem(arbol.idProductoXCaja);
      expect(db.searchFts5('arbol').productos.length, equals(1));

      // Archivar el almacén padre oculta también sus cajas y productos activos en FTS5
      db.archiveAlmacen(galpon.idAlmacen);
      expect(db.searchFts5('calidas').productos, isEmpty);
      expect(db.searchFts5('Navidad').cajas, isEmpty);

      // Restaurar el almacén reindexa la jerarquía activa
      db.restoreAlmacen(galpon.idAlmacen);
      expect(db.searchFts5('calidas').productos.length, equals(1));
      expect(db.searchFts5('Navidad').cajas.length, equals(1));

      // Movimiento atómico de unidades entre cajas
      db.moveItemUnits(
        idProductoXCaja: luces.idProductoXCaja,
        targetCajaId: cajaOtra.idCaja,
        qty: 2,
      );
      expect(db.getItemById(luces.idProductoXCaja)!.cantidad, equals(1));
      expect(db.getActiveItemsInCaja(cajaOtra.idCaja).first.cantidad, equals(2));
    });

    test('protege hacia adelante si user_version es mayor y migra si es menor', () {
      final tmpDir = Directory.systemTemp.createTempSync('boxhome_sqlite_test_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));

      final dbPath = p.join(tmpDir.path, 'inventario.db');

      // Inicializa en versión 1
      final dbV1 = BoxHomeDatabase.open(dbPath, supportedVersion: 1);
      dbV1.createAlmacen(ubicacion: 'Cocina');
      dbV1.close();

      // Migra incrementalmente 1 -> 2 dentro de transacción
      final dbV2 = BoxHomeDatabase.open(
        dbPath,
        supportedVersion: 2,
        migrations: const [
          SqliteMigrationStep(
            fromVersion: 1,
            toVersion: 2,
            statements: [
              'CREATE INDEX IF NOT EXISTS idx_test_v2 ON tbl_almacen(ubicacion);',
            ],
          ),
        ],
      );
      expect(dbV2.userVersion, equals(2));
      expect(dbV2.getActiveAlmacenes().single.ubicacion, equals('Cocina'));
      dbV2.close();

      // Abrir archivo v2 desde un binario que solo soporta v1 debe detener la carga
      expect(
        () => BoxHomeDatabase.open(dbPath, supportedVersion: 1),
        throwsA(isA<UnsupportedSchemaVersionException>()),
      );
    });
  });
}
