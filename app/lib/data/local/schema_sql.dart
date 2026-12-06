/// Definición SQL canónica del esquema `v1` de `inventario.db`,
/// triggers automáticos de `fts_inventario` (`FTS5`) y estructura de migraciones.
library;

const int kSupportedDbUserVersion = 1;

class SqliteMigrationStep {
  const SqliteMigrationStep({
    required this.fromVersion,
    required this.toVersion,
    required this.statements,
  });

  final int fromVersion;
  final int toVersion;
  final List<String> statements;
}

/// Esquema inicial `user_version = 1` alineado estrictamente con `docs/base_de_datos.md`.
const List<String> kSchemaV1Statements = [
  '''
  CREATE TABLE IF NOT EXISTS tbl_almacen (
    id_almacen INTEGER PRIMARY KEY AUTOINCREMENT,
    ubicacion TEXT NOT NULL CHECK (length(trim(ubicacion)) > 0),
    descripcion TEXT,
    fotos TEXT CHECK (fotos IS NULL OR json_valid(fotos)),
    fecha_alta TEXT NOT NULL,
    fecha_modificacion TEXT NOT NULL,
    fecha_baja TEXT
  );
  ''',
  '''
  CREATE TABLE IF NOT EXISTS tbl_caja (
    id_caja INTEGER PRIMARY KEY AUTOINCREMENT,
    nombre TEXT NOT NULL CHECK (length(trim(nombre)) > 0),
    descripcion TEXT,
    fotos TEXT CHECK (fotos IS NULL OR json_valid(fotos)),
    fecha_alta TEXT NOT NULL,
    fecha_modificacion TEXT NOT NULL,
    fecha_baja TEXT,
    id_almacen INTEGER NOT NULL,
    FOREIGN KEY (id_almacen) REFERENCES tbl_almacen(id_almacen)
      ON UPDATE CASCADE ON DELETE RESTRICT
  );
  ''',
  '''
  CREATE TABLE IF NOT EXISTS tbl_catalogo (
    id_catalogo INTEGER PRIMARY KEY AUTOINCREMENT,
    nombre TEXT NOT NULL CHECK (length(trim(nombre)) > 0),
    descripcion TEXT,
    fecha_alta TEXT NOT NULL,
    fecha_modificacion TEXT NOT NULL,
    fecha_baja TEXT
  );
  ''',
  '''
  CREATE TABLE IF NOT EXISTS tbl_producto_x_caja (
    id_producto_x_caja INTEGER PRIMARY KEY AUTOINCREMENT,
    nombre TEXT NOT NULL CHECK (length(trim(nombre)) > 0),
    descripcion TEXT,
    fotos TEXT CHECK (fotos IS NULL OR json_valid(fotos)),
    mostrar_cantidad INTEGER NOT NULL DEFAULT 0 CHECK (mostrar_cantidad IN (0, 1)),
    cantidad INTEGER NOT NULL DEFAULT 1 CHECK (cantidad >= 0),
    fecha_alta TEXT NOT NULL,
    fecha_modificacion TEXT NOT NULL,
    fecha_baja TEXT,
    id_catalogo INTEGER,
    id_caja INTEGER NOT NULL,
    FOREIGN KEY (id_catalogo) REFERENCES tbl_catalogo(id_catalogo)
      ON UPDATE CASCADE ON DELETE SET NULL,
    FOREIGN KEY (id_caja) REFERENCES tbl_caja(id_caja)
      ON UPDATE CASCADE ON DELETE RESTRICT
  );
  ''',
  'CREATE INDEX IF NOT EXISTS idx_almacen_baja ON tbl_almacen(fecha_baja);',
  'CREATE INDEX IF NOT EXISTS idx_caja_almacen_baja ON tbl_caja(id_almacen, fecha_baja);',
  'CREATE INDEX IF NOT EXISTS idx_catalogo_baja ON tbl_catalogo(fecha_baja);',
  'CREATE INDEX IF NOT EXISTS idx_producto_caja_baja ON tbl_producto_x_caja(id_caja, fecha_baja);',
  'CREATE INDEX IF NOT EXISTS idx_producto_catalogo_baja ON tbl_producto_x_caja(id_catalogo, fecha_baja);',
  '''
  CREATE VIRTUAL TABLE IF NOT EXISTS fts_inventario USING fts5(
    tipo_entidad,
    id_referencia UNINDEXED,
    id_caja UNINDEXED,
    titulo,
    detalle,
    tokenize = 'unicode61 remove_diacritics 2'
  );
  ''',

  // ================= TRIGGERS FTS5: tbl_almacen (tag rowid = id * 4 + 1) =================
  '''
  CREATE TRIGGER IF NOT EXISTS trg_almacen_ai AFTER INSERT ON tbl_almacen
  WHEN NEW.fecha_baja IS NULL
  BEGIN
    INSERT OR REPLACE INTO fts_inventario(rowid, tipo_entidad, id_referencia, id_caja, titulo, detalle)
    VALUES (
      NEW.id_almacen * 4 + 1,
      'almacen',
      NEW.id_almacen,
      NULL,
      NEW.ubicacion,
      COALESCE(NEW.descripcion, '')
    );
  END;
  ''',
  '''
  CREATE TRIGGER IF NOT EXISTS trg_almacen_ad AFTER DELETE ON tbl_almacen
  BEGIN
    DELETE FROM fts_inventario WHERE rowid = OLD.id_almacen * 4 + 1;
  END;
  ''',
  '''
  CREATE TRIGGER IF NOT EXISTS trg_almacen_au AFTER UPDATE ON tbl_almacen
  BEGIN
    DELETE FROM fts_inventario WHERE rowid = OLD.id_almacen * 4 + 1;

    -- Si el almacén pasó a papelera, retirar sus cajas e ítems del índice activo
    DELETE FROM fts_inventario
    WHERE NEW.fecha_baja IS NOT NULL
      AND rowid IN (
        SELECT c.id_caja * 4 + 2 FROM tbl_caja c WHERE c.id_almacen = NEW.id_almacen
        UNION ALL
        SELECT p.id_producto_x_caja * 4 + 3
        FROM tbl_producto_x_caja p
        INNER JOIN tbl_caja c ON c.id_caja = p.id_caja
        WHERE c.id_almacen = NEW.id_almacen
      );

    -- Si el almacén está activo, reindexarlo
    INSERT OR REPLACE INTO fts_inventario(rowid, tipo_entidad, id_referencia, id_caja, titulo, detalle)
    SELECT
      NEW.id_almacen * 4 + 1,
      'almacen',
      NEW.id_almacen,
      NULL,
      NEW.ubicacion,
      COALESCE(NEW.descripcion, '')
    WHERE NEW.fecha_baja IS NULL;

    -- Actualizar o restaurar cajas activas dependientes
    INSERT OR REPLACE INTO fts_inventario(rowid, tipo_entidad, id_referencia, id_caja, titulo, detalle)
    SELECT
      c.id_caja * 4 + 2,
      'caja',
      c.id_caja,
      c.id_caja,
      c.nombre,
      TRIM(COALESCE(c.descripcion, '') || ' ' || NEW.ubicacion || ' #' || c.id_caja)
    FROM tbl_caja c
    WHERE NEW.fecha_baja IS NULL
      AND c.id_almacen = NEW.id_almacen
      AND c.fecha_baja IS NULL;

    -- Actualizar o restaurar productos activos dependientes
    INSERT OR REPLACE INTO fts_inventario(rowid, tipo_entidad, id_referencia, id_caja, titulo, detalle)
    SELECT
      p.id_producto_x_caja * 4 + 3,
      'producto',
      p.id_producto_x_caja,
      p.id_caja,
      p.nombre,
      TRIM(
        COALESCE(p.descripcion, '') || ' ' ||
        COALESCE((SELECT cat.nombre FROM tbl_catalogo cat WHERE cat.id_catalogo = p.id_catalogo AND cat.fecha_baja IS NULL), '') || ' ' ||
        c.nombre || ' ' || NEW.ubicacion
      )
    FROM tbl_producto_x_caja p
    INNER JOIN tbl_caja c ON c.id_caja = p.id_caja
    WHERE NEW.fecha_baja IS NULL
      AND c.id_almacen = NEW.id_almacen
      AND c.fecha_baja IS NULL
      AND p.fecha_baja IS NULL;
  END;
  ''',

  // ================= TRIGGERS FTS5: tbl_caja (tag rowid = id * 4 + 2) =================
  '''
  CREATE TRIGGER IF NOT EXISTS trg_caja_ai AFTER INSERT ON tbl_caja
  WHEN NEW.fecha_baja IS NULL
    AND EXISTS (
      SELECT 1 FROM tbl_almacen a
      WHERE a.id_almacen = NEW.id_almacen AND a.fecha_baja IS NULL
    )
  BEGIN
    INSERT OR REPLACE INTO fts_inventario(rowid, tipo_entidad, id_referencia, id_caja, titulo, detalle)
    VALUES (
      NEW.id_caja * 4 + 2,
      'caja',
      NEW.id_caja,
      NEW.id_caja,
      NEW.nombre,
      TRIM(
        COALESCE(NEW.descripcion, '') || ' ' ||
        COALESCE((SELECT a.ubicacion FROM tbl_almacen a WHERE a.id_almacen = NEW.id_almacen), '') ||
        ' #' || NEW.id_caja
      )
    );
  END;
  ''',
  '''
  CREATE TRIGGER IF NOT EXISTS trg_caja_ad AFTER DELETE ON tbl_caja
  BEGIN
    DELETE FROM fts_inventario WHERE rowid = OLD.id_caja * 4 + 2;
  END;
  ''',
  '''
  CREATE TRIGGER IF NOT EXISTS trg_caja_au AFTER UPDATE ON tbl_caja
  BEGIN
    DELETE FROM fts_inventario WHERE rowid = OLD.id_caja * 4 + 2;

    DELETE FROM fts_inventario
    WHERE (
        NEW.fecha_baja IS NOT NULL
        OR NOT EXISTS (
          SELECT 1 FROM tbl_almacen a
          WHERE a.id_almacen = NEW.id_almacen AND a.fecha_baja IS NULL
        )
      )
      AND rowid IN (
        SELECT p.id_producto_x_caja * 4 + 3
        FROM tbl_producto_x_caja p
        WHERE p.id_caja = NEW.id_caja
      );

    INSERT OR REPLACE INTO fts_inventario(rowid, tipo_entidad, id_referencia, id_caja, titulo, detalle)
    SELECT
      NEW.id_caja * 4 + 2,
      'caja',
      NEW.id_caja,
      NEW.id_caja,
      NEW.nombre,
      TRIM(COALESCE(NEW.descripcion, '') || ' ' || a.ubicacion || ' #' || NEW.id_caja)
    FROM tbl_almacen a
    WHERE NEW.fecha_baja IS NULL
      AND a.id_almacen = NEW.id_almacen
      AND a.fecha_baja IS NULL;

    INSERT OR REPLACE INTO fts_inventario(rowid, tipo_entidad, id_referencia, id_caja, titulo, detalle)
    SELECT
      p.id_producto_x_caja * 4 + 3,
      'producto',
      p.id_producto_x_caja,
      p.id_caja,
      p.nombre,
      TRIM(
        COALESCE(p.descripcion, '') || ' ' ||
        COALESCE((SELECT cat.nombre FROM tbl_catalogo cat WHERE cat.id_catalogo = p.id_catalogo AND cat.fecha_baja IS NULL), '') || ' ' ||
        NEW.nombre || ' ' || a.ubicacion
      )
    FROM tbl_producto_x_caja p
    INNER JOIN tbl_almacen a ON a.id_almacen = NEW.id_almacen
    WHERE NEW.fecha_baja IS NULL
      AND a.fecha_baja IS NULL
      AND p.id_caja = NEW.id_caja
      AND p.fecha_baja IS NULL;
  END;
  ''',

  // ================= TRIGGERS FTS5: tbl_producto_x_caja (tag rowid = id * 4 + 3) =================
  '''
  CREATE TRIGGER IF NOT EXISTS trg_producto_ai AFTER INSERT ON tbl_producto_x_caja
  WHEN NEW.fecha_baja IS NULL
    AND EXISTS (
      SELECT 1
      FROM tbl_caja c
      INNER JOIN tbl_almacen a ON a.id_almacen = c.id_almacen
      WHERE c.id_caja = NEW.id_caja AND c.fecha_baja IS NULL AND a.fecha_baja IS NULL
    )
  BEGIN
    INSERT OR REPLACE INTO fts_inventario(rowid, tipo_entidad, id_referencia, id_caja, titulo, detalle)
    SELECT
      NEW.id_producto_x_caja * 4 + 3,
      'producto',
      NEW.id_producto_x_caja,
      NEW.id_caja,
      NEW.nombre,
      TRIM(
        COALESCE(NEW.descripcion, '') || ' ' ||
        COALESCE((SELECT cat.nombre FROM tbl_catalogo cat WHERE cat.id_catalogo = NEW.id_catalogo AND cat.fecha_baja IS NULL), '') || ' ' ||
        c.nombre || ' ' || a.ubicacion
      )
    FROM tbl_caja c
    INNER JOIN tbl_almacen a ON a.id_almacen = c.id_almacen
    WHERE c.id_caja = NEW.id_caja;
  END;
  ''',
  '''
  CREATE TRIGGER IF NOT EXISTS trg_producto_ad AFTER DELETE ON tbl_producto_x_caja
  BEGIN
    DELETE FROM fts_inventario WHERE rowid = OLD.id_producto_x_caja * 4 + 3;
  END;
  ''',
  '''
  CREATE TRIGGER IF NOT EXISTS trg_producto_au AFTER UPDATE ON tbl_producto_x_caja
  BEGIN
    DELETE FROM fts_inventario WHERE rowid = OLD.id_producto_x_caja * 4 + 3;

    INSERT OR REPLACE INTO fts_inventario(rowid, tipo_entidad, id_referencia, id_caja, titulo, detalle)
    SELECT
      NEW.id_producto_x_caja * 4 + 3,
      'producto',
      NEW.id_producto_x_caja,
      NEW.id_caja,
      NEW.nombre,
      TRIM(
        COALESCE(NEW.descripcion, '') || ' ' ||
        COALESCE((SELECT cat.nombre FROM tbl_catalogo cat WHERE cat.id_catalogo = NEW.id_catalogo AND cat.fecha_baja IS NULL), '') || ' ' ||
        c.nombre || ' ' || a.ubicacion
      )
    FROM tbl_caja c
    INNER JOIN tbl_almacen a ON a.id_almacen = c.id_almacen
    WHERE NEW.fecha_baja IS NULL
      AND c.id_caja = NEW.id_caja
      AND c.fecha_baja IS NULL
      AND a.fecha_baja IS NULL;
  END;
  ''',

  // ================= TRIGGER FTS5: tbl_catalogo actualización de nombre =================
  '''
  CREATE TRIGGER IF NOT EXISTS trg_catalogo_au AFTER UPDATE ON tbl_catalogo
  BEGIN
    INSERT OR REPLACE INTO fts_inventario(rowid, tipo_entidad, id_referencia, id_caja, titulo, detalle)
    SELECT
      p.id_producto_x_caja * 4 + 3,
      'producto',
      p.id_producto_x_caja,
      p.id_caja,
      p.nombre,
      TRIM(
        COALESCE(p.descripcion, '') || ' ' ||
        CASE WHEN NEW.fecha_baja IS NULL THEN NEW.nombre ELSE '' END || ' ' ||
        c.nombre || ' ' || a.ubicacion
      )
    FROM tbl_producto_x_caja p
    INNER JOIN tbl_caja c ON c.id_caja = p.id_caja
    INNER JOIN tbl_almacen a ON a.id_almacen = c.id_almacen
    WHERE p.id_catalogo = NEW.id_catalogo
      AND p.fecha_baja IS NULL
      AND c.fecha_baja IS NULL
      AND a.fecha_baja IS NULL;
  END;
  ''',
];
