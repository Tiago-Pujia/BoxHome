/**
 * BoxHomeData — Simulación fiel del modelo SQLite (4 tablas + FTS5 + ETag Lock + Drive /fotos/).
 * Mantiene persistencia temporal en localStorage para validar todos los flujos de la Fase 1.
 */
(function (global) {
  'use strict';

  var STORAGE_KEY = 'boxhome_proto_state_v1';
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
        }
      },
      nextIds: {
        almacen: 5,
        caja: 22,
        producto: 5,
        producto_x_caja: 13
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
          id_caja: 9,
          nombre: 'Mudanza Cocina 2024',
          descripcion: 'Caja vacía enviada a papelera (ideal para probar restauración vía QR #9).',
          fotos: [],
          fecha_alta: '2026-09-20T13:00:00Z',
          fecha_modificacion: '2026-11-29T20:10:00Z',
          fecha_baja: '2026-11-29T20:10:00Z',
          id_almacen: 1
        }
      ],
      tbl_producto: [
        {
          id_producto: 1,
          nombre: 'Luces LED cálidas',
          descripcion: 'Guirnaldas de bajo consumo para interior/exterior.',
          fecha_alta: '2026-11-20T17:02:00Z',
          fecha_modificacion: '2026-11-20T17:02:00Z',
          fecha_baja: null
        },
        {
          id_producto: 2,
          nombre: 'Alargue reforzado 10m',
          descripcion: 'Prolongador bipolar con descarga a tierra.',
          fecha_alta: '2026-10-18T15:35:00Z',
          fecha_modificacion: '2026-10-18T15:35:00Z',
          fecha_baja: null
        },
        {
          id_producto: 3,
          nombre: 'Cable HDMI 2.1 (2m)',
          descripcion: 'Soporte 4K 120Hz mallado.',
          fecha_alta: '2026-10-20T12:15:00Z',
          fecha_modificacion: '2026-10-20T12:15:00Z',
          fecha_baja: null
        },
        {
          id_producto: 4,
          nombre: 'Pilas AA recargables',
          descripcion: 'Ni-MH 2500 mAh precargadas.',
          fecha_alta: '2026-10-21T09:40:00Z',
          fecha_modificacion: '2026-10-21T09:40:00Z',
          fecha_baja: null
        }
      ],
      tbl_producto_x_caja: [
        {
          id_producto_x_caja: 1,
          contiene: 1,
          nombre: 'Árbol de Navidad',
          descripcion: 'Plegable 1.8m, con pie metálico.',
          fotos: [],
          fecha_alta: '2026-11-20T17:05:00Z',
          fecha_modificacion: '2026-11-20T17:05:00Z',
          fecha_baja: null,
          id_producto: null,
          id_caja: 14
        },
        {
          id_producto_x_caja: 2,
          contiene: 3,
          nombre: 'Luces LED cálidas',
          descripcion: 'Guirnaldas de 10m, todas probadas.',
          fotos: ['1gHiLucesLed01'],
          fecha_alta: '2026-11-20T17:06:00Z',
          fecha_modificacion: '2026-12-01T21:15:00Z',
          fecha_baja: null,
          id_producto: 1,
          id_caja: 14
        },
        {
          id_producto_x_caja: 3,
          contiene: 24,
          nombre: 'Decoraciones y esferas',
          descripcion: 'Bolas rojas/doradas y estrella de punta.',
          fotos: [],
          fecha_alta: '2026-11-20T17:08:00Z',
          fecha_modificacion: '2026-11-20T17:08:00Z',
          fecha_baja: null,
          id_producto: null,
          id_caja: 14
        },
        {
          id_producto_x_caja: 4,
          contiene: 1,
          nombre: 'Taladro percutor 750W',
          descripcion: 'Incluye llave de mandril y tope de profundidad.',
          fotos: ['1jKlTaladro01'],
          fecha_alta: '2026-10-18T15:40:00Z',
          fecha_modificacion: '2026-10-18T15:40:00Z',
          fecha_baja: null,
          id_producto: null,
          id_caja: 15
        },
        {
          id_producto_x_caja: 5,
          contiene: 12,
          nombre: 'Juego de mechas HSS',
          descripcion: 'Medidas de 2mm a 10mm en estuche plástico.',
          fotos: [],
          fecha_alta: '2026-10-18T15:42:00Z',
          fecha_modificacion: '2026-10-18T15:42:00Z',
          fecha_baja: null,
          id_producto: null,
          id_caja: 15
        },
        {
          id_producto_x_caja: 6,
          contiene: 2,
          nombre: 'Alargue reforzado 10m',
          descripcion: 'Uno naranja y uno negro revisados.',
          fotos: [],
          fecha_alta: '2026-10-18T15:45:00Z',
          fecha_modificacion: '2026-11-26T10:05:00Z',
          fecha_baja: null,
          id_producto: 2,
          id_caja: 15
        },
        {
          id_producto_x_caja: 7,
          contiene: 4,
          nombre: 'Cable HDMI 2.1 (2m)',
          descripcion: 'Enrollados con precinto de velcro.',
          fotos: ['1mNoCablesHdmi'],
          fecha_alta: '2026-10-20T12:20:00Z',
          fecha_modificacion: '2026-11-30T19:45:00Z',
          fecha_baja: null,
          id_producto: 3,
          id_caja: 7
        },
        {
          id_producto_x_caja: 8,
          contiene: 8,
          nombre: 'Pilas AA recargables',
          descripcion: 'Cargadas 100%, en estuche acrílico azul.',
          fotos: [],
          fecha_alta: '2026-10-21T09:42:00Z',
          fecha_modificacion: '2026-10-21T09:42:00Z',
          fecha_baja: null,
          id_producto: 4,
          id_caja: 7
        },
        {
          id_producto_x_caja: 9,
          contiene: 1,
          nombre: 'Cargador USB-C 65W',
          descripcion: 'Repuesto portátil con cable trenzado.',
          fotos: [],
          fecha_alta: '2026-11-12T20:10:00Z',
          fecha_modificacion: '2026-11-12T20:10:00Z',
          fecha_baja: null,
          id_producto: null,
          id_caja: 7
        },
        {
          id_producto_x_caja: 10,
          contiene: 2,
          nombre: 'Adaptador universal de viaje',
          descripcion: 'Con fusible de repuesto para Europa / EE.UU.',
          fotos: [],
          fecha_alta: '2026-11-04T18:25:00Z',
          fecha_modificacion: '2026-11-04T18:25:00Z',
          fecha_baja: null,
          id_producto: null,
          id_caja: 8
        },
        {
          id_producto_x_caja: 11,
          contiene: 3,
          nombre: 'Camperas térmicas',
          descripcion: 'Talles M y L limpias y selladas.',
          fotos: [],
          fecha_alta: '2026-11-10T16:10:00Z',
          fecha_modificacion: '2026-11-10T16:10:00Z',
          fecha_baja: null,
          id_producto: null,
          id_caja: 21
        },
        {
          id_producto_x_caja: 12,
          contiene: 1,
          nombre: 'Estrella luminosa rota',
          descripcion: 'Conector dañado; conservada en papelera con foto para probar purga física.',
          fotos: ['1pQrEstrellaRota'],
          fecha_alta: '2026-11-20T17:12:00Z',
          fecha_modificacion: '2026-11-28T11:30:00Z',
          fecha_baja: '2026-11-28T11:30:00Z',
          id_producto: null,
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
        if (parsed && Array.isArray(parsed.tbl_almacen) && Array.isArray(parsed.tbl_caja)) {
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

  function getProductoById(id) {
    if (id === null || id === undefined) return null;
    return state.tbl_producto.find(function (p) { return p.id_producto === Number(id); }) || null;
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
      return acc + Number(item.contiene || 0);
    }, 0);
  }

  function countActiveBoxesInAlmacen(idAlmacen) {
    return getActiveCajas(idAlmacen).length;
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
        var cat = getProductoById(p.id_producto);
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
    if (photoAction === 'remove') {
      deletePhotosFromDrive(currentFotos);
      return [];
    }
    if (photoAction === 'replace' && photoInput) {
      deletePhotosFromDrive(currentFotos);
      return [registerCompressedPhoto(label, scene, photoInput)];
    }
    return currentFotos;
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

  function addItemToCaja(payload) {
    return runWriteTransaction('INSERT_ITEM', 'Agregado "' + payload.nombre + '" en caja #' + payload.id_caja, function () {
      var ts = nowIso();
      var catalogId = payload.id_producto ? Number(payload.id_producto) : null;
      if (!catalogId && payload.saveToCatalog) {
        var newProd = {
          id_producto: state.nextIds.producto++,
          nombre: payload.nombre.trim(),
          descripcion: (payload.descripcion || '').trim(),
          fecha_alta: ts,
          fecha_modificacion: ts,
          fecha_baja: null
        };
        state.tbl_producto.push(newProd);
        catalogId = newProd.id_producto;
      }
      var fotos = [];
      var photoPayload = payload.photoInput || payload.addPhoto;
      if (photoPayload) {
        fotos.push(registerCompressedPhoto(payload.nombre, 'lights', photoPayload));
      }
      var item = {
        id_producto_x_caja: state.nextIds.producto_x_caja++,
        contiene: Math.max(0, Number(payload.contiene || 1)),
        nombre: payload.nombre.trim(),
        descripcion: (payload.descripcion || '').trim(),
        fotos: fotos,
        fecha_alta: ts,
        fecha_modificacion: ts,
        fecha_baja: null,
        id_producto: catalogId,
        id_caja: Number(payload.id_caja)
      };
      state.tbl_producto_x_caja.push(item);
      return item;
    });
  }

  function updateItem(idItem, nombre, descripcion, contiene, idProducto, photoAction, photoInput) {
    return runWriteTransaction('UPDATE_ITEM', 'Editado ítem "' + nombre + '"', function () {
      var item = getItemById(idItem);
      if (!item) return null;
      item.nombre = nombre.trim();
      item.descripcion = (descripcion || '').trim();
      item.contiene = Math.max(0, Number(contiene));
      if (idProducto !== undefined) {
        item.id_producto = idProducto ? Number(idProducto) : null;
      }
      if (photoAction) {
        item.fotos = applyPhotoMutation(item.fotos, nombre, 'lights', photoAction, photoInput);
      }
      item.fecha_modificacion = nowIso();
      return item;
    });
  }

  function adjustItemQty(idItem, delta) {
    return runWriteTransaction('ADJUST_QTY', 'Stock ajustado (' + (delta > 0 ? '+' + delta : delta) + ')', function () {
      var item = getItemById(idItem);
      if (!item) return null;
      item.contiene = Math.max(0, Number(item.contiene) + Number(delta));
      item.fecha_modificacion = nowIso();
      return item;
    });
  }

  function moveItemUnits(idItem, targetCajaId, qty) {
    var src = getItemById(idItem);
    if (!src) return { ok: false, message: 'Artículo no encontrado.' };
    var amount = Number(qty);
    if (!amount || amount < 1 || amount > src.contiene) {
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
        // Buscar si ya existe un registro equivalente en destino (mismo id_producto o mismo nombre exacto)
        var existing = state.tbl_producto_x_caja.find(function (p) {
          if (p.fecha_baja !== null || p.id_caja !== Number(targetCajaId)) return false;
          if (src.id_producto && p.id_producto === src.id_producto) return true;
          return stripDiacritics(p.nombre) === stripDiacritics(src.nombre);
        });

        if (existing) {
          existing.contiene += amount;
          existing.fecha_modificacion = ts;
        } else {
          state.tbl_producto_x_caja.push({
            id_producto_x_caja: state.nextIds.producto_x_caja++,
            contiene: amount,
            nombre: src.nombre,
            descripcion: src.descripcion,
            fotos: src.fotos.slice(),
            fecha_alta: ts,
            fecha_modificacion: ts,
            fecha_baja: null,
            id_producto: src.id_producto,
            id_caja: Number(targetCajaId)
          });
        }

        if (amount === src.contiene) {
          src.contiene = 0;
          src.fecha_baja = ts;
          src.fecha_modificacion = ts;
        } else {
          src.contiene -= amount;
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

  function purgeEntity(kind, id) {
    return runWriteTransaction('PURGE_DRIVE', 'Purga física de ' + kind + ' #' + id + ' + borrado de .jpg en Drive', function () {
      var numId = Number(id);
      var deletedPhotos = 0;

      if (kind === 'producto') {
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
      return { deletedPhotos: deletedPhotos };
    });
  }

  function getArchivedEntities() {
    var almacenes = state.tbl_almacen.filter(function (a) { return a.fecha_baja !== null; });
    var cajas = state.tbl_caja.filter(function (c) { return c.fecha_baja !== null; });
    var productos = state.tbl_producto_x_caja.filter(function (p) { return p.fecha_baja !== null; });
    return { almacenes: almacenes, cajas: cajas, productos: productos };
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
    getAlmacenById: getAlmacenById,
    getCajaById: getCajaById,
    getItemById: getItemById,
    getProductoById: getProductoById,
    getActiveAlmacenes: getActiveAlmacenes,
    getActiveCajas: getActiveCajas,
    getActiveItemsInCaja: getActiveItemsInCaja,
    countActiveUnitsInCaja: countActiveUnitsInCaja,
    countActiveBoxesInAlmacen: countActiveBoxesInAlmacen,
    countActiveUnitsInAlmacen: countActiveUnitsInAlmacen,
    searchFTS5: searchFTS5,
    downloadPhotoOnDemand: downloadPhotoOnDemand,
    createAlmacen: createAlmacen,
    updateAlmacen: updateAlmacen,
    archiveAlmacen: archiveAlmacen,
    restoreAlmacen: restoreAlmacen,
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
    getArchivedEntities: getArchivedEntities,
    resolveDeepLink: resolveDeepLink,
    connectDriveFolder: connectDriveFolder,
    setSimulatorFlag: setSimulatorFlag,
    resetAll: resetAll
  };
})(typeof window !== 'undefined' ? window : globalThis);
