/**
 * BoxHomeData — Simulación fiel del modelo SQLite (4 tablas + FTS5 + ETag Lock + Drive /fotos/).
 * Mantiene persistencia temporal en localStorage para validar todos los flujos de la Fase 1.
 */
(function (global) {
  'use strict';

  var STORAGE_KEY = 'boxhome_proto_state_v7';
  var APP_SUPPORTED_USER_VERSION = 1;

  function nowIso() {
    return new Date().toISOString().replace(/\.\d{3}Z$/, 'Z');
  }

  function stripDiacritics(str) {
    return String(str || '')
      .normalize('NFD')
      .replace(/[\u0300-\u036f]/g, '')
      .toLowerCase()
      .trim();
  }

  function createSeedState() {
    return {
      appSupportedVersion: APP_SUPPORTED_USER_VERSION,
      remoteUserVersion: 1,
      isOnline: true,
      simulateRemoteLock: false,
      drive: {
        folderName: 'BoxHome — Inventario Familiar',
        folderId: '1xYzBoxHome99DriveFolderId',
        accountEmail: 'familia.hogar@gmail.com',
        scope: 'drive.file + Google Picker',
        lockFileId: '0B_Lock_Unico_Persistente_01',
        lockStatus: 'free',
        lockDevice: null,
        lockExpiresAt: null,
        etag: '"etag-rev-0042"',
        lastSyncAt: '2026-12-02T03:48:12Z'
      },
      photosCatalog: {
        '1aBcGalponEstante': {
          fileId: '1aBcGalponEstante',
          filename: 'galpon_estante_sup.jpg',
          sizeKb: 224,
          dimensions: '1600×1200 · JPEG 80%',
          caption: 'Estantería metálica superior del galpón',
          cached: false,
          scene: 'warehouse'
        },
        '1dEfCajaNavidad01': {
          fileId: '1dEfCajaNavidad01',
          filename: 'caja_14_navidad.jpg',
          sizeKb: 186,
          dimensions: '1600×1200 · JPEG 80%',
          caption: 'Caja plástica grande tapa roja (#14)',
          cached: false,
          scene: 'christmas_box'
        },
        '1gHiLucesLed01': {
          fileId: '1gHiLucesLed01',
          filename: 'luces_led_calidas.jpg',
          sizeKb: 162,
          dimensions: '1600×1200 · JPEG 80%',
          caption: 'Guirnaldas LED cálidas de 10m probadas',
          cached: false,
          scene: 'lights'
        },
        '1gHiLucesLed02': {
          fileId: '1gHiLucesLed02',
          filename: 'luces_led_enchufe.jpg',
          sizeKb: 144,
          dimensions: '1600×1200 · JPEG 80%',
          caption: 'Ficha 220V y controlador de 8 modos',
          cached: false,
          scene: 'tools'
        },
        '1gHiLucesLed03': {
          fileId: '1gHiLucesLed03',
          filename: 'luces_led_etiqueta.jpg',
          sizeKb: 158,
          dimensions: '1600×1200 · JPEG 80%',
          caption: 'Etiqueta de caja con tono blanco cálido 3000K',
          cached: false,
          scene: 'christmas_box'
        },
        '1jKlTaladro01': {
          fileId: '1jKlTaladro01',
          filename: 'taladro_percutor.jpg',
          sizeKb: 210,
          dimensions: '1600×1200 · JPEG 80%',
          caption: 'Taladro percutor 750W en maletín rígido',
          cached: false,
          scene: 'tools'
        },
        '1mNoCablesHdmi': {
          fileId: '1mNoCablesHdmi',
          filename: 'cables_hdmi_organizador.jpg',
          sizeKb: 174,
          dimensions: '1600×1200 · JPEG 80%',
          caption: 'Cables HDMI 2.1 enrollados con velcro',
          cached: false,
          scene: 'cables'
        },
        '1pQrEstrellaRota': {
          fileId: '1pQrEstrellaRota',
          filename: 'estrella_punta_danada.jpg',
          sizeKb: 148,
          dimensions: '1600×1200 · JPEG 80%',
          caption: 'Estrella luminosa archivada para descarte',
          cached: false,
          scene: 'archived_item'
        },
        '1sTuCocinaAlacena': {
          fileId: '1sTuCocinaAlacena',
          filename: 'cocina_alacena_alta.jpg',
          sizeKb: 192,
          dimensions: '1600×1200 · JPEG 80%',
          caption: 'Alacena alta sobre la heladera en cocina',
          cached: false,
          scene: 'warehouse'
        },
        '1vWxCocheraTaller': {
          fileId: '1vWxCocheraTaller',
          filename: 'cochera_banco_taller.jpg',
          sizeKb: 238,
          dimensions: '1600×1200 · JPEG 80%',
          caption: 'Estantería metálica lateral de la cochera',
          cached: false,
          scene: 'warehouse'
        },
        '1yZaPinturaCaja': {
          fileId: '1yZaPinturaCaja',
          filename: 'caja_26_pintura.jpg',
          sizeKb: 179,
          dimensions: '1600×1200 · JPEG 80%',
          caption: 'Cajón plástico negro con rodillos y brochas (#26)',
          cached: false,
          scene: 'tools'
        },
        '1bCdCarpaCamping': {
          fileId: '1bCdCarpaCamping',
          filename: 'carpa_iglu_4p.jpg',
          sizeKb: 205,
          dimensions: '1600×1200 · JPEG 80%',
          caption: 'Carpa iglú 4 personas en bolsa verde impermeable',
          cached: false,
          scene: 'generic'
        },
        '1eFgTornilleria': {
          fileId: '1eFgTornilleria',
          filename: 'gavetero_tornillos.jpg',
          sizeKb: 168,
          dimensions: '1600×1200 · JPEG 80%',
          caption: 'Gavetero de 18 divisiones rotuladas (#27)',
          cached: false,
          scene: 'tools'
        }
      },
      nextIds: {
        almacen: 9,
        caja: 32,
        catalogo: 9,
        producto_x_caja: 45
      },
      tbl_almacen: [
        {
          id_almacen: 1,
          ubicacion: 'Galpón - Piso de arriba',
          descripcion: 'Estantería metálica del fondo, estante superior.',
          fotos: ['1aBcGalponEstante'],
          fecha_alta: '2026-10-12T14:20:00Z',
          fecha_modificacion: '2026-11-28T18:10:00Z',
          fecha_baja: null
        },
        {
          id_almacen: 2,
          ubicacion: 'Armario del Pasillo',
          descripcion: 'Puerta derecha, estantes superiores sobre el perchero.',
          fotos: [],
          fecha_alta: '2026-10-14T11:00:00Z',
          fecha_modificacion: '2026-11-19T16:40:00Z',
          fecha_baja: null
        },
        {
          id_almacen: 3,
          ubicacion: 'Altillo / Baulera',
          descripcion: 'Subiendo la escalera plegable, sector izquierdo seco.',
          fotos: [],
          fecha_alta: '2026-11-02T09:15:00Z',
          fecha_modificacion: '2026-11-02T09:15:00Z',
          fecha_baja: null
        },
        {
          id_almacen: 5,
          ubicacion: 'Cocina - Alacena Alta',
          descripcion: 'Mueble sobre la heladera para electrodomésticos y repostería.',
          fotos: ['1sTuCocinaAlacena'],
          fecha_alta: '2026-11-05T10:30:00Z',
          fecha_modificacion: '2026-11-29T12:15:00Z',
          fecha_baja: null
        },
        {
          id_almacen: 6,
          ubicacion: 'Cochera / Taller',
          descripcion: 'Banco de trabajo y estantería lateral de chapa.',
          fotos: ['1vWxCocheraTaller'],
          fecha_alta: '2026-10-08T17:45:00Z',
          fecha_modificacion: '2026-12-01T10:20:00Z',
          fecha_baja: null
        },
        {
          id_almacen: 7,
          ubicacion: 'Escritorio / Estudio',
          descripcion: 'Placard empotrado junto a la ventana.',
          fotos: [],
          fecha_alta: '2026-11-11T15:00:00Z',
          fecha_modificacion: '2026-11-27T19:00:00Z',
          fecha_baja: null
        },
        {
          id_almacen: 8,
          ubicacion: 'Lavadero',
          descripcion: 'Estante superior sobre el lavarropas y mueble bajo pileta.',
          fotos: [],
          fecha_alta: '2026-11-14T11:25:00Z',
          fecha_modificacion: '2026-11-25T09:50:00Z',
          fecha_baja: null
        },
        {
          id_almacen: 4,
          ubicacion: 'Depósito Exterior (Antiguo)',
          descripcion: 'Espacio archivado tras reorganizar las cajas en el galpón.',
          fotos: [],
          fecha_alta: '2026-09-05T10:00:00Z',
          fecha_modificacion: '2026-11-15T12:30:00Z',
          fecha_baja: '2026-11-15T12:30:00Z'
        }
      ],
      tbl_caja: [
        {
          id_caja: 14,
          nombre: 'Cosas de Navidad',
          descripcion: 'Caja plástica grande, tapa roja.',
          fotos: ['1dEfCajaNavidad01'],
          fecha_alta: '2026-11-20T17:00:00Z',
          fecha_modificacion: '2026-12-01T21:15:00Z',
          fecha_baja: null,
          id_almacen: 1
        },
        {
          id_caja: 15,
          nombre: 'Herramientas Eléctricas',
          descripcion: 'Caja reforzada gris con manijas amarillas.',
          fotos: [],
          fecha_alta: '2026-10-18T15:30:00Z',
          fecha_modificacion: '2026-11-26T10:05:00Z',
          fecha_baja: null,
          id_almacen: 1
        },
        {
          id_caja: 16,
          nombre: 'Camping y Playa',
          descripcion: 'Caja impermeable verde con trabas laterales.',
          fotos: [],
          fecha_alta: '2026-10-25T16:15:00Z',
          fecha_modificacion: '2026-11-22T14:40:00Z',
          fecha_baja: null,
          id_almacen: 1
        },
        {
          id_caja: 7,
          nombre: 'Cables y Electrónica',
          descripcion: 'Organizador transparente con divisiones internas.',
          fotos: [],
          fecha_alta: '2026-10-20T12:10:00Z',
          fecha_modificacion: '2026-11-30T19:45:00Z',
          fecha_baja: null,
          id_almacen: 2
        },
        {
          id_caja: 8,
          nombre: 'Viaje y Adaptadores',
          descripcion: 'Caja mediana azul con cierre hermético.',
          fotos: [],
          fecha_alta: '2026-11-04T18:20:00Z',
          fecha_modificacion: '2026-11-04T18:20:00Z',
          fecha_baja: null,
          id_almacen: 2
        },
        {
          id_caja: 10,
          nombre: 'Juegos de Mesa',
          descripcion: 'Caja mediana gris rotulada al frente.',
          fotos: [],
          fecha_alta: '2026-11-08T19:10:00Z',
          fecha_modificacion: '2026-11-24T20:00:00Z',
          fecha_baja: null,
          id_almacen: 2
        },
        {
          id_caja: 21,
          nombre: 'Ropa de Invierno',
          descripcion: 'Caja cartón doble pared + bolsa al vacío.',
          fotos: [],
          fecha_alta: '2026-11-10T16:00:00Z',
          fecha_modificacion: '2026-11-10T16:00:00Z',
          fecha_baja: null,
          id_almacen: 3
        },
        {
          id_caja: 22,
          nombre: 'Ropa de Cama y Frazadas',
          descripcion: 'Contenedor hermético transparente de 60L.',
          fotos: [],
          fecha_alta: '2026-11-12T10:40:00Z',
          fecha_modificacion: '2026-11-12T10:40:00Z',
          fecha_baja: null,
          id_almacen: 3
        },
        {
          id_caja: 24,
          nombre: 'Repostería y Moldes',
          descripcion: 'Caja plástica ancha con tapa blanca.',
          fotos: [],
          fecha_alta: '2026-11-06T13:20:00Z',
          fecha_modificacion: '2026-11-29T12:15:00Z',
          fecha_baja: null,
          id_almacen: 5
        },
        {
          id_caja: 25,
          nombre: 'Pequeños Electrodomésticos',
          descripcion: 'Caja reforzada con separadores de cartón.',
          fotos: [],
          fecha_alta: '2026-11-07T09:50:00Z',
          fecha_modificacion: '2026-11-20T18:30:00Z',
          fecha_baja: null,
          id_almacen: 5
        },
        {
          id_caja: 26,
          nombre: 'Pintura y Brochas',
          descripcion: 'Cajón plástico negro con manija.',
          fotos: ['1yZaPinturaCaja'],
          fecha_alta: '2026-10-09T14:00:00Z',
          fecha_modificacion: '2026-11-21T16:15:00Z',
          fecha_baja: null,
          id_almacen: 6
        },
        {
          id_caja: 27,
          nombre: 'Tornillería y Fijaciones',
          descripcion: 'Gavetero organizador de 18 divisiones.',
          fotos: ['1eFgTornilleria'],
          fecha_alta: '2026-10-10T11:30:00Z',
          fecha_modificacion: '2026-12-01T10:20:00Z',
          fecha_baja: null,
          id_almacen: 6
        },
        {
          id_caja: 28,
          nombre: 'Auto y Bicicleta',
          descripcion: 'Caja azul resistente al aceite.',
          fotos: [],
          fecha_alta: '2026-10-15T18:05:00Z',
          fecha_modificacion: '2026-11-28T17:40:00Z',
          fecha_baja: null,
          id_almacen: 6
        },
        {
          id_caja: 29,
          nombre: 'Documentación y Garantías',
          descripcion: 'Caja archivadora tamaño A4 con fuelles.',
          fotos: [],
          fecha_alta: '2026-11-11T15:15:00Z',
          fecha_modificacion: '2026-11-27T19:00:00Z',
          fecha_baja: null,
          id_almacen: 7
        },
        {
          id_caja: 30,
          nombre: 'Papelería e Impresión',
          descripcion: 'Caja blanca con etiquetas frontales.',
          fotos: [],
          fecha_alta: '2026-11-12T09:10:00Z',
          fecha_modificacion: '2026-11-26T13:45:00Z',
          fecha_baja: null,
          id_almacen: 7
        },
        {
          id_caja: 31,
          nombre: 'Plomería y Riego',
          descripcion: 'Balde rectangular con tapa a presión.',
          fotos: [],
          fecha_alta: '2026-11-14T11:45:00Z',
          fecha_modificacion: '2026-11-25T09:50:00Z',
          fecha_baja: null,
          id_almacen: 8
        },
        {
          id_caja: 9,
          nombre: 'Mudanza Cocina 2024',
          descripcion: 'Caja vacía enviada a papelera (ideal para probar restauración vía QR #9).',
          fotos: [],
          fecha_alta: '2026-09-20T13:00:00Z',
          fecha_modificacion: '2026-11-29T20:10:00Z',
          fecha_baja: '2026-11-29T20:10:00Z',
          id_almacen: 1
        },
        {
          id_caja: 23,
          nombre: 'Revistas Viejas 2021',
          descripcion: 'Caja reciclada enviada a papelera.',
          fotos: [],
          fecha_alta: '2026-09-12T15:00:00Z',
          fecha_modificacion: '2026-11-27T11:20:00Z',
          fecha_baja: '2026-11-27T11:20:00Z',
          id_almacen: 3
        }
      ],
      tbl_catalogo: [
        {
          id_catalogo: 1,
          nombre: 'Luces LED cálidas',
          descripcion: 'Guirnaldas de bajo consumo para interior/exterior.',
          fecha_alta: '2026-11-20T17:02:00Z',
          fecha_modificacion: '2026-11-20T17:02:00Z',
          fecha_baja: null
        },
        {
          id_catalogo: 2,
          nombre: 'Alargue reforzado 10m',
          descripcion: 'Prolongador bipolar con descarga a tierra.',
          fecha_alta: '2026-10-18T15:35:00Z',
          fecha_modificacion: '2026-10-18T15:35:00Z',
          fecha_baja: null
        },
        {
          id_catalogo: 3,
          nombre: 'Cable HDMI 2.1 (2m)',
          descripcion: 'Soporte 4K 120Hz mallado.',
          fecha_alta: '2026-10-20T12:15:00Z',
          fecha_modificacion: '2026-10-20T12:15:00Z',
          fecha_baja: null
        },
        {
          id_catalogo: 4,
          nombre: 'Pilas AA recargables',
          descripcion: 'Ni-MH 2500 mAh precargadas.',
          fecha_alta: '2026-10-21T09:40:00Z',
          fecha_modificacion: '2026-10-21T09:40:00Z',
          fecha_baja: null
        },
        {
          id_catalogo: 5,
          nombre: 'Cinta aisladora negra',
          descripcion: 'Rollo PVC de 19 mm × 20 m.',
          fecha_alta: '2026-10-19T10:15:00Z',
          fecha_modificacion: '2026-10-19T10:15:00Z',
          fecha_baja: null
        },
        {
          id_catalogo: 6,
          nombre: 'Precintos plásticos 20cm',
          descripcion: 'Bolsa de amarres de nylon negro.',
          fecha_alta: '2026-10-22T14:00:00Z',
          fecha_modificacion: '2026-10-22T14:00:00Z',
          fecha_baja: null
        },
        {
          id_catalogo: 7,
          nombre: 'Candado con combinación',
          descripcion: 'Candado metálico de 4 dígitos para valijas o cajas.',
          fecha_alta: '2026-11-04T18:10:00Z',
          fecha_modificacion: '2026-11-04T18:10:00Z',
          fecha_baja: null
        },
        {
          id_catalogo: 8,
          nombre: 'Pila botón CR2032',
          descripcion: 'Litio 3V para controles, balanzas y sensores.',
          fecha_alta: '2026-11-12T09:30:00Z',
          fecha_modificacion: '2026-11-12T09:30:00Z',
          fecha_baja: null
        }
      ],
      tbl_producto_x_caja: [
        {
          id_producto_x_caja: 1,
          nombre: 'Árbol de Navidad',
          descripcion: 'Plegable 1.8m, con pie metálico.',
          fotos: [],
          mostrar_cantidad: false,
          cantidad: 1,
          fecha_alta: '2026-11-20T17:05:00Z',
          fecha_modificacion: '2026-11-20T17:05:00Z',
          fecha_baja: null,
          id_catalogo: null,
          id_caja: 14
        },
        {
          id_producto_x_caja: 2,
          nombre: 'Luces LED cálidas',
          descripcion: 'Guirnaldas de 10m, todas probadas.',
          fotos: ['1gHiLucesLed01', '1gHiLucesLed02', '1gHiLucesLed03'],
          mostrar_cantidad: true,
          cantidad: 3,
          fecha_alta: '2026-11-20T17:06:00Z',
          fecha_modificacion: '2026-12-01T21:15:00Z',
          fecha_baja: null,
          id_catalogo: 1,
          id_caja: 14
        },
        {
          id_producto_x_caja: 3,
          nombre: 'Decoraciones y esferas',
          descripcion: 'Bolas rojas/doradas y estrella de punta.',
          fotos: [],
          mostrar_cantidad: true,
          cantidad: 24,
          fecha_alta: '2026-11-20T17:08:00Z',
          fecha_modificacion: '2026-11-20T17:08:00Z',
          fecha_baja: null,
          id_catalogo: null,
          id_caja: 14
        },
        {
          id_producto_x_caja: 4,
          nombre: 'Taladro percutor 750W',
          descripcion: 'Incluye llave de mandril y tope de profundidad.',
          fotos: ['1jKlTaladro01'],
          mostrar_cantidad: false,
          cantidad: 1,
          fecha_alta: '2026-10-18T15:40:00Z',
          fecha_modificacion: '2026-10-18T15:40:00Z',
          fecha_baja: null,
          id_catalogo: null,
          id_caja: 15
        },
        {
          id_producto_x_caja: 5,
          nombre: 'Juego de mechas HSS',
          descripcion: 'Medidas de 2mm a 10mm en estuche plástico.',
          fotos: [],
          mostrar_cantidad: true,
          cantidad: 12,
          fecha_alta: '2026-10-18T15:42:00Z',
          fecha_modificacion: '2026-10-18T15:42:00Z',
          fecha_baja: null,
          id_catalogo: null,
          id_caja: 15
        },
        {
          id_producto_x_caja: 6,
          nombre: 'Alargue reforzado 10m',
          descripcion: 'Uno naranja y uno negro revisados.',
          fotos: [],
          mostrar_cantidad: true,
          cantidad: 2,
          fecha_alta: '2026-10-18T15:45:00Z',
          fecha_modificacion: '2026-11-26T10:05:00Z',
          fecha_baja: null,
          id_catalogo: 2,
          id_caja: 15
        },
        {
          id_producto_x_caja: 13,
          nombre: 'Carpa iglú 4 personas',
          descripcion: 'Completa con varillas de fibra y sobretecho.',
          fotos: ['1bCdCarpaCamping'],
          mostrar_cantidad: false,
          cantidad: 1,
          fecha_alta: '2026-10-25T16:20:00Z',
          fecha_modificacion: '2026-10-25T16:20:00Z',
          fecha_baja: null,
          id_catalogo: null,
          id_caja: 16
        },
        {
          id_producto_x_caja: 14,
          nombre: 'Colchonetas aislantes',
          descripcion: 'Espuma azul enrollable con elásticos.',
          fotos: [],
          mostrar_cantidad: true,
          cantidad: 2,
          fecha_alta: '2026-10-25T16:22:00Z',
          fecha_modificacion: '2026-10-25T16:22:00Z',
          fecha_baja: null,
          id_catalogo: null,
          id_caja: 16
        },
        {
          id_producto_x_caja: 15,
          nombre: 'Conservadora térmica 28L',
          descripcion: 'Tapa blanca con dos conservantes de frío adentro.',
          fotos: [],
          mostrar_cantidad: false,
          cantidad: 1,
          fecha_alta: '2026-11-22T14:40:00Z',
          fecha_modificacion: '2026-11-22T14:40:00Z',
          fecha_baja: null,
          id_catalogo: null,
          id_caja: 16
        },
        {
          id_producto_x_caja: 7,
          nombre: 'Cable HDMI 2.1 (2m)',
          descripcion: 'Enrollados con precinto de velcro.',
          fotos: ['1mNoCablesHdmi'],
          mostrar_cantidad: true,
          cantidad: 4,
          fecha_alta: '2026-10-20T12:20:00Z',
          fecha_modificacion: '2026-11-30T19:45:00Z',
          fecha_baja: null,
          id_catalogo: 3,
          id_caja: 7
        },
        {
          id_producto_x_caja: 8,
          nombre: 'Pilas AA recargables',
          descripcion: 'Cargadas 100%, en estuche acrílico azul.',
          fotos: [],
          mostrar_cantidad: true,
          cantidad: 8,
          fecha_alta: '2026-10-21T09:42:00Z',
          fecha_modificacion: '2026-10-21T09:42:00Z',
          fecha_baja: null,
          id_catalogo: 4,
          id_caja: 7
        },
        {
          id_producto_x_caja: 9,
          nombre: 'Cargador USB-C 65W',
          descripcion: 'Repuesto portátil con cable trenzado.',
          fotos: [],
          mostrar_cantidad: false,
          cantidad: 1,
          fecha_alta: '2026-11-12T20:10:00Z',
          fecha_modificacion: '2026-11-12T20:10:00Z',
          fecha_baja: null,
          id_catalogo: null,
          id_caja: 7
        },
        {
          id_producto_x_caja: 16,
          nombre: 'Pila botón CR2032',
          descripcion: 'Blíster cerrado para controles del auto y balanza.',
          fotos: [],
          mostrar_cantidad: true,
          cantidad: 5,
          fecha_alta: '2026-11-18T17:10:00Z',
          fecha_modificacion: '2026-11-18T17:10:00Z',
          fecha_baja: null,
          id_catalogo: 8,
          id_caja: 7
        },
        {
          id_producto_x_caja: 10,
          nombre: 'Adaptador universal de viaje',
          descripcion: 'Con fusible de repuesto para Europa / EE.UU.',
          fotos: [],
          mostrar_cantidad: true,
          cantidad: 2,
          fecha_alta: '2026-11-04T18:25:00Z',
          fecha_modificacion: '2026-11-04T18:25:00Z',
          fecha_baja: null,
          id_catalogo: null,
          id_caja: 8
        },
        {
          id_producto_x_caja: 17,
          nombre: 'Candado con combinación',
          descripcion: 'Combinación actual 0421, para valijas de cabina.',
          fotos: [],
          mostrar_cantidad: true,
          cantidad: 3,
          fecha_alta: '2026-11-04T18:28:00Z',
          fecha_modificacion: '2026-11-04T18:28:00Z',
          fecha_baja: null,
          id_catalogo: 7,
          id_caja: 8
        },
        {
          id_producto_x_caja: 18,
          nombre: 'Balanza digital para equipaje',
          descripcion: 'Hasta 50 kg con cinta de nylon.',
          fotos: [],
          mostrar_cantidad: false,
          cantidad: 1,
          fecha_alta: '2026-11-04T18:30:00Z',
          fecha_modificacion: '2026-11-04T18:30:00Z',
          fecha_baja: null,
          id_catalogo: null,
          id_caja: 8
        },
        {
          id_producto_x_caja: 19,
          nombre: 'Catan + expansión Navegantes',
          descripcion: 'Fichas ordenadas en bolsitas zip.',
          fotos: [],
          mostrar_cantidad: false,
          cantidad: 1,
          fecha_alta: '2026-11-08T19:15:00Z',
          fecha_modificacion: '2026-11-08T19:15:00Z',
          fecha_baja: null,
          id_catalogo: null,
          id_caja: 10
        },
        {
          id_producto_x_caja: 20,
          nombre: 'Mazos de cartas españoles y póker',
          descripcion: 'Uno plastificado nuevo sin abrir.',
          fotos: [],
          mostrar_cantidad: true,
          cantidad: 2,
          fecha_alta: '2026-11-24T20:00:00Z',
          fecha_modificacion: '2026-11-24T20:00:00Z',
          fecha_baja: null,
          id_catalogo: null,
          id_caja: 10
        },
        {
          id_producto_x_caja: 11,
          nombre: 'Camperas térmicas',
          descripcion: 'Talles M y L limpias y selladas.',
          fotos: [],
          mostrar_cantidad: true,
          cantidad: 3,
          fecha_alta: '2026-11-10T16:10:00Z',
          fecha_modificacion: '2026-11-10T16:10:00Z',
          fecha_baja: null,
          id_catalogo: null,
          id_caja: 21
        },
        {
          id_producto_x_caja: 21,
          nombre: 'Bufandas y gorros de lana',
          descripcion: 'Lavados antes de guardar.',
          fotos: [],
          mostrar_cantidad: true,
          cantidad: 5,
          fecha_alta: '2026-11-10T16:14:00Z',
          fecha_modificacion: '2026-11-10T16:14:00Z',
          fecha_baja: null,
          id_catalogo: null,
          id_caja: 21
        },
        {
          id_producto_x_caja: 22,
          nombre: 'Frazadas polares 2 plazas',
          descripcion: 'Una gris y una bordó en bolsa al vacío.',
          fotos: [],
          mostrar_cantidad: true,
          cantidad: 2,
          fecha_alta: '2026-11-12T10:45:00Z',
          fecha_modificacion: '2026-11-12T10:45:00Z',
          fecha_baja: null,
          id_catalogo: null,
          id_caja: 22
        },
        {
          id_producto_x_caja: 23,
          nombre: 'Juegos de sábanas invierno',
          descripcion: 'Franela algodón queen size.',
          fotos: [],
          mostrar_cantidad: true,
          cantidad: 3,
          fecha_alta: '2026-11-12T10:48:00Z',
          fecha_modificacion: '2026-11-12T10:48:00Z',
          fecha_baja: null,
          id_catalogo: null,
          id_caja: 22
        },
        {
          id_producto_x_caja: 24,
          nombre: 'Moldes de silicona para budín y muffins',
          descripcion: 'Aptos para horno y freidora de aire.',
          fotos: [],
          mostrar_cantidad: true,
          cantidad: 4,
          fecha_alta: '2026-11-06T13:25:00Z',
          fecha_modificacion: '2026-11-06T13:25:00Z',
          fecha_baja: null,
          id_catalogo: null,
          id_caja: 24
        },
        {
          id_producto_x_caja: 25,
          nombre: 'Balanza digital de cocina',
          descripcion: 'Acero inoxidable, usa 2 pilas AAA.',
          fotos: [],
          mostrar_cantidad: false,
          cantidad: 1,
          fecha_alta: '2026-11-06T13:28:00Z',
          fecha_modificacion: '2026-11-29T12:15:00Z',
          fecha_baja: null,
          id_catalogo: null,
          id_caja: 24
        },
        {
          id_producto_x_caja: 26,
          nombre: 'Picos y mangas pasteleras',
          descripcion: 'Set de acero con acople plástico.',
          fotos: [],
          mostrar_cantidad: true,
          cantidad: 18,
          fecha_alta: '2026-11-29T12:15:00Z',
          fecha_modificacion: '2026-11-29T12:15:00Z',
          fecha_baja: null,
          id_catalogo: null,
          id_caja: 24
        },
        {
          id_producto_x_caja: 27,
          nombre: 'Waflera eléctrica antiadherente',
          descripcion: '750W con manual en bolsa.',
          fotos: [],
          mostrar_cantidad: false,
          cantidad: 1,
          fecha_alta: '2026-11-07T09:55:00Z',
          fecha_modificacion: '2026-11-07T09:55:00Z',
          fecha_baja: null,
          id_catalogo: null,
          id_caja: 25
        },
        {
          id_producto_x_caja: 28,
          nombre: 'Licuadora portátil USB',
          descripcion: 'Vaso de 400ml, cargada al 80%.',
          fotos: [],
          mostrar_cantidad: false,
          cantidad: 1,
          fecha_alta: '2026-11-20T18:30:00Z',
          fecha_modificacion: '2026-11-20T18:30:00Z',
          fecha_baja: null,
          id_catalogo: null,
          id_caja: 25
        },
        {
          id_producto_x_caja: 29,
          nombre: 'Rodillos de lana y espuma',
          descripcion: 'Dos de 22cm y dos mini de 10cm para marcos.',
          fotos: [],
          mostrar_cantidad: true,
          cantidad: 4,
          fecha_alta: '2026-10-09T14:10:00Z',
          fecha_modificacion: '2026-10-09T14:10:00Z',
          fecha_baja: null,
          id_catalogo: null,
          id_caja: 26
        },
        {
          id_producto_x_caja: 30,
          nombre: 'Pinceles y brochas sintéticas',
          descripcion: 'Medidas de 1" a 3", limpios sin restos.',
          fotos: [],
          mostrar_cantidad: true,
          cantidad: 6,
          fecha_alta: '2026-10-09T14:15:00Z',
          fecha_modificacion: '2026-10-09T14:15:00Z',
          fecha_baja: null,
          id_catalogo: null,
          id_caja: 26
        },
        {
          id_producto_x_caja: 31,
          nombre: 'Cinta de enmascarar pintor',
          descripcion: 'Rollos de 24mm y 48mm.',
          fotos: [],
          mostrar_cantidad: true,
          cantidad: 3,
          fecha_alta: '2026-11-21T16:15:00Z',
          fecha_modificacion: '2026-11-21T16:15:00Z',
          fecha_baja: null,
          id_catalogo: null,
          id_caja: 26
        },
        {
          id_producto_x_caja: 32,
          nombre: 'Tarugos Fisher 6mm y 8mm',
          descripcion: 'Con tope para pared hueca y ladrillo.',
          fotos: [],
          mostrar_cantidad: true,
          cantidad: 120,
          fecha_alta: '2026-10-10T11:35:00Z',
          fecha_modificacion: '2026-10-10T11:35:00Z',
          fecha_baja: null,
          id_catalogo: null,
          id_caja: 27
        },
        {
          id_producto_x_caja: 33,
          nombre: 'Tornillos autoperforantes 1"',
          descripcion: 'Punta aguja fosfatados negros.',
          fotos: [],
          mostrar_cantidad: true,
          cantidad: 85,
          fecha_alta: '2026-10-10T11:40:00Z',
          fecha_modificacion: '2026-10-10T11:40:00Z',
          fecha_baja: null,
          id_catalogo: null,
          id_caja: 27
        },
        {
          id_producto_x_caja: 34,
          nombre: 'Cinta aisladora negra',
          descripcion: 'Dos nuevas cerradas y una empezada.',
          fotos: [],
          mostrar_cantidad: true,
          cantidad: 3,
          fecha_alta: '2026-11-18T09:10:00Z',
          fecha_modificacion: '2026-11-18T09:10:00Z',
          fecha_baja: null,
          id_catalogo: 5,
          id_caja: 27
        },
        {
          id_producto_x_caja: 35,
          nombre: 'Precintos plásticos 20cm',
          descripcion: 'Paquete de 50 unidades negras.',
          fotos: [],
          mostrar_cantidad: true,
          cantidad: 50,
          fecha_alta: '2026-12-01T10:20:00Z',
          fecha_modificacion: '2026-12-01T10:20:00Z',
          fecha_baja: null,
          id_catalogo: 6,
          id_caja: 27
        },
        {
          id_producto_x_caja: 36,
          nombre: 'Inflador portátil 12V con manómetro',
          descripcion: 'Con picos para bici, pelota y auto.',
          fotos: [],
          mostrar_cantidad: false,
          cantidad: 1,
          fecha_alta: '2026-10-15T18:10:00Z',
          fecha_modificacion: '2026-10-15T18:10:00Z',
          fecha_baja: null,
          id_catalogo: null,
          id_caja: 28
        },
        {
          id_producto_x_caja: 37,
          nombre: 'Luces LED recargables para bicicleta',
          descripcion: 'Delantera blanca + trasera roja USB.',
          fotos: [],
          mostrar_cantidad: true,
          cantidad: 2,
          fecha_alta: '2026-11-28T17:40:00Z',
          fecha_modificacion: '2026-11-28T17:40:00Z',
          fecha_baja: null,
          id_catalogo: null,
          id_caja: 28
        },
        {
          id_producto_x_caja: 38,
          nombre: 'Carpetas de garantías y facturas',
          descripcion: 'Electrodomésticos 2024–2026 en folios.',
          fotos: [],
          mostrar_cantidad: true,
          cantidad: 14,
          fecha_alta: '2026-11-11T15:20:00Z',
          fecha_modificacion: '2026-11-27T19:00:00Z',
          fecha_baja: null,
          id_catalogo: null,
          id_caja: 29
        },
        {
          id_producto_x_caja: 39,
          nombre: 'Resmas A4 80g + rollos térmicos 57mm',
          descripcion: '1 resma cerrada + 4 rollos térmicos para etiquetas.',
          fotos: [],
          mostrar_cantidad: true,
          cantidad: 2,
          fecha_alta: '2026-11-12T09:15:00Z',
          fecha_modificacion: '2026-11-26T13:45:00Z',
          fecha_baja: null,
          id_catalogo: null,
          id_caja: 30
        },
        {
          id_producto_x_caja: 40,
          nombre: 'Marcadores permanentes y etiquetas adhesivas',
          descripcion: 'Negros punta media y etiquetas blancas.',
          fotos: [],
          mostrar_cantidad: true,
          cantidad: 6,
          fecha_alta: '2026-11-26T13:45:00Z',
          fecha_modificacion: '2026-11-26T13:45:00Z',
          fecha_baja: null,
          id_catalogo: null,
          id_caja: 30
        },
        {
          id_producto_x_caja: 41,
          nombre: 'Acoples rápidos para manguera 1/2"',
          descripcion: 'Con válvula autostop y pico regulable.',
          fotos: [],
          mostrar_cantidad: true,
          cantidad: 4,
          fecha_alta: '2026-11-14T11:50:00Z',
          fecha_modificacion: '2026-11-14T11:50:00Z',
          fecha_baja: null,
          id_catalogo: null,
          id_caja: 31
        },
        {
          id_producto_x_caja: 42,
          nombre: 'Rollos de teflón y sellador roscas',
          descripcion: 'Alta densidad para canillas.',
          fotos: [],
          mostrar_cantidad: true,
          cantidad: 3,
          fecha_alta: '2026-11-25T09:50:00Z',
          fecha_modificacion: '2026-11-25T09:50:00Z',
          fecha_baja: null,
          id_catalogo: null,
          id_caja: 31
        },
        {
          id_producto_x_caja: 43,
          nombre: 'Pilas AA recargables',
          descripcion: '4 pilas cargadas para la linterna del camping.',
          fotos: [],
          mostrar_cantidad: true,
          cantidad: 4,
          fecha_alta: '2026-11-23T11:15:00Z',
          fecha_modificacion: '2026-11-23T11:15:00Z',
          fecha_baja: null,
          id_catalogo: 4,
          id_caja: 16
        },
        {
          id_producto_x_caja: 44,
          nombre: 'Cinta aisladora negra',
          descripcion: 'Rollo chico dentro del estuche del taladro.',
          fotos: [],
          mostrar_cantidad: true,
          cantidad: 1,
          fecha_alta: '2026-11-24T16:40:00Z',
          fecha_modificacion: '2026-11-24T16:40:00Z',
          fecha_baja: null,
          id_catalogo: 5,
          id_caja: 15
        },
        {
          id_producto_x_caja: 12,
          nombre: 'Estrella luminosa rota',
          descripcion: 'Conector dañado; conservada en papelera con foto para probar purga física.',
          fotos: ['1pQrEstrellaRota'],
          mostrar_cantidad: false,
          cantidad: 1,
          fecha_alta: '2026-11-20T17:12:00Z',
          fecha_modificacion: '2026-11-28T11:30:00Z',
          fecha_baja: '2026-11-28T11:30:00Z',
          id_catalogo: null,
          id_caja: 14
        }
      ],
      syncLog: [
        {
          ts: '2026-12-02T03:48:12Z',
          op: 'SYNC_READ',
          detail: 'inventario.db sincronizado (PRAGMA user_version = 1, FTS5 activo)'
        }
      ]
    };
  }

  function loadState() {
    try {
      var raw = global.localStorage.getItem(STORAGE_KEY);
      if (raw) {
        var parsed = JSON.parse(raw);
        if (
          parsed &&
          Array.isArray(parsed.tbl_almacen) &&
          Array.isArray(parsed.tbl_caja) &&
          Array.isArray(parsed.tbl_catalogo) &&
          Array.isArray(parsed.tbl_producto_x_caja) &&
          (parsed.tbl_producto_x_caja.length === 0 || Object.prototype.hasOwnProperty.call(parsed.tbl_producto_x_caja[0], 'cantidad'))
        ) {
          return parsed;
        }
      }
    } catch (e) {
      // Fallback limpio si localStorage está restringido
    }
    return createSeedState();
  }

  var state = loadState();

  function persist() {
    try {
      global.localStorage.setItem(STORAGE_KEY, JSON.stringify(state));
    } catch (e) {
      // Ignorar errores de cuota
    }
  }

  function nextEtag(etagStr) {
    var m = /rev-(\d+)/.exec(etagStr || '');
    var n = m ? parseInt(m[1], 10) + 1 : 43;
    return '"etag-rev-' + String(n).padStart(4, '0') + '"';
  }

  function pushLog(op, detail) {
    state.syncLog.unshift({ ts: nowIso(), op: op, detail: detail });
    if (state.syncLog.length > 24) state.syncLog.length = 24;
  }

  /**
   * Simula el ciclo completo del protocolo de bloqueo en Google Drive:
   * 1. Validar conectividad (RNF-04) y PRAGMA user_version <= soportado
   * 2. Verificar If-Match / ETag sobre inventario.db.lock
   * 3. Ejecutar transacción SQLite + actualizar FTS5
   * 4. Subir .db y liberar .lock a "free"
   */
  function runWriteTransaction(opName, summary, mutatorFn) {
    if (!state.isOnline) {
      return { ok: false, code: 'OFFLINE', message: 'Sin conexión a Internet. Conectate para ver o guardar cambios.' };
    }
    if (state.remoteUserVersion > state.appSupportedVersion) {
      return {
        ok: false,
        code: 'VERSION_MISMATCH',
        message: 'Otro dispositivo actualizó el inventario a una versión más nueva. Actualizá BoxHome para continuar.'
      };
    }
    if (state.simulateRemoteLock) {
      pushLog('412_PRECONDITION', 'If-Match ' + state.drive.etag + ' rechazado: .lock retenido por "Tablet Cocina" (TTL 60s)');
      persist();
      return {
        ok: false,
        code: 'LOCKED_412',
        message: 'Otra persona de la casa está guardando cambios en este momento. Probá de nuevo en unos segundos.'
      };
    }

    var prevEtag = state.drive.etag;
    state.drive.lockStatus = 'locked';
    state.drive.lockDevice = 'Este dispositivo';
    state.drive.lockExpiresAt = new Date(Date.now() + 60000).toISOString().replace(/\.\d{3}Z$/, 'Z');

    var result = mutatorFn();

    state.drive.etag = nextEtag(prevEtag);
    state.drive.lockStatus = 'free';
    state.drive.lockDevice = null;
    state.drive.lockExpiresAt = null;
    state.drive.lastSyncAt = nowIso();

    pushLog(opName, summary + ' · If-Match ' + prevEtag + ' → ' + state.drive.etag + ' → .lock "free"');
    persist();
    return { ok: true, data: result };
  }

  function getAlmacenById(id) {
    return state.tbl_almacen.find(function (a) { return a.id_almacen === Number(id); }) || null;
  }

  function getCajaById(id) {
    return state.tbl_caja.find(function (c) { return c.id_caja === Number(id); }) || null;
  }

  function getItemById(id) {
    return state.tbl_producto_x_caja.find(function (p) { return p.id_producto_x_caja === Number(id); }) || null;
  }

  function getCatalogoById(id) {
    if (id === null || id === undefined) return null;
    return state.tbl_catalogo.find(function (c) { return c.id_catalogo === Number(id); }) || null;
  }

  function getActiveCatalogo() {
    return state.tbl_catalogo.filter(function (c) { return c.fecha_baja === null; });
  }

  function getCatalogoUsage(idCatalogo) {
    var numId = Number(idCatalogo);
    var activeBoxMap = {};
    getActiveCajas().forEach(function (c) { activeBoxMap[c.id_caja] = c; });

    var matches = state.tbl_producto_x_caja
      .filter(function (p) {
        return p.fecha_baja === null && p.id_catalogo === numId && activeBoxMap[p.id_caja];
      })
      .map(function (p) {
        var box = activeBoxMap[p.id_caja];
        var alm = getAlmacenById(box.id_almacen);
        return { item: p, box: box, almacen: alm };
      });

    var totalUnits = matches.reduce(function (acc, m) {
      return acc + Number(m.item.cantidad || 1);
    }, 0);

    return {
      itemsCount: matches.length,
      totalUnits: totalUnits,
      hasCountedItems: matches.some(function (m) { return Boolean(m.item.mostrar_cantidad); }),
      boxes: matches
    };
  }

  function searchCatalogo(queryRaw) {
    var q = stripDiacritics(queryRaw);
    var active = getActiveCatalogo();
    if (!q) return active;
    return active.filter(function (c) {
      return (
        stripDiacritics(c.nombre).indexOf(q) !== -1 ||
        stripDiacritics(c.descripcion).indexOf(q) !== -1
      );
    });
  }

  function getActiveAlmacenes() {
    return state.tbl_almacen.filter(function (a) { return a.fecha_baja === null; });
  }

  function getActiveCajas(idAlmacen) {
    return state.tbl_caja.filter(function (c) {
      if (c.fecha_baja !== null) return false;
      var alm = getAlmacenById(c.id_almacen);
      if (!alm || alm.fecha_baja !== null) return false;
      return idAlmacen === undefined || idAlmacen === null ? true : c.id_almacen === Number(idAlmacen);
    });
  }

  function getActiveItemsInCaja(idCaja) {
    return state.tbl_producto_x_caja.filter(function (p) {
      return p.fecha_baja === null && p.id_caja === Number(idCaja);
    });
  }

  function countActiveUnitsInCaja(idCaja) {
    return getActiveItemsInCaja(idCaja).reduce(function (acc, item) {
      return acc + Number(item.cantidad || 0);
    }, 0);
  }

  function countActiveBoxesInAlmacen(idAlmacen) {
    return getActiveCajas(idAlmacen).length;
  }

  function countActiveItemsInAlmacen(idAlmacen) {
    return getActiveCajas(idAlmacen).reduce(function (acc, box) {
      return acc + getActiveItemsInCaja(box.id_caja).length;
    }, 0);
  }

  function countActiveUnitsInAlmacen(idAlmacen) {
    return getActiveCajas(idAlmacen).reduce(function (acc, box) {
      return acc + countActiveUnitsInCaja(box.id_caja);
    }, 0);
  }

  function searchFTS5(queryRaw) {
    var q = stripDiacritics(queryRaw);
    if (!q) return { almacenes: [], cajas: [], productos: [] };

    var idMatch = q.replace(/^#/, '');
    var isNumeric = /^\d+$/.test(idMatch);

    var almacenes = getActiveAlmacenes().filter(function (a) {
      return (
        stripDiacritics(a.ubicacion).indexOf(q) !== -1 ||
        stripDiacritics(a.descripcion).indexOf(q) !== -1 ||
        (isNumeric && String(a.id_almacen) === idMatch)
      );
    });

    var cajas = getActiveCajas().filter(function (c) {
      var alm = getAlmacenById(c.id_almacen);
      return (
        stripDiacritics(c.nombre).indexOf(q) !== -1 ||
        stripDiacritics(c.descripcion).indexOf(q) !== -1 ||
        (alm && stripDiacritics(alm.ubicacion).indexOf(q) !== -1) ||
        (isNumeric && String(c.id_caja) === idMatch) ||
        ('#' + c.id_caja).indexOf(q) !== -1
      );
    });

    var activeBoxMap = {};
    getActiveCajas().forEach(function (c) { activeBoxMap[c.id_caja] = c; });

    var productos = state.tbl_producto_x_caja
      .filter(function (p) {
        if (p.fecha_baja !== null || !activeBoxMap[p.id_caja]) return false;
        var cat = getCatalogoById(p.id_catalogo);
        var box = activeBoxMap[p.id_caja];
        var alm = getAlmacenById(box.id_almacen);
        return (
          stripDiacritics(p.nombre).indexOf(q) !== -1 ||
          stripDiacritics(p.descripcion).indexOf(q) !== -1 ||
          (cat && stripDiacritics(cat.nombre).indexOf(q) !== -1) ||
          stripDiacritics(box.nombre).indexOf(q) !== -1 ||
          (alm && stripDiacritics(alm.ubicacion).indexOf(q) !== -1)
        );
      })
      .map(function (p) {
        var box = activeBoxMap[p.id_caja];
        var alm = getAlmacenById(box.id_almacen);
        return { item: p, box: box, almacen: alm };
      });

    return { almacenes: almacenes, cajas: cajas, productos: productos };
  }

  function downloadPhotoOnDemand(fileId) {
    if (!state.isOnline) {
      return { ok: false, code: 'OFFLINE', message: 'Necesitás conexión a Internet para ver la foto.' };
    }
    var photo = state.photosCatalog[fileId];
    if (!photo) return { ok: false, code: 'NOT_FOUND', message: 'Foto no disponible.' };
    photo.cached = true;
    pushLog('PHOTO_GET', 'Descarga bajo demanda fileId=' + fileId + ' (' + photo.sizeKb + ' KB) → caché local');
    persist();
    return { ok: true, photo: photo };
  }

  function registerCompressedPhoto(label, scene, photoInput) {
    var fid = '1uPl' + Date.now().toString(36) + Math.random().toString(36).slice(2, 6);
    var custom = photoInput && typeof photoInput === 'object' ? photoInput : null;
    var sizeKb = custom && custom.sizeKb ? custom.sizeKb : 155 + Math.floor(Math.random() * 110);
    state.photosCatalog[fid] = {
      fileId: fid,
      filename: (custom && custom.filename) || stripDiacritics(label || 'foto').replace(/[^a-z0-9]+/g, '_').slice(0, 24) + '.jpg',
      sizeKb: sizeKb,
      dimensions: (custom && custom.dimensions) || '1600×1200 · JPEG 80%',
      caption: (custom && custom.caption) || label || 'Foto adjunta',
      dataUrl: (custom && custom.dataUrl) || null,
      cached: true,
      scene: scene || 'generic'
    };
    return fid;
  }

  function applyPhotoMutation(currentFotos, label, scene, photoAction, photoInput) {
    var existing = Array.isArray(currentFotos) ? currentFotos.slice() : [];
    if (photoAction === 'sync' && Array.isArray(photoInput)) {
      var nextIds = [];
      var keptSet = {};
      photoInput.forEach(function (entry) {
        if (!entry) return;
        if (entry.mode === 'existing' && entry.fileId && state.photosCatalog[entry.fileId]) {
          if (!keptSet[entry.fileId]) {
            keptSet[entry.fileId] = true;
            nextIds.push(entry.fileId);
          }
        } else if (entry.data) {
          var targetScene = (entry.data && entry.data.scene) || scene;
          nextIds.push(registerCompressedPhoto(label, targetScene, entry.data));
        }
      });
      var removed = existing.filter(function (fid) { return !keptSet[fid]; });
      deletePhotosFromDrive(removed);
      return nextIds;
    }
    if (photoAction === 'remove') {
      deletePhotosFromDrive(existing);
      return [];
    }
    if (photoAction === 'replace' && photoInput) {
      deletePhotosFromDrive(existing);
      return [registerCompressedPhoto(label, scene, photoInput)];
    }
    return existing;
  }

  function createAlmacen(ubicacion, descripcion, photoInput) {
    return runWriteTransaction('INSERT_ALMACEN', 'Nuevo almacén "' + ubicacion + '"', function () {
      var ts = nowIso();
      var fotos = [];
      if (photoInput) {
        fotos.push(registerCompressedPhoto(ubicacion, 'warehouse', photoInput));
      }
      var row = {
        id_almacen: state.nextIds.almacen++,
        ubicacion: ubicacion.trim(),
        descripcion: (descripcion || '').trim(),
        fotos: fotos,
        fecha_alta: ts,
        fecha_modificacion: ts,
        fecha_baja: null
      };
      state.tbl_almacen.push(row);
      return row;
    });
  }

  function updateAlmacen(idAlmacen, ubicacion, descripcion, photoAction, photoInput) {
    return runWriteTransaction('UPDATE_ALMACEN', 'Actualizado almacén #' + idAlmacen, function () {
      var alm = getAlmacenById(idAlmacen);
      if (!alm) return null;
      alm.ubicacion = ubicacion.trim();
      alm.descripcion = (descripcion || '').trim();
      if (photoAction) {
        alm.fotos = applyPhotoMutation(alm.fotos, ubicacion, 'warehouse', photoAction, photoInput);
      }
      alm.fecha_modificacion = nowIso();
      return alm;
    });
  }

  function archiveAlmacen(idAlmacen) {
    return runWriteTransaction('ARCHIVE_ALMACEN', 'Almacén #' + idAlmacen + ' enviado a papelera', function () {
      var alm = getAlmacenById(idAlmacen);
      if (!alm) return null;
      var ts = nowIso();
      alm.fecha_baja = ts;
      alm.fecha_modificacion = ts;
      return alm;
    });
  }

  function restoreAlmacen(idAlmacen) {
    return runWriteTransaction('RESTORE_ALMACEN', 'Almacén #' + idAlmacen + ' restaurado desde papelera', function () {
      var alm = getAlmacenById(idAlmacen);
      if (!alm) return null;
      alm.fecha_baja = null;
      alm.fecha_modificacion = nowIso();
      return alm;
    });
  }

  function createCaja(idAlmacen, nombre, descripcion, photoInput) {
    return runWriteTransaction('INSERT_CAJA', 'Nueva caja "' + nombre + '"', function () {
      var ts = nowIso();
      var fotos = [];
      if (photoInput) {
        fotos.push(registerCompressedPhoto(nombre, 'christmas_box', photoInput));
      }
      var row = {
        id_caja: state.nextIds.caja++,
        nombre: nombre.trim(),
        descripcion: (descripcion || '').trim(),
        fotos: fotos,
        fecha_alta: ts,
        fecha_modificacion: ts,
        fecha_baja: null,
        id_almacen: Number(idAlmacen)
      };
      state.tbl_caja.push(row);
      return row;
    });
  }

  function updateCaja(idCaja, nombre, descripcion, idAlmacen, photoAction, photoInput) {
    return runWriteTransaction('UPDATE_CAJA', 'Actualizada caja #' + idCaja, function () {
      var box = getCajaById(idCaja);
      if (!box) return null;
      box.nombre = nombre.trim();
      box.descripcion = (descripcion || '').trim();
      if (idAlmacen !== undefined && idAlmacen !== null) {
        box.id_almacen = Number(idAlmacen);
      }
      if (photoAction) {
        box.fotos = applyPhotoMutation(box.fotos, nombre, 'christmas_box', photoAction, photoInput);
      }
      box.fecha_modificacion = nowIso();
      return box;
    });
  }

  function archiveCaja(idCaja) {
    return runWriteTransaction('ARCHIVE_CAJA', 'Caja #' + idCaja + ' enviada a papelera', function () {
      var box = getCajaById(idCaja);
      if (!box) return null;
      var ts = nowIso();
      box.fecha_baja = ts;
      box.fecha_modificacion = ts;
      return box;
    });
  }

  function restoreCaja(idCaja) {
    return runWriteTransaction('RESTORE_CAJA', 'Caja #' + idCaja + ' restaurada desde papelera', function () {
      var box = getCajaById(idCaja);
      if (!box) return null;
      var alm = getAlmacenById(box.id_almacen);
      if (alm && alm.fecha_baja !== null) {
        alm.fecha_baja = null;
        alm.fecha_modificacion = nowIso();
      }
      box.fecha_baja = null;
      box.fecha_modificacion = nowIso();
      return box;
    });
  }

  function createCatalogEntryInternal(nombre, descripcion, ts) {
    var entry = {
      id_catalogo: state.nextIds.catalogo++,
      nombre: String(nombre || '').trim(),
      descripcion: String(descripcion || '').trim(),
      fecha_alta: ts,
      fecha_modificacion: ts,
      fecha_baja: null
    };
    state.tbl_catalogo.push(entry);
    return entry;
  }

  function createCatalogo(nombre, descripcion) {
    return runWriteTransaction('INSERT_CATALOGO', 'Nuevo producto en catálogo "' + nombre + '"', function () {
      return createCatalogEntryInternal(nombre, descripcion, nowIso());
    });
  }

  function updateCatalogo(idCatalogo, nombre, descripcion) {
    return runWriteTransaction('UPDATE_CATALOGO', 'Actualizado catálogo #' + idCatalogo, function () {
      var cat = getCatalogoById(idCatalogo);
      if (!cat) return null;
      cat.nombre = String(nombre || '').trim();
      cat.descripcion = String(descripcion || '').trim();
      cat.fecha_modificacion = nowIso();
      return cat;
    });
  }

  function archiveCatalogo(idCatalogo) {
    return runWriteTransaction('ARCHIVE_CATALOGO', 'Producto de catálogo #' + idCatalogo + ' enviado a papelera', function () {
      var cat = getCatalogoById(idCatalogo);
      if (!cat) return null;
      var ts = nowIso();
      cat.fecha_baja = ts;
      cat.fecha_modificacion = ts;
      return cat;
    });
  }

  function restoreCatalogo(idCatalogo) {
    return runWriteTransaction('RESTORE_CATALOGO', 'Producto de catálogo #' + idCatalogo + ' restaurado desde papelera', function () {
      var cat = getCatalogoById(idCatalogo);
      if (!cat) return null;
      cat.fecha_baja = null;
      cat.fecha_modificacion = nowIso();
      return cat;
    });
  }

  function addItemToCaja(payload) {
    return runWriteTransaction('INSERT_ITEM', 'Agregado "' + payload.nombre + '" en caja #' + payload.id_caja, function () {
      var ts = nowIso();
      var catalogId = payload.id_catalogo ? Number(payload.id_catalogo) : null;
      if (!catalogId && payload.saveToCatalog) {
        catalogId = createCatalogEntryInternal(payload.nombre, payload.descripcion, ts).id_catalogo;
      }
      var fotos = [];
      if (Array.isArray(payload.photos) && payload.photos.length) {
        fotos = applyPhotoMutation([], payload.nombre, 'lights', 'sync', payload.photos);
      } else {
        var photoPayload = payload.photoInput || payload.addPhoto;
        if (photoPayload) {
          fotos.push(registerCompressedPhoto(payload.nombre, 'lights', photoPayload));
        }
      }
      var showQty = Boolean(payload.mostrar_cantidad);
      var item = {
        id_producto_x_caja: state.nextIds.producto_x_caja++,
        nombre: payload.nombre.trim(),
        descripcion: (payload.descripcion || '').trim(),
        fotos: fotos,
        mostrar_cantidad: showQty,
        cantidad: showQty ? Math.max(0, Number(payload.cantidad !== undefined ? payload.cantidad : 1)) : 1,
        fecha_alta: ts,
        fecha_modificacion: ts,
        fecha_baja: null,
        id_catalogo: catalogId,
        id_caja: Number(payload.id_caja)
      };
      state.tbl_producto_x_caja.push(item);
      return item;
    });
  }

  function updateItem(idItem, nombre, descripcion, cantidad, idCatalogo, photoAction, photoInput, mostrarCantidad, saveToCatalog) {
    return runWriteTransaction('UPDATE_ITEM', 'Editado ítem "' + nombre + '"', function () {
      var item = getItemById(idItem);
      if (!item) return null;
      var ts = nowIso();
      item.nombre = nombre.trim();
      item.descripcion = (descripcion || '').trim();
      if (mostrarCantidad !== undefined) {
        item.mostrar_cantidad = Boolean(mostrarCantidad);
      }
      item.cantidad = item.mostrar_cantidad ? Math.max(0, Number(cantidad !== undefined ? cantidad : 1)) : 1;
      if (idCatalogo !== undefined) {
        item.id_catalogo = idCatalogo ? Number(idCatalogo) : null;
      }
      if (!item.id_catalogo && saveToCatalog) {
        item.id_catalogo = createCatalogEntryInternal(item.nombre, item.descripcion, ts).id_catalogo;
      }
      if (photoAction) {
        item.fotos = applyPhotoMutation(item.fotos, nombre, 'lights', photoAction, photoInput);
      }
      item.fecha_modificacion = ts;
      return item;
    });
  }

  function adjustItemQty(idItem, delta) {
    return runWriteTransaction('ADJUST_QTY', 'Stock ajustado (' + (delta > 0 ? '+' + delta : delta) + ')', function () {
      var item = getItemById(idItem);
      if (!item) return null;
      item.mostrar_cantidad = true;
      item.cantidad = Math.max(0, Number(item.cantidad) + Number(delta));
      item.fecha_modificacion = nowIso();
      return item;
    });
  }

  function moveItemUnits(idItem, targetCajaId, qty) {
    var src = getItemById(idItem);
    if (!src) return { ok: false, message: 'Artículo no encontrado.' };
    var amount = src.mostrar_cantidad ? Number(qty) : 1;
    if (!amount || amount < 1 || amount > src.cantidad) {
      return { ok: false, message: 'Cantidad inválida para mover.' };
    }
    if (Number(targetCajaId) === src.id_caja) {
      return { ok: false, message: 'Elegí una caja destino distinta.' };
    }

    return runWriteTransaction(
      'MOVE_ATOMIC',
      'Movidas ' + amount + ' u. de "' + src.nombre + '" (#caja ' + src.id_caja + ' → #' + targetCajaId + ')',
      function () {
        var ts = nowIso();
        // Buscar si ya existe un registro equivalente en destino (mismo id_catalogo o mismo nombre exacto)
        var existing = state.tbl_producto_x_caja.find(function (p) {
          if (p.fecha_baja !== null || p.id_caja !== Number(targetCajaId)) return false;
          if (src.id_catalogo && p.id_catalogo === src.id_catalogo) return true;
          return stripDiacritics(p.nombre) === stripDiacritics(src.nombre);
        });

        if (existing) {
          existing.cantidad += amount;
          if (src.mostrar_cantidad || existing.cantidad > 1) {
            existing.mostrar_cantidad = true;
          }
          existing.fecha_modificacion = ts;
        } else {
          state.tbl_producto_x_caja.push({
            id_producto_x_caja: state.nextIds.producto_x_caja++,
            nombre: src.nombre,
            descripcion: src.descripcion,
            fotos: src.fotos.slice(),
            mostrar_cantidad: Boolean(src.mostrar_cantidad),
            cantidad: amount,
            fecha_alta: ts,
            fecha_modificacion: ts,
            fecha_baja: null,
            id_catalogo: src.id_catalogo,
            id_caja: Number(targetCajaId)
          });
        }

        if (amount === src.cantidad) {
          src.cantidad = 0;
          src.fecha_baja = ts;
          src.fecha_modificacion = ts;
        } else {
          src.cantidad -= amount;
          src.fecha_modificacion = ts;
        }
        return { source: src, moved: amount, targetCajaId: Number(targetCajaId) };
      }
    );
  }

  function archiveItem(idItem) {
    return runWriteTransaction('ARCHIVE_ITEM', 'Artículo enviado a papelera', function () {
      var item = getItemById(idItem);
      if (!item) return null;
      var ts = nowIso();
      item.fecha_baja = ts;
      item.fecha_modificacion = ts;
      return item;
    });
  }

  function restoreItem(idItem) {
    return runWriteTransaction('RESTORE_ITEM', 'Artículo restaurado desde papelera', function () {
      var item = getItemById(idItem);
      if (!item) return null;
      var box = getCajaById(item.id_caja);
      if (box && box.fecha_baja !== null) {
        box.fecha_baja = null;
        box.fecha_modificacion = nowIso();
      }
      if (box) {
        var alm = getAlmacenById(box.id_almacen);
        if (alm && alm.fecha_baja !== null) {
          alm.fecha_baja = null;
          alm.fecha_modificacion = nowIso();
        }
      }
      item.fecha_baja = null;
      item.fecha_modificacion = nowIso();
      return item;
    });
  }

  function deletePhotosFromDrive(fileIds) {
    var deleted = 0;
    (fileIds || []).forEach(function (fid) {
      if (state.photosCatalog[fid]) {
        delete state.photosCatalog[fid];
        deleted++;
      }
    });
    return deleted;
  }

  function purgeEntityInternal(kind, id) {
    var numId = Number(id);
    var deletedPhotos = 0;

    if (kind === 'catalogo') {
      state.tbl_producto_x_caja.forEach(function (p) {
        if (p.id_catalogo === numId) p.id_catalogo = null;
      });
      state.tbl_catalogo = state.tbl_catalogo.filter(function (c) {
        return c.id_catalogo !== numId;
      });
    } else if (kind === 'producto') {
      var item = getItemById(numId);
      if (item) {
        deletedPhotos += deletePhotosFromDrive(item.fotos);
        state.tbl_producto_x_caja = state.tbl_producto_x_caja.filter(function (p) {
          return p.id_producto_x_caja !== numId;
        });
      }
    } else if (kind === 'caja') {
      var box = getCajaById(numId);
      if (box) {
        deletedPhotos += deletePhotosFromDrive(box.fotos);
        state.tbl_producto_x_caja
          .filter(function (p) { return p.id_caja === numId; })
          .forEach(function (p) { deletedPhotos += deletePhotosFromDrive(p.fotos); });
        state.tbl_producto_x_caja = state.tbl_producto_x_caja.filter(function (p) { return p.id_caja !== numId; });
        state.tbl_caja = state.tbl_caja.filter(function (c) { return c.id_caja !== numId; });
      }
    } else if (kind === 'almacen') {
      var alm = getAlmacenById(numId);
      if (alm) {
        deletedPhotos += deletePhotosFromDrive(alm.fotos);
        var childBoxes = state.tbl_caja.filter(function (c) { return c.id_almacen === numId; }).map(function (c) { return c.id_caja; });
        childBoxes.forEach(function (cid) {
          var b = getCajaById(cid);
          if (b) deletedPhotos += deletePhotosFromDrive(b.fotos);
          state.tbl_producto_x_caja
            .filter(function (p) { return p.id_caja === cid; })
            .forEach(function (p) { deletedPhotos += deletePhotosFromDrive(p.fotos); });
        });
        state.tbl_producto_x_caja = state.tbl_producto_x_caja.filter(function (p) {
          return childBoxes.indexOf(p.id_caja) === -1;
        });
        state.tbl_caja = state.tbl_caja.filter(function (c) { return c.id_almacen !== numId; });
        state.tbl_almacen = state.tbl_almacen.filter(function (a) { return a.id_almacen !== numId; });
      }
    }
    return deletedPhotos;
  }

  function purgeEntity(kind, id) {
    return runWriteTransaction('PURGE_DRIVE', 'Purga física de ' + kind + ' #' + id + ' + borrado de .jpg en Drive', function () {
      return { deletedPhotos: purgeEntityInternal(kind, id) };
    });
  }

  function purgeAllArchived(filterKind) {
    var targetKind = filterKind || 'all';
    var archived = getArchivedEntities();
    var targets = [];
    if (targetKind === 'all' || targetKind === 'almacen') {
      archived.almacenes.forEach(function (a) { targets.push({ kind: 'almacen', id: a.id_almacen }); });
    }
    if (targetKind === 'all' || targetKind === 'caja') {
      archived.cajas.forEach(function (c) { targets.push({ kind: 'caja', id: c.id_caja }); });
    }
    if (targetKind === 'all' || targetKind === 'producto') {
      archived.productos.forEach(function (p) { targets.push({ kind: 'producto', id: p.id_producto_x_caja }); });
    }
    if (targetKind === 'all' || targetKind === 'catalogo') {
      archived.catalogo.forEach(function (c) { targets.push({ kind: 'catalogo', id: c.id_catalogo }); });
    }
    return runWriteTransaction(
      'PURGE_ALL_DRIVE',
      'Vaciar papelera (' + targetKind + ', ' + targets.length + ' elementos) + borrado de .jpg en Drive',
      function () {
        var deletedPhotos = 0;
        targets.forEach(function (t) {
          deletedPhotos += purgeEntityInternal(t.kind, t.id);
        });
        return { purgedCount: targets.length, deletedPhotos: deletedPhotos };
      }
    );
  }

  function getArchivedEntities() {
    var almacenes = state.tbl_almacen.filter(function (a) { return a.fecha_baja !== null; });
    var cajas = state.tbl_caja.filter(function (c) { return c.fecha_baja !== null; });
    var productos = state.tbl_producto_x_caja.filter(function (p) { return p.fecha_baja !== null; });
    var catalogo = state.tbl_catalogo.filter(function (c) { return c.fecha_baja !== null; });
    return { almacenes: almacenes, cajas: cajas, productos: productos, catalogo: catalogo };
  }

  function resolveDeepLink(uriRaw) {
    var uri = String(uriRaw || '').trim();
    var boxMatch = /^boxhome:\/\/caja\/(\d+)$/i.exec(uri);
    if (boxMatch) {
      return { type: 'caja', id_caja: Number(boxMatch[1]) };
    }
    var connectMatch = /^boxhome:\/\/conectar\?folder=([a-zA-Z0-9_-]+)$/i.exec(uri);
    if (connectMatch) {
      return { type: 'conectar', folderId: connectMatch[1] };
    }
    return null;
  }

  function connectDriveFolder(folderId, label) {
    if (!state.isOnline) {
      return { ok: false, code: 'OFFLINE', message: 'Conectate a Internet para vincular la carpeta compartida.' };
    }
    state.drive.folderId = folderId;
    if (label) state.drive.folderName = label;
    state.drive.lastSyncAt = nowIso();
    pushLog('LINK_FOLDER', 'Carpeta compartida vinculada via QR/DeepLink: folder=' + folderId);
    persist();
    return { ok: true };
  }

  function setSimulatorFlag(key, value) {
    if (key === 'isOnline') state.isOnline = Boolean(value);
    if (key === 'remoteUserVersion') state.remoteUserVersion = Number(value);
    if (key === 'simulateRemoteLock') state.simulateRemoteLock = Boolean(value);
    persist();
  }

  function resetAll() {
    state = createSeedState();
    persist();
    return state;
  }

  global.BoxHomeData = {
    getState: function () { return state; },
    stripDiacritics: stripDiacritics,
    getAlmacenById: getAlmacenById,
    getCajaById: getCajaById,
    getItemById: getItemById,
    getCatalogoById: getCatalogoById,
    getActiveAlmacenes: getActiveAlmacenes,
    getActiveCatalogo: getActiveCatalogo,
    getCatalogoUsage: getCatalogoUsage,
    searchCatalogo: searchCatalogo,
    getActiveCajas: getActiveCajas,
    getActiveItemsInCaja: getActiveItemsInCaja,
    countActiveUnitsInCaja: countActiveUnitsInCaja,
    countActiveBoxesInAlmacen: countActiveBoxesInAlmacen,
    countActiveItemsInAlmacen: countActiveItemsInAlmacen,
    countActiveUnitsInAlmacen: countActiveUnitsInAlmacen,
    searchFTS5: searchFTS5,
    downloadPhotoOnDemand: downloadPhotoOnDemand,
    createAlmacen: createAlmacen,
    updateAlmacen: updateAlmacen,
    archiveAlmacen: archiveAlmacen,
    restoreAlmacen: restoreAlmacen,
    createCatalogo: createCatalogo,
    updateCatalogo: updateCatalogo,
    archiveCatalogo: archiveCatalogo,
    restoreCatalogo: restoreCatalogo,
    createCaja: createCaja,
    updateCaja: updateCaja,
    archiveCaja: archiveCaja,
    restoreCaja: restoreCaja,
    addItemToCaja: addItemToCaja,
    updateItem: updateItem,
    adjustItemQty: adjustItemQty,
    moveItemUnits: moveItemUnits,
    archiveItem: archiveItem,
    restoreItem: restoreItem,
    purgeEntity: purgeEntity,
    purgeAllArchived: purgeAllArchived,
    getArchivedEntities: getArchivedEntities,
    resolveDeepLink: resolveDeepLink,
    connectDriveFolder: connectDriveFolder,
    setSimulatorFlag: setSimulatorFlag,
    resetAll: resetAll
  };
})(typeof window !== 'undefined' ? window : globalThis);
