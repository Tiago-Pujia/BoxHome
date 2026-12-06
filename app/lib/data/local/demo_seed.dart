import 'dart:convert';

import '../photos/photo_cache_and_sync_service.dart';
import '../photos/photo_processor.dart';
import 'boxhome_database.dart';

/// Poblador opcional de datos y fotografías JPEG de ejemplo en SQLite local
/// (reproducible desde `Compartir y Ajustes` únicamente para demostración local).
const List<(String fileId, String scene, String filename)> kDemoSamplePhotos = [
  ('local_demo_galpon', 'warehouse', 'galpon_estante_sup.jpg'),
  ('local_demo_caja14', 'christmas_box', 'caja_14_navidad.jpg'),
  ('local_demo_luces_1', 'lights', 'luces_led_calidas.jpg'),
  ('local_demo_luces_2', 'tools', 'luces_led_controlador.jpg'),
  ('local_demo_luces_3', 'christmas_box', 'luces_led_etiqueta.jpg'),
  ('local_demo_taladro', 'tools', 'taladro_percutor.jpg'),
  ('local_demo_hdmi', 'tools', 'cables_hdmi.jpg'),
  ('local_demo_estrella_rota', 'archived_item', 'estrella_rota.jpg'),
];

Future<void> materializeDemoPhotosInCache(
  PhotoStorageService photoService,
) async {
  for (final spec in kDemoSamplePhotos) {
    if (photoService.getCachedFileIfPresentSync(spec.$1) != null) continue;
    final sample = PhotoProcessor.generateSamplePhotoSync(
      scene: spec.$2,
      filename: spec.$3,
    );
    await photoService.writeToLocalCache(spec.$1, sample.jpegBytes);
  }
}

