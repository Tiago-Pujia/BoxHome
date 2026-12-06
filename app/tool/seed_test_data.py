#!/usr/bin/env python3
"""Script de testing para poblar inventario.db de BoxHome con datos de prueba.

Uso:
  python3 app/tool/seed_test_data.py
  python3 app/tool/seed_test_data.py --reset
  python3 app/tool/seed_test_data.py --db /ruta/a/inventario.db
"""

import argparse
import json
import os
import sqlite3
import sys
from datetime import datetime, timedelta, timezone
from pathlib import Path

DEFAULT_LINUX_DB = (
    Path.home()
    / ".local"
    / "share"
    / "io.github.tiago_pujia.boxhome"
    / "boxhome_workspace"
    / "inventario.db"
)


def seed_database(db_path: Path, reset: bool = False) -> dict:
    if not db_path.exists():
        raise FileNotFoundError(
            f"No existe la base SQLite en {db_path}. Abrí BoxHome al menos una vez para inicializar el esquema."
        )

    conn = sqlite3.connect(str(db_path))
    conn.execute("PRAGMA foreign_keys = ON;")
    cur = conn.cursor()

    uv = cur.execute("PRAGMA user_version;").fetchone()[0]
    if uv < 1:
        conn.close()
        raise RuntimeError(
            f"Esquema no inicializado (PRAGMA user_version={uv}) en {db_path}."
        )

    if reset:
        cur.execute("DELETE FROM tbl_producto_x_caja;")
        cur.execute("DELETE FROM tbl_caja;")
        cur.execute("DELETE FROM tbl_catalogo;")
        cur.execute("DELETE FROM tbl_almacen;")
        cur.execute("DELETE FROM sqlite_sequence;")

    base_time = datetime(2026, 11, 1, 12, 0, 0, tzinfo=timezone.utc)
    step = 0

    def next_ts() -> str:
        nonlocal step
        step += 7
        return (base_time + timedelta(minutes=step)).strftime("%Y-%m-%dT%H:%M:%SZ")

    almacenes_activos = [
        ("Garaje y Taller", "Estantería metálica izquierda, banco de carpintería y herramientas eléctricas."),
        ("Altillo / Baulera", "Sector superior sobre el pasillo con cajas estacionales, valijas y recuerdos."),
        ("Armario del Pasillo", "Mueble empotrado central con botiquín, pilas, costura y llaves."),
        ("Escritorio y Estudio", "Biblioteca y cajoneras con electrónica, cables, papelería y repuestos PC."),
        ("Lavadero y Despensa", "Estantes altos con productos de limpieza, bolsas herméticas y conservas."),
        ("Cocina — Alacena Alta", "Módulos superiores para electrodomésticos pequeños, repostería y vajilla."),
        ("Dormitorio Principal — Placard", "Baulera superior con ropa de invierno, sábanas y acolchados."),
        ("Balcón y Galería", "Baúl exterior impermeable con macetas, sustrato y herramientas de jardín."),
        ("Sala de Estar — Mueble TV", "Compartimentos cerrados para consolas, juegos de mesa y controles."),
    ]

    catalogo_items = [
        ("Tornillos autoperforantes 3.5x25 mm", "Punta aguja para madera y durlock, cabeza Phillips."),
        ("Tarugos de nylon 6 mm", "Con tope para pared de ladrillo hueco o macizo."),
        ("Pilas alcalinas AA", "Pack estándar 1.5V larga duración."),
        ("Pilas alcalinas AAA", "Pack 1.5V para termómetros, linternas chicas y mandos."),
        ("Cable USB-C a USB-C 100W", "Cable mallado de 1.5 metros para carga rápida y datos."),
        ("Cable HDMI 2.1", "Longitud 2 metros, soporte 4K 120Hz."),
        ("Cinta aisladora negra PVC", "Rollo de 18 mm x 10 m resistente hasta 600V."),
        ("Cinta de enmascarar 24 mm", "Cinta de papel para pintura y rotulado temporal."),
        ("Precintos plásticos negros 200 mm", "Bolsa de nylon resistente a rayos UV."),
        ("Foco LED E27 cálido 9W", "Equivalente a 60W, temperatura 3000K luz cálida."),
        ("Guantes de trabajo nitrilo", "Talle L, palma antideslizante."),
        ("Bolsas herméticas Ziploc 20x25 cm", "Cierre doble reutilizable."),
        ("Resma de papel A4 75g", "Paquete de 500 hojas blancas multifunción."),
        ("Marcador indeleble negro punta media", "Apto para plástico, cartón y etiquetas."),
        ("Paño de microfibra 40x40 cm", "No raya pantallas ni superficies delicadas."),
        ("Batería botón CR2032 3V", "Litio para balanzas, placas y llaves."),
        ("Guirnalda LED cálida 10 m", "Cable transparente con 8 modos de iluminación."),
    ]

    estructura = {
        "Garaje y Taller": [
            ("Herramientas Manuales Pesadas", "Martillos, llaves combinadas y pinzas.", [
                ("Martillo galponero Stanley 20 oz", "Mango de fibra de vidrio antivibración.", None, 1, 1),
                ("Juego de llaves combinadas 8-19 mm", "Acero cromo-vanadio en soporte plástico.", None, 1, 1),
                ("Llave francesa ajustable 10 pulgadas", "Mordaza milimetrada.", None, 1, 1),
                ("Guantes de trabajo nitrilo", "Par limpio de repuesto.", "Guantes de trabajo nitrilo", 1, 3),
            ]),
            ("Tornillería y Fijaciones", "Organizador plástico con divisiones por medida.", [
                ("Tornillos autoperforantes 3.5x25 mm", "Caja chica casi llena.", "Tornillos autoperforantes 3.5x25 mm", 1, 140),
                ("Tarugos de nylon 6 mm", "Bolsa sellada para pared.", "Tarugos de nylon 6 mm", 1, 85),
                ("Tornillos tirafondo 6x50 mm", "Para ménsulas y soportes de TV.", None, 1, 24),
                ("Arandelas planas M6 galvanizadas", "Bolsita rotulada.", None, 1, 60),
            ]),
            ("Electricidad e Iluminación", "Insumos para reparaciones domiciliarias.", [
                ("Cinta aisladora negra PVC", "Rollos nuevos sin abrir.", "Cinta aisladora negra PVC", 1, 4),
                ("Foco LED E27 cálido 9W", "Repuestos para living y dormitorios.", "Foco LED E27 cálido 9W", 1, 6),
                ("Tester multímetro digital UNI-T", "Con puntas de prueba y pila 9V.", None, 1, 1),
                ("Pelacables automático", "Rango 0.2 a 6 mm².", None, 1, 1),
            ]),
            ("Pintura y Acabados", "Brochas, rodillos, cintas y lijas.", [
                ("Cinta de enmascarar 24 mm", "Para zócalos y marcos.", "Cinta de enmascarar 24 mm", 1, 5),
                ("Rodillo antigota 22 cm", "Con mango extensible corto.", None, 1, 2),
                ("Espátula acero inoxidable 75 mm", "Mango ergonómico rojo.", None, 1, 1),
            ]),
            ("Caja Vacía de Reserva (Taller)", "Caja plástica disponible para clasificar repuestos.", []),
        ],
        "Altillo / Baulera": [
            ("Decoración de Navidad", "Caja grande roja con adornos del árbol y luces.", [
                ("Guirnalda LED cálida 10 m", "Probadas en diciembre pasado.", "Guirnalda LED cálida 10 m", 1, 3),
                ("Esferas doradas y rojas", "Set irrompible de 6 cm.", None, 1, 36),
                ("Estrella puntera acrílica", "Con luz USB interna.", None, 0, 1),
            ]),
            ("Camping y Aire Libre", "Equipo de carpa, linternas y aislantes.", [
                ("Linterna frontal LED recargable", "Con vincha elástica.", None, 1, 2),
                ("Estacas de aluminio para carpa", "Bolsa con cordón naranja.", None, 1, 14),
                ("Pilas alcalinas AAA", "Para linternas auxiliares.", "Pilas alcalinas AAA", 1, 8),
            ]),
            ("Recuerdos y Álbumes", "Fotografías impresas y recuerdos familiares.", [
                ("Álbum fotográfico tapas de lino", "Viaje Patagonia 2023.", None, 0, 1),
                ("Cámara analógica 35 mm Pentax", "Con estuche de cuero original.", None, 0, 1),
            ]),
        ],
        "Armario del Pasillo": [
            ("Botiquín de Primeros Auxilios", "Elementos de curación revisados semestralmente.", [
                ("Gasas estériles 10x10 cm", "Sobres individuales cerrados.", None, 1, 20),
                ("Termómetro digital flexible", "Con estuche rígido.", None, 0, 1),
                ("Pilas alcalinas AAA", "Repuesto para tensiómetro.", "Pilas alcalinas AAA", 1, 4),
            ]),
            ("Pilas, Baterías y Linternas", "Organizador acrílico con probador de carga.", [
                ("Pilas alcalinas AA", "En organizador lado izquierdo.", "Pilas alcalinas AA", 1, 16),
                ("Batería botón CR2032 3V", "Blíster cerrado x5.", "Batería botón CR2032 3V", 1, 5),
                ("Linterna táctica aluminio 500 lm", "Siempre lista junto a la puerta.", None, 0, 1),
            ]),
        ],
        "Escritorio y Estudio": [
            ("Cables USB y Cargadores", "Bolsas zip rotuladas por tipo de conector.", [
                ("Cable USB-C a USB-C 100W", "Guardados con velcro.", "Cable USB-C a USB-C 100W", 1, 5),
                ("Cargador GaN 65W 3 puertos", "2x USB-C + 1x USB-A.", None, 1, 2),
                ("Precintos plásticos negros 200 mm", "Para ordenar cables.", "Precintos plásticos negros 200 mm", 1, 50),
            ]),
            ("Video, Audio y Conectividad", "Cables HDMI, DisplayPort y red.", [
                ("Cable HDMI 2.1", "Enroscados con velcro.", "Cable HDMI 2.1", 1, 3),
                ("Cable de red Ethernet Cat6 5 m", "Color azul flexible.", None, 1, 2),
            ]),
            ("Papelería y Etiquetas", "Resmas, rotuladores e insumos para etiquetas QR.", [
                ("Resma de papel A4 75g", "Paquetes sellados.", "Resma de papel A4 75g", 1, 3),
                ("Marcador indeleble negro punta media", "Para cajas de cartón.", "Marcador indeleble negro punta media", 1, 6),
                ("Rollos térmicos adhesivos 57x30 mm", "Para mini impresora térmica.", None, 1, 6),
            ]),
        ],
        "Lavadero y Despensa": [
            ("Insumos de Limpieza", "Repuestos de paños y bolsas.", [
                ("Paño de microfibra 40x40 cm", "Para vidrios y acero inoxidable.", "Paño de microfibra 40x40 cm", 1, 5),
                ("Bolsas herméticas Ziploc 20x25 cm", "Cajas nuevas en estante.", "Bolsas herméticas Ziploc 20x25 cm", 1, 40),
            ]),
            ("Despensa Seca y Conservas", "Stock no perecedero rotulado por fecha.", [
                ("Café en grano tostado 500g", "Paquetes al vacío.", None, 1, 3),
                ("Latas de tomate triturado 400g", "Vencimiento 2028.", None, 1, 6),
            ]),
        ],
        "Cocina — Alacena Alta": [
            ("Repostería y Moldes", "Moldes desmontables y balanza.", [
                ("Molde desmontable antiadherente 24 cm", "Con base texturada.", None, 0, 1),
                ("Balanza digital de cocina 5 kg", "Plataforma acero inoxidable.", None, 0, 1),
                ("Batería botón CR2032 3V", "Repuesto para balanza.", "Batería botón CR2032 3V", 1, 1),
            ]),
        ],
        "Dormitorio Principal — Placard": [
            ("Ropa de Invierno y Abrigo", "Bolsas al vacío en estante superior.", [
                ("Campera térmica impermeable negra", "Talle M en bolsa al vacío.", None, 0, 1),
                ("Sweaters de lana merino", "Doblados con lavanda.", None, 1, 4),
            ]),
        ],
        "Balcón y Galería": [
            ("Jardinería y Macetas", "Herramientas de mano y fertilizante.", [
                ("Tijera de podar bypass", "Hoja afilada y traba de seguridad.", None, 0, 1),
                ("Guantes de trabajo nitrilo", "Para trasplante y tierra.", "Guantes de trabajo nitrilo", 1, 2),
            ]),
        ],
        "Sala de Estar — Mueble TV": [
            ("Consolas y Juegos de Mesa", "Controles, cables y juegos completos.", [
                ("Control inalámbrico Pro Controller", "Cargado vía USB-C.", None, 1, 2),
                ("Catan Edición Básica", "Todas las losetas completas.", None, 0, 1),
                ("Pilas alcalinas AA", "Para controles antiguos.", "Pilas alcalinas AA", 1, 8),
            ]),
        ],
    }

    almacen_ids = {}
    for ubicacion, desc in almacenes_activos:
        ts = next_ts()
        cur.execute(
            """
            INSERT INTO tbl_almacen (ubicacion, descripcion, fotos, fecha_alta, fecha_modificacion, fecha_baja)
            VALUES (?, ?, '[]', ?, ?, NULL)
            """,
            (ubicacion, desc, ts, ts),
        )
        almacen_ids[ubicacion] = cur.lastrowid

    # 1 almacén en papelera + 1 caja + 1 producto archivados
    ts_old = next_ts()
    ts_del = next_ts()
    cur.execute(
        """
        INSERT INTO tbl_almacen (ubicacion, descripcion, fotos, fecha_alta, fecha_modificacion, fecha_baja)
        VALUES (?, ?, '[]', ?, ?, ?)
        """,
        ("Depósito Patio Viejo (Desarmado)", "Espacio archivado de prueba.", ts_old, ts_del, ts_del),
    )
    baja_alm_id = cur.lastrowid
    cur.execute(
        """
        INSERT INTO tbl_caja (nombre, descripcion, fotos, fecha_alta, fecha_modificacion, fecha_baja, id_almacen)
        VALUES (?, ?, '[]', ?, ?, ?, ?)
        """,
        ("Caja Vieja de Chatarra", "Archivada junto con el depósito viejo.", ts_old, ts_del, ts_del, baja_alm_id),
    )
    baja_caja_id = cur.lastrowid
    cur.execute(
        """
        INSERT INTO tbl_producto_x_caja
          (nombre, descripcion, fotos, mostrar_cantidad, cantidad, fecha_alta, fecha_modificacion, fecha_baja, id_catalogo, id_caja)
        VALUES (?, ?, '[]', 0, 1, ?, ?, ?, NULL, ?)
        """,
        ("Cable coaxial cortado", "Elemento archivado de prueba.", ts_old, ts_del, ts_del, baja_caja_id),
    )

    catalogo_ids = {}
    for nombre, desc in catalogo_items:
        ts = next_ts()
        cur.execute(
            """
            INSERT INTO tbl_catalogo (nombre, descripcion, fecha_alta, fecha_modificacion, fecha_baja)
            VALUES (?, ?, ?, ?, NULL)
            """,
            (nombre, desc, ts, ts),
        )
        catalogo_ids[nombre] = cur.lastrowid

    # 1 elemento de catálogo archivado
    cur.execute(
        """
        INSERT INTO tbl_catalogo (nombre, descripcion, fecha_alta, fecha_modificacion, fecha_baja)
        VALUES (?, ?, ?, ?, ?)
        """,
        ("Lámpara halógena dicroica 50W", "Reemplazada por LED.", ts_old, ts_del, ts_del),
    )

    first_caja_id = None
    for alm_nombre, cajas in estructura.items():
        id_almacen = almacen_ids[alm_nombre]
        for caja_nombre, caja_desc, productos in cajas:
            ts_c = next_ts()
            cur.execute(
                """
                INSERT INTO tbl_caja (nombre, descripcion, fotos, fecha_alta, fecha_modificacion, fecha_baja, id_almacen)
                VALUES (?, ?, '[]', ?, ?, NULL, ?)
                """,
                (caja_nombre, caja_desc, ts_c, ts_c, id_almacen),
            )
            id_caja = cur.lastrowid
            if first_caja_id is None:
                first_caja_id = id_caja
            for p_nom, p_desc, cat_key, m_cant, cant in productos:
                ts_p = next_ts()
                id_cat = catalogo_ids[cat_key] if cat_key else None
                cur.execute(
                    """
                    INSERT INTO tbl_producto_x_caja
                      (nombre, descripcion, fotos, mostrar_cantidad, cantidad, fecha_alta, fecha_modificacion, fecha_baja, id_catalogo, id_caja)
                    VALUES (?, ?, '[]', ?, ?, ?, ?, NULL, ?, ?)
                    """,
                    (p_nom, p_desc, m_cant, cant, ts_p, ts_p, id_cat, id_caja),
                )

    # 1 caja archivada en almacén activo + 2 productos archivados en caja activa
    cur.execute(
        """
        INSERT INTO tbl_caja (nombre, descripcion, fotos, fecha_alta, fecha_modificacion, fecha_baja, id_almacen)
        VALUES (?, ?, '[]', ?, ?, ?, ?)
        """,
        ("Caja Cartón Húmeda (Reemplazada)", "Reemplazada por gavetero plástico.", ts_old, ts_del, ts_del, almacen_ids["Garaje y Taller"]),
    )
    if first_caja_id is not None:
        for p_nom, p_desc in [
            ("Mecha 5 mm quebrada", "Se partió perforando hormigón."),
            ("Guantes cuero gastados", "Reemplazados por nitrilo."),
        ]:
            cur.execute(
                """
                INSERT INTO tbl_producto_x_caja
                  (nombre, descripcion, fotos, mostrar_cantidad, cantidad, fecha_alta, fecha_modificacion, fecha_baja, id_catalogo, id_caja)
                VALUES (?, ?, '[]', 1, 1, ?, ?, ?, NULL, ?)
                """,
                (p_nom, p_desc, ts_old, ts_del, ts_del, first_caja_id),
            )

    integrity = cur.execute("PRAGMA integrity_check;").fetchone()[0]
    if integrity != "ok":
        conn.rollback()
        conn.close()
        raise RuntimeError(f"PRAGMA integrity_check falló: {integrity}")

    conn.commit()
    stats = {
        "db": str(db_path),
        "almacenes_activos": cur.execute("SELECT count(*) FROM tbl_almacen WHERE fecha_baja IS NULL").fetchone()[0],
        "almacenes_papelera": cur.execute("SELECT count(*) FROM tbl_almacen WHERE fecha_baja IS NOT NULL").fetchone()[0],
        "cajas_activas": cur.execute("SELECT count(*) FROM tbl_caja WHERE fecha_baja IS NULL").fetchone()[0],
        "cajas_papelera": cur.execute("SELECT count(*) FROM tbl_caja WHERE fecha_baja IS NOT NULL").fetchone()[0],
        "catalogo_activos": cur.execute("SELECT count(*) FROM tbl_catalogo WHERE fecha_baja IS NULL").fetchone()[0],
        "productos_activos": cur.execute("SELECT count(*) FROM tbl_producto_x_caja WHERE fecha_baja IS NULL").fetchone()[0],
        "productos_papelera": cur.execute("SELECT count(*) FROM tbl_producto_x_caja WHERE fecha_baja IS NOT NULL").fetchone()[0],
        "fts_rows": cur.execute("SELECT count(*) FROM fts_inventario").fetchone()[0],
    }
    conn.close()
    return stats


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Inserta datos realistas de prueba en inventario.db de BoxHome."
    )
    parser.add_argument(
        "--db",
        type=Path,
        default=DEFAULT_LINUX_DB,
        help=f"Ruta al archivo inventario.db (por defecto: {DEFAULT_LINUX_DB})",
    )
    parser.add_argument(
        "--reset",
        action="store_true",
        help="Vacía las tablas antes de insertar los datos de prueba.",
    )
    args = parser.parse_args()

    try:
        stats = seed_database(args.db.expanduser(), reset=args.reset)
    except Exception as exc:
        print(f"Error: {exc}", file=sys.stderr)
        return 1

    print(json.dumps(stats, indent=2, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