void seedDemoInventory(BoxHomeDatabase db, {bool includeSamplePhotos = false}) {
  String fotosOrEmpty(List<String> ids) =>
      includeSamplePhotos ? jsonEncode(ids) : '[]';

  db.runInTransaction(() {
    final raw = db.rawDb;
    raw.execute('DELETE FROM tbl_producto_x_caja;');
    raw.execute('DELETE FROM tbl_caja;');
    raw.execute('DELETE FROM tbl_catalogo;');
    raw.execute('DELETE FROM tbl_almacen;');
    raw.execute('DELETE FROM fts_inventario;');

    final almacenes = [
      (
        1,
        'Galpón - Piso de arriba',
        'Estantería metálica del fondo, estante superior.',
        fotosOrEmpty(['local_demo_galpon']),
        '2026-10-12T14:20:00Z',
        '2026-11-28T18:10:00Z',
        null,
      ),
      (
        2,
        'Armario del Pasillo',
        'Puerta derecha, estantes superiores sobre el perchero.',
        '[]',
        '2026-10-14T11:00:00Z',
        '2026-11-19T16:40:00Z',
        null,
      ),
      (
        3,
        'Altillo / Baulera',
        'Subiendo la escalera plegable, sector izquierdo seco.',
        '[]',
        '2026-11-02T09:15:00Z',
        '2026-11-02T09:15:00Z',
        null,
      ),
      (
        4,
        'Depósito Exterior (Antiguo)',
        'Espacio archivado tras reorganizar las cajas en el galpón.',
        '[]',
        '2026-09-05T10:00:00Z',
        '2026-11-15T12:30:00Z',
        '2026-11-15T12:30:00Z',
      ),
      (
        5,
        'Cocina - Alacena Alta',
        'Mueble sobre la heladera para electrodomésticos y repostería.',
        '[]',
        '2026-11-05T10:30:00Z',
        '2026-11-29T12:15:00Z',
        null,
      ),
      (
        6,
        'Cochera / Taller',
        'Banco de trabajo y estantería lateral de chapa.',
        '[]',
        '2026-10-08T17:45:00Z',
        '2026-12-01T10:20:00Z',
        null,
      ),
    ];

    for (final a in almacenes) {
      raw.execute(
        '''
        INSERT INTO tbl_almacen (
          id_almacen, ubicacion, descripcion, fotos, fecha_alta, fecha_modificacion, fecha_baja
        ) VALUES (?, ?, ?, ?, ?, ?, ?);
        ''',
        [a.$1, a.$2, a.$3, a.$4, a.$5, a.$6, a.$7],
      );
    }

    const catalogos = [
      (
        1,
        'Luces LED cálidas',
        'Guirnaldas de bajo consumo para interior/exterior.',
        '2026-11-20T17:02:00Z',
      ),
      (
        2,
        'Alargue reforzado 10m',
        'Prolongador bipolar con descarga a tierra.',
        '2026-10-18T15:35:00Z',
      ),
      (
        3,
        'Cable HDMI 2.1 (2m)',
        'Soporte 4K 120Hz mallado.',
        '2026-10-20T12:15:00Z',
      ),
      (
        4,
        'Pilas AA recargables',
        'Ni-MH 2500 mAh precargadas.',
        '2026-10-21T09:40:00Z',
      ),
    ];

    for (final cat in catalogos) {
      raw.execute(
        '''
        INSERT INTO tbl_catalogo (
          id_catalogo, nombre, descripcion, fecha_alta, fecha_modificacion, fecha_baja
        ) VALUES (?, ?, ?, ?, ?, NULL);
        ''',
        [cat.$1, cat.$2, cat.$3, cat.$4, cat.$4],
      );
    }

    final cajas = [
      (
        7,
        'Cables y Electrónica',
        'Organizador transparente con divisiones internas.',
        '[]',
        '2026-10-20T12:10:00Z',
        '2026-11-30T19:45:00Z',
        null,
        2,
      ),
      (
        9,
        'Mudanza Cocina 2024',
        'Caja vacía enviada a papelera (ideal para probar restauración vía QR #9).',
        '[]',
        '2026-09-20T13:00:00Z',
        '2026-11-29T20:10:00Z',
        '2026-11-29T20:10:00Z',
        1,
      ),
      (
        14,
        'Cosas de Navidad',
        'Caja plástica grande, tapa roja.',
        fotosOrEmpty(['local_demo_caja14']),
        '2026-11-20T17:00:00Z',
        '2026-12-01T21:15:00Z',
        null,
        1,
      ),
      (
        15,
        'Herramientas Eléctricas',
        'Caja reforzada gris con manijas amarillas.',
        '[]',
        '2026-10-18T15:30:00Z',
        '2026-11-26T10:05:00Z',
        null,
        1,
      ),
      (
        16,
        'Camping y Playa',
        'Caja impermeable verde con trabas laterales.',
        '[]',
        '2026-10-25T16:15:00Z',
        '2026-11-22T14:40:00Z',
        null,
        1,
      ),
      (
        21,
        'Ropa de Invierno',
        'Caja cartón doble pared + bolsa al vacío.',
        '[]',
        '2026-11-10T16:00:00Z',
        '2026-11-10T16:00:00Z',
        null,
        3,
      ),
      (
        24,
        'Repostería y Moldes',
        'Caja plástica ancha con tapa blanca.',
        '[]',
        '2026-11-06T13:20:00Z',
        '2026-11-29T12:15:00Z',
        null,
        5,
      ),
      (
        27,
        'Tornillería y Fijaciones',
        'Gavetero organizador de 18 divisiones.',
        '[]',
        '2026-10-10T11:30:00Z',
        '2026-12-01T10:20:00Z',
        null,
        6,
      ),
    ];

    for (final c in cajas) {
      raw.execute(
        '''
        INSERT INTO tbl_caja (
          id_caja, nombre, descripcion, fotos, fecha_alta, fecha_modificacion, fecha_baja, id_almacen
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?);
        ''',
        [c.$1, c.$2, c.$3, c.$4, c.$5, c.$6, c.$7, c.$8],
      );
    }

    final productos = [
      (
        1,
        'Árbol de Navidad',
        'Plegable 1.8m, con pie metálico.',
        '[]',
        0,
        1,
        '2026-11-20T17:05:00Z',
        null,
        null,
        14,
      ),
      (
        2,
        'Luces LED cálidas',
        'Guirnaldas de 10m, todas probadas.',
        fotosOrEmpty([
          'local_demo_luces_1',
          'local_demo_luces_2',
          'local_demo_luces_3',
        ]),
        1,
        3,
        '2026-12-01T21:15:00Z',
        null,
        1,
        14,
      ),
      (
        3,
        'Decoraciones y esferas',
        'Bolas rojas/doradas y estrella de punta.',
        '[]',
        1,
        24,
        '2026-11-20T17:08:00Z',
        null,
        null,
        14,
      ),
      (
        4,
        'Taladro percutor 750W',
        'Incluye llave de mandril y tope de profundidad.',
        fotosOrEmpty(['local_demo_taladro']),
        0,
        1,
        '2026-10-18T15:40:00Z',
        null,
        null,
        15,
      ),
      (
        5,
        'Alargue reforzado 10m',
        'Uno naranja y uno negro revisados.',
        '[]',
        1,
        2,
        '2026-11-26T10:05:00Z',
        null,
        2,
        15,
      ),
      (
        6,
        'Cable HDMI 2.1 (2m)',
        'Enrollados con precinto de velcro.',
        fotosOrEmpty(['local_demo_hdmi']),
        1,
        4,
        '2026-11-30T19:45:00Z',
        null,
        3,
        7,
      ),
      (
        7,
        'Pilas AA recargables',
        'Cargadas 100%, en estuche acrílico azul.',
        '[]',
        1,
        8,
        '2026-10-21T09:42:00Z',
        null,
        4,
        7,
      ),
      (
        8,
        'Pilas AA recargables',
        '4 pilas cargadas para la linterna del camping.',
        '[]',
        1,
        4,
        '2026-11-23T11:15:00Z',
        null,
        4,
        16,
      ),
      (
        9,
        'Estrella luminosa rota',
        'Conector dañado; conservada en papelera con foto para probar purga física.',
        fotosOrEmpty(['local_demo_estrella_rota']),
        0,
        1,
        '2026-11-28T11:30:00Z',
        '2026-11-28T11:30:00Z',
        null,
        14,
      ),
    ];

    for (final p in productos) {
      raw.execute(
        '''
        INSERT INTO tbl_producto_x_caja (
          id_producto_x_caja, nombre, descripcion, fotos, mostrar_cantidad, cantidad,
          fecha_alta, fecha_modificacion, fecha_baja, id_catalogo, id_caja
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
        ''',
        [p.$1, p.$2, p.$3, p.$4, p.$5, p.$6, p.$7, p.$7, p.$8, p.$9, p.$10],
      );
    }
  });
}
