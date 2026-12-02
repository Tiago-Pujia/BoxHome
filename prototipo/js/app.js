/**
 * BoxHomeApp — Controlador completo del prototipo temporal de interfaz (Fase 1).
 * Valida navegación jerárquica, buscador FTS5, QR, etiquetas PDF, fotos bajo demanda y papelera.
 */
(function (global) {
  'use strict';

  var Data = global.BoxHomeData;
  var QR = global.BoxHomeQR;

  var ui = {
    view: 'almacenes', // almacenes | almacen_detail | caja_detail | search | qr_scanner | pdf_labels | trash | settings
    selectedAlmacenId: 1,
    selectedCajaId: 14,
    searchQuery: '',
    trashFilter: 'all',
    viewportMode: 'desktop',
    syncDrawerOpen: false,
    pdf: {
      paper: 'a4', // a4 | letter
      template: '2x4', // 2x4 | 3x7 | 1x1
      selectedBoxIds: [14, 15, 7],
      showLocation: true,
      showCutLines: true,
      showUri: true
    }
  };

  function esc(val) {
    return String(val === undefined || val === null ? '' : val)
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;')
      .replace(/'/g, '&#39;');
  }

  function formatShortDate(iso) {
    if (!iso) return '—';
    return iso.replace('T', ' ').replace('Z', ' UTC');
  }

  function showToast(msg, kind) {
    var container = document.getElementById('toast-container');
    var el = document.createElement('div');
    el.className = 'toast' + (kind ? ' toast--' + kind : '');
    el.textContent = msg;
    container.appendChild(el);
    setTimeout(function () {
      if (el.parentNode) el.parentNode.removeChild(el);
    }, 3600);
  }

  function handleWriteResult(res, successMsg) {
    if (!res.ok) {
      showToast(res.message, 'error');
      renderChrome();
      return false;
    }
    if (successMsg) showToast(successMsg, 'ok');
    return true;
  }

  function getNavItems() {
    var archived = Data.getArchivedEntities();
    var trashCount = archived.almacenes.length + archived.cajas.length + archived.productos.length;
    return [
      { id: 'almacenes', label: 'Almacenes', mobLabel: 'Inicio', icon: iconHome(), badge: Data.getActiveAlmacenes().length },
      { id: 'search', label: 'Buscador FTS5', mobLabel: 'Buscar', icon: iconSearch(), badge: null },
      { id: 'qr_scanner', label: 'Escáner QR / #ID', mobLabel: 'QR', icon: iconQr(), badge: null },
      { id: 'pdf_labels', label: 'Etiquetas PDF', mobLabel: 'Etiquetas', icon: iconPrint(), badge: null },
      { id: 'trash', label: 'Archivados / Papelera', mobLabel: 'Papelera', icon: iconTrash(), badge: trashCount || null },
      { id: 'settings', label: 'Compartir y Ajustes', mobLabel: 'Ajustes', icon: iconSettings(), badge: null }
    ];
  }

  function isAlmacenFamilyActive(navId) {
    if (navId === 'almacenes') {
      return ui.view === 'almacenes' || ui.view === 'almacen_detail' || ui.view === 'caja_detail';
    }
    return ui.view === navId;
  }

  function navigate(viewName, params) {
    params = params || {};
    ui.view = viewName;
    if (params.id_almacen !== undefined) ui.selectedAlmacenId = Number(params.id_almacen);
    if (params.id_caja !== undefined) ui.selectedCajaId = Number(params.id_caja);
    if (params.searchQuery !== undefined) ui.searchQuery = params.searchQuery;
    render();
    var main = document.getElementById('app-main');
    if (main) main.scrollTop = 0;
  }

  function render() {
    renderChrome();
    renderMain();
    renderSyncDrawer();
  }

  function renderChrome() {
    var st = Data.getState();

    // Simulador bar
    var onlineBtn = document.getElementById('sim-online-btn');
    var onlineTxt = document.getElementById('sim-online-text');
    onlineBtn.className = 'sim-chip ' + (st.isOnline ? 'sim-chip--ok' : 'sim-chip--danger');
    onlineTxt.textContent = st.isOnline ? 'Red: Conectado' : 'Red: Sin Internet (RNF-04)';

    var lockBtn = document.getElementById('sim-lock-btn');
    var lockTxt = document.getElementById('sim-lock-text');
    lockBtn.className = 'sim-chip ' + (st.simulateRemoteLock ? 'sim-chip--warn' : 'sim-chip--ok');
    lockTxt.textContent = st.simulateRemoteLock ? '.lock: Ocupado (412)' : '.lock: Libre';

    var verBtn = document.getElementById('sim-version-btn');
    var verTxt = document.getElementById('sim-version-text');
    verBtn.className = 'sim-chip ' + (st.remoteUserVersion > st.appSupportedVersion ? 'sim-chip--warn' : '');
    verTxt.textContent = st.remoteUserVersion > st.appSupportedVersion ? 'Esquema: v2 (Superior)' : 'Esquema: v1';

    // Guards
    document.getElementById('offline-blocker').classList.toggle('hidden', st.isOnline);
    document.getElementById('version-blocker').classList.toggle('hidden', !st.isOnline || st.remoteUserVersion <= st.appSupportedVersion);

    // Viewport mode
    var stage = document.getElementById('stage-wrapper');
    stage.classList.toggle('mode-desktop', ui.viewportMode === 'desktop');
    stage.classList.toggle('mode-mobile', ui.viewportMode === 'mobile');
    document.getElementById('vp-desktop-btn').classList.toggle('is-active', ui.viewportMode === 'desktop');
    document.getElementById('vp-mobile-btn').classList.toggle('is-active', ui.viewportMode === 'mobile');

    // Sidebar Drive Pill
    var drivePill = document.getElementById('sidebar-drive-pill');
    drivePill.innerHTML =
      '<div class="drive-status-card__top"><span>Google Drive</span><span class="pill pill--emerald">' +
      (st.isOnline ? 'Activo' : 'Offline') +
      '</span></div>' +
      '<div class="drive-status-card__sub" title="' + esc(st.drive.folderName) + '">' +
      esc(st.drive.folderName) +
      '</div>' +
      '<div class="drive-status-card__sub mono">' +
      esc(st.drive.scope) +
      '</div>';

    document.getElementById('sidebar-lock-code').textContent = st.simulateRemoteLock ? 'locked (412)' : st.drive.lockStatus;

    // Header Sync Pill
    var syncPill = document.getElementById('header-sync-btn');
    var syncLbl = document.getElementById('header-sync-label');
    syncPill.className = 'sync-pill' + (!st.isOnline ? ' is-offline' : st.simulateRemoteLock ? ' is-locked' : '');
    syncLbl.textContent = !st.isOnline ? 'Sin conexión' : st.simulateRemoteLock ? '.lock ocupado' : 'Drive al día';

    // Sidebar & Mobile nav
    var navItems = getNavItems();
    var sideNav = document.getElementById('sidebar-nav');
    sideNav.innerHTML = navItems
      .map(function (item) {
        var active = isAlmacenFamilyActive(item.id);
        return (
          '<button type="button" class="nav-item' +
          (active ? ' is-active' : '') +
          '" data-nav="' +
          item.id +
          '">' +
          '<span class="nav-item__left">' +
          item.icon +
          '<span>' +
          esc(item.label) +
          '</span></span>' +
          (item.badge !== null ? '<span class="nav-badge">' + item.badge + '</span>' : '') +
          '</button>'
        );
      })
      .join('');

    var mobNav = document.getElementById('mobile-nav');
    var mobItems = navItems.slice(0, 5);
    mobItems[4] = navItems[4]; // Papelera
    mobNav.innerHTML = navItems
      .filter(function (i) { return i.id !== 'settings'; })
      .map(function (item) {
        var active = isAlmacenFamilyActive(item.id);
        return (
          '<button type="button" class="mob-tab' +
          (active ? ' is-active' : '') +
          '" data-nav="' +
          item.id +
          '">' +
          item.icon +
          '<span>' +
          esc(item.mobLabel) +
          '</span>' +
          (item.badge !== null && item.id === 'trash' ? '<span class="mob-tab__badge">' + item.badge + '</span>' : '') +
          '</button>'
        );
      })
      .concat([
        '<button type="button" class="mob-tab' +
          (ui.view === 'settings' ? ' is-active' : '') +
          '" data-nav="settings">' +
          iconSettings() +
          '<span>Ajustes</span></button>'
      ])
      .join('');

    // Title & Route
    var meta = computeHeaderMeta();
    document.getElementById('app-view-title').textContent = meta.title;
    document.getElementById('app-view-subtitle').textContent = meta.subtitle;
    document.getElementById('proto-route-label').textContent = meta.route;
  }

  function computeHeaderMeta() {
    if (ui.view === 'almacenes') {
      return {
        title: 'Almacenes del Hogar',
        subtitle: 'Espacios físicos registrados en inventario.db',
        route: 'Almacenes'
      };
    }
    if (ui.view === 'almacen_detail') {
      var alm = Data.getAlmacenById(ui.selectedAlmacenId);
      return {
        title: alm ? alm.ubicacion : 'Almacén',
        subtitle: 'Cajas físicas guardadas en este espacio',
        route: 'Almacenes → ' + (alm ? alm.ubicacion : '')
      };
    }
    if (ui.view === 'caja_detail') {
      var box = Data.getCajaById(ui.selectedCajaId);
      var parent = box ? Data.getAlmacenById(box.id_almacen) : null;
      return {
        title: box ? 'Caja #' + box.id_caja + ' · ' + box.nombre : 'Ficha de Caja',
        subtitle: parent ? 'Ubicada en ' + parent.ubicacion : 'Detalle y stock en tiempo real',
        route: 'Almacenes → ' + (parent ? parent.ubicacion + ' → ' : '') + (box ? 'Caja #' + box.id_caja : '')
      };
    }
    if (ui.view === 'search') {
      return { title: 'Buscador Global (FTS5)', subtitle: 'Búsqueda instantánea sin abrir cajas físicas', route: 'Buscador FTS5' };
    }
    if (ui.view === 'qr_scanner') {
      return { title: 'Escáner QR y Acceso Manual', subtitle: 'Leé etiquetas boxhome://caja/<id> o invitaciones', route: 'Escáner QR' };
    }
    if (ui.view === 'pdf_labels') {
      return { title: 'Etiquetas PDF Listas para Imprimir', subtitle: 'Hojas A4 / Carta en grilla o etiqueta grande', route: 'Etiquetas PDF' };
    }
    if (ui.view === 'trash') {
      return { title: 'Archivados / Papelera', subtitle: 'Restaurá en 1 toque o purgá fotos y registros definitivamente', route: 'Papelera' };
    }
    return { title: 'Compartir Inventario y Ajustes', subtitle: 'Carpeta compartida Google Drive, QR de vinculación e IA (Fase 6)', route: 'Ajustes' };
  }

  function renderMain() {
    var main = document.getElementById('app-main');
    switch (ui.view) {
      case 'almacenes':
        main.innerHTML = viewAlmacenes();
        break;
      case 'almacen_detail':
        main.innerHTML = viewAlmacenDetail();
        break;
      case 'caja_detail':
        main.innerHTML = viewCajaDetail();
        break;
      case 'search':
        main.innerHTML = viewSearch();
        break;
      case 'qr_scanner':
        main.innerHTML = viewQrScanner();
        break;
      case 'pdf_labels':
        main.innerHTML = viewPdfLabels();
        syncPrintSheet();
        break;
      case 'trash':
        main.innerHTML = viewTrash();
        break;
      case 'settings':
        main.innerHTML = viewSettings();
        break;
    }
  }

  /* ================= VISTAS ================= */

  function viewAlmacenes() {
    var almacenes = Data.getActiveAlmacenes();
    var cajas = Data.getActiveCajas();
    var totalUnits = cajas.reduce(function (acc, b) { return acc + Data.countActiveUnitsInCaja(b.id_caja); }, 0);
    var st = Data.getState();
    var uncachedPhotos = Object.keys(st.photosCatalog).filter(function (fid) {
      return !st.photosCatalog[fid].cached;
    }).length;

    var cards = almacenes
      .map(function (alm) {
        var boxCount = Data.countActiveBoxesInAlmacen(alm.id_almacen);
        var unitCount = Data.countActiveUnitsInAlmacen(alm.id_almacen);
        var photoHtml = alm.fotos.length
          ? '<button type="button" class="pill pill--sky" data-action="view-photo" data-fid="' +
            esc(alm.fotos[0]) +
            '">📷 ' +
            (st.photosCatalog[alm.fotos[0]] && st.photosCatalog[alm.fotos[0]].cached ? 'Foto en caché' : '1 foto en Drive (bajo demanda)') +
            '</button>'
          : '<span class="pill pill--slate">Sin fotos</span>';

        return (
          '<article class="card entity-card">' +
          '<div class="entity-card__head">' +
          '<div>' +
          '<span class="pill pill--id">Almacén #' + alm.id_almacen + '</span>' +
          '<h3 class="entity-card__title" style="margin-top:8px">' + esc(alm.ubicacion) + '</h3>' +
          '<p class="entity-card__desc">' + esc(alm.descripcion || 'Sin descripción registrada.') + '</p>' +
          '</div>' +
          '</div>' +
          '<div class="entity-card__meta">' +
          '<span class="pill pill--slate">' + boxCount + (boxCount === 1 ? ' caja' : ' cajas') + '</span>' +
          '<span class="pill pill--slate">' + unitCount + ' unidades</span>' +
          photoHtml +
          '</div>' +
          '<div class="entity-card__actions">' +
          '<button type="button" class="btn btn--dark btn--sm" data-action="open-almacen" data-id="' + alm.id_almacen + '">Ver cajas →</button>' +
          '<button type="button" class="btn btn--outline btn--sm" data-action="edit-almacen" data-id="' + alm.id_almacen + '">Editar</button>' +
          '<button type="button" class="btn btn--danger-outline btn--sm" data-action="archive-almacen" data-id="' + alm.id_almacen + '">Papelera</button>' +
          '</div>' +
          '</article>'
        );
      })
      .join('');

    return (
      '<form class="search-hero" data-form="quick-search">' +
      iconSearch() +
      '<input type="text" id="home-quick-search" placeholder="Buscar artículo, caja o #ID (ej. luces, #14, hdmi)..." aria-label="Búsqueda rápida">' +
      '<button type="submit" class="btn btn--primary btn--sm">Buscar</button>' +
      '</form>' +
      '<div class="stats-strip">' +
      '<div class="stat-box"><div class="stat-box__val">' + almacenes.length + '</div><div class="stat-box__lbl">Almacenes activos</div></div>' +
      '<div class="stat-box"><div class="stat-box__val">' + cajas.length + '</div><div class="stat-box__lbl">Cajas etiquetables</div></div>' +
      '<div class="stat-box"><div class="stat-box__val">' + totalUnits + '</div><div class="stat-box__lbl">Unidades en stock</div></div>' +
      '<div class="stat-box"><div class="stat-box__val">' + uncachedPhotos + '</div><div class="stat-box__lbl">Fotos sin descargar</div></div>' +
      '</div>' +
      '<div class="section-bar">' +
      '<h2 class="section-title">Espacios del hogar</h2>' +
      '<div style="display:flex;gap:8px;flex-wrap:wrap">' +
      '<button type="button" class="btn btn--outline btn--sm" data-nav="qr_scanner">Escanear QR</button>' +
      '<button type="button" class="btn btn--primary btn--sm" data-action="new-almacen">+ Nuevo Almacén</button>' +
      '</div>' +
      '</div>' +
      (almacenes.length
        ? '<div class="grid-cards">' + cards + '</div>'
        : '<div class="card"><p class="muted">No hay almacenes activos. Creá el primero o restaurá desde Archivados / Papelera.</p></div>')
    );
  }

  function viewAlmacenDetail() {
    var alm = Data.getAlmacenById(ui.selectedAlmacenId);
    if (!alm) return '<div class="card">Almacén no encontrado.</div>';

    var boxes = Data.getActiveCajas(alm.id_almacen);
    var st = Data.getState();

    var photoControls = alm.fotos
      .map(function (fid) {
        var ph = st.photosCatalog[fid];
        if (!ph) return '';
        return (
          '<button type="button" class="btn btn--outline btn--sm" data-action="view-photo" data-fid="' + esc(fid) + '">' +
          (ph.cached ? '📷 Ver foto en caché (' + ph.sizeKb + ' KB)' : '☁️ Descargar foto (' + ph.sizeKb + ' KB)') +
          '</button>'
        );
      })
      .join('');

    var boxCards = boxes
      .map(function (box) {
        var itemsCount = Data.getActiveItemsInCaja(box.id_caja).length;
        var unitsCount = Data.countActiveUnitsInCaja(box.id_caja);
        var qrThumb = QR.toSvg('boxhome://caja/' + box.id_caja, { margin: 1 });
        return (
          '<article class="card entity-card">' +
          '<div class="entity-card__head">' +
          '<div style="min-width:0">' +
          '<span class="pill pill--id">#' + box.id_caja + '</span>' +
          '<h3 class="entity-card__title" style="margin-top:8px">' + esc(box.nombre) + '</h3>' +
          '<p class="entity-card__desc">' + esc(box.descripcion || 'Sin notas.') + '</p>' +
          '</div>' +
          '<div class="box-mini-qr" title="QR boxhome://caja/' + box.id_caja + '">' + qrThumb + '</div>' +
          '</div>' +
          '<div class="entity-card__meta">' +
          '<span class="pill pill--slate">' + itemsCount + ' artículos</span>' +
          '<span class="pill pill--slate">' + unitsCount + ' unidades</span>' +
          (box.fotos.length ? '<span class="pill pill--sky">📷 ' + box.fotos.length + ' foto</span>' : '') +
          '</div>' +
          '<div class="entity-card__actions">' +
          '<button type="button" class="btn btn--dark btn--sm" data-action="open-caja" data-id="' + box.id_caja + '">Abrir ficha →</button>' +
          '<button type="button" class="btn btn--outline btn--sm" data-action="print-single-pdf" data-id="' + box.id_caja + '">Etiqueta PDF</button>' +
          '<button type="button" class="btn btn--outline btn--sm" data-action="edit-caja" data-id="' + box.id_caja + '">Editar / Mover</button>' +
          '</div>' +
          '</article>'
        );
      })
      .join('');

    return (
      '<div class="breadcrumb">' +
      '<button type="button" data-nav="almacenes">Almacenes</button>' +
      '<span>/</span>' +
      '<strong>' + esc(alm.ubicacion) + '</strong>' +
      '</div>' +
      '<section class="card" style="margin-bottom:18px">' +
      '<div class="entity-card__head">' +
      '<div>' +
      '<span class="pill pill--id">Almacén #' + alm.id_almacen + '</span>' +
      '<h2 style="margin:8px 0 4px">' + esc(alm.ubicacion) + '</h2>' +
      '<p class="muted" style="margin:0">' + esc(alm.descripcion || 'Sin descripción.') + '</p>' +
      '<p class="small muted mono" style="margin:8px 0 0">Alta: ' + esc(formatShortDate(alm.fecha_alta)) + ' · Modif.: ' + esc(formatShortDate(alm.fecha_modificacion)) + '</p>' +
      '</div>' +
      '<div style="display:flex;gap:8px;flex-wrap:wrap">' +
      photoControls +
      '<button type="button" class="btn btn--outline btn--sm" data-action="edit-almacen" data-id="' + alm.id_almacen + '">Editar</button>' +
      '</div>' +
      '</div>' +
      '</section>' +
      '<div class="section-bar">' +
      '<h2 class="section-title">Cajas en este espacio (' + boxes.length + ')</h2>' +
      '<button type="button" class="btn btn--primary btn--sm" data-action="new-caja" data-almacen="' + alm.id_almacen + '">+ Nueva Caja</button>' +
      '</div>' +
      (boxes.length
        ? '<div class="grid-cards">' + boxCards + '</div>'
        : '<div class="card"><p class="muted">Este almacén aún no tiene cajas activas. Creá la primera con el botón "+ Nueva Caja".</p></div>')
    );
  }

  function viewCajaDetail() {
    var box = Data.getCajaById(ui.selectedCajaId);
    if (!box) return '<div class="card">Caja no encontrada.</div>';
    var alm = Data.getAlmacenById(box.id_almacen);
    var items = Data.getActiveItemsInCaja(box.id_caja);
    var st = Data.getState();
    var qrSvg = QR.toSvg('boxhome://caja/' + box.id_caja, { margin: 2 });

    var boxPhotosHtml = box.fotos
      .map(function (fid) {
        var ph = st.photosCatalog[fid];
        if (!ph) return '';
        return (
          '<button type="button" class="btn btn--outline btn--sm" data-action="view-photo" data-fid="' + esc(fid) + '">' +
          (ph.cached ? '📷 Ver foto de caja (' + ph.sizeKb + ' KB · en caché)' : '☁️ Descargar foto de caja (' + ph.sizeKb + ' KB)') +
          '</button>'
        );
      })
      .join('');

    var archivedBanner =
      box.fecha_baja !== null
        ? '<div class="archived-banner">' +
          '<div><strong>⚠️ Esta caja está en Archivados / Papelera</strong><div class="small">Archivada el ' +
          esc(formatShortDate(box.fecha_baja)) +
          '. Restaurála en un toque para volver a incluirla en búsquedas FTS5.</div></div>' +
          '<button type="button" class="btn btn--emerald btn--sm" data-action="restore-caja" data-id="' + box.id_caja + '">Restaurar caja ahora</button>' +
          '</div>'
        : '';

    var itemsHtml = items
      .map(function (it) {
        var catalogTag = it.id_producto
          ? '<span class="pill pill--sky">Catálogo #' + it.id_producto + '</span>'
          : '<span class="pill pill--slate">Carga directa</span>';

        var itemPhotoBtn = it.fotos.length
          ? '<button type="button" class="btn btn--outline btn--sm" data-action="view-photo" data-fid="' + esc(it.fotos[0]) + '">' +
            (st.photosCatalog[it.fotos[0]] && st.photosCatalog[it.fotos[0]].cached ? '📷 Ver foto' : '☁️ Descargar foto') +
            '</button>'
          : '';

        return (
          '<div class="item-row">' +
          '<div class="item-row__info">' +
          '<div class="item-row__top">' +
          '<span class="item-row__name">' + esc(it.nombre) + '</span>' +
          catalogTag +
          '</div>' +
          '<p class="entity-card__desc" style="margin-top:4px">' + esc(it.descripcion || 'Sin notas adicionales.') + '</p>' +
          '<div class="small muted mono" style="margin-top:4px">Modif.: ' + esc(formatShortDate(it.fecha_modificacion)) + '</div>' +
          '</div>' +
          '<div class="item-row__controls">' +
          itemPhotoBtn +
          '<div class="qty-stepper" aria-label="Ajustar cantidad de ' + esc(it.nombre) + '">' +
          '<button type="button" data-action="qty-dec" data-id="' + it.id_producto_x_caja + '" title="Restar 1 unidad">−</button>' +
          '<span class="qty-stepper__val">' + it.contiene + ' unid.</span>' +
          '<button type="button" data-action="qty-inc" data-id="' + it.id_producto_x_caja + '" title="Sumar 1 unidad">+</button>' +
          '</div>' +
          '<button type="button" class="btn btn--outline btn--sm" data-action="move-item" data-id="' + it.id_producto_x_caja + '">Mover</button>' +
          '<button type="button" class="btn btn--outline btn--sm" data-action="edit-item" data-id="' + it.id_producto_x_caja + '">Editar</button>' +
          '<button type="button" class="btn btn--danger-outline btn--sm" data-action="archive-item" data-id="' + it.id_producto_x_caja + '" title="Enviar a papelera">🗑</button>' +
          '</div>' +
          '</div>'
        );
      })
      .join('');

    return (
      '<div class="breadcrumb">' +
      '<button type="button" data-nav="almacenes">Almacenes</button>' +
      '<span>/</span>' +
      (alm
        ? '<button type="button" data-action="open-almacen" data-id="' + alm.id_almacen + '">' + esc(alm.ubicacion) + '</button><span>/</span>'
        : '') +
      '<strong>Caja #' + box.id_caja + '</strong>' +
      '</div>' +
      archivedBanner +
      '<section class="card box-hero">' +
      '<div>' +
      '<div style="display:flex;align-items:center;gap:8px;flex-wrap:wrap">' +
      '<span class="pill pill--id">#' + box.id_caja + '</span>' +
      (alm ? '<span class="pill pill--slate">📍 ' + esc(alm.ubicacion) + '</span>' : '') +
      '</div>' +
      '<h2 style="margin:10px 0 6px">' + esc(box.nombre) + '</h2>' +
      '<p class="muted" style="margin:0 0 10px">' + esc(box.descripcion || 'Sin descripción física.') + '</p>' +
      '<div class="small muted mono" style="margin-bottom:12px">Alta: ' +
      esc(formatShortDate(box.fecha_alta)) +
      ' · Actualizada: ' +
      esc(formatShortDate(box.fecha_modificacion)) +
      '</div>' +
      '<div style="display:flex;gap:8px;flex-wrap:wrap">' +
      '<button type="button" class="btn btn--primary btn--sm" data-action="add-item" data-caja="' + box.id_caja + '">+ Agregar Objeto</button>' +
      '<button type="button" class="btn btn--outline btn--sm" data-action="print-single-pdf" data-id="' + box.id_caja + '">Imprimir Etiqueta PDF</button>' +
      '<button type="button" class="btn btn--outline btn--sm" data-action="edit-caja" data-id="' + box.id_caja + '">Editar / Reubicar</button>' +
      boxPhotosHtml +
      (box.fecha_baja === null
        ? '<button type="button" class="btn btn--danger-outline btn--sm" data-action="archive-caja" data-id="' + box.id_caja + '">Papelera</button>'
        : '') +
      '</div>' +
      '</div>' +
      '<div class="box-hero__qr">' +
      qrSvg +
      '<span class="mono small muted">boxhome://caja/' + box.id_caja + '</span>' +
      '</div>' +
      '</section>' +
      '<div class="section-bar">' +
      '<h2 class="section-title">Contenido de la caja (' + items.length + ' ítems · ' + Data.countActiveUnitsInCaja(box.id_caja) + ' unid.)</h2>' +
      '</div>' +
      (items.length
        ? '<div class="item-list">' + itemsHtml + '</div>'
        : '<div class="card"><p class="muted">Esta caja todavía no tiene artículos cargados. Usá "+ Agregar Objeto" para cargar uno directo o desde el catálogo.</p></div>')
    );
  }

  function viewSearch() {
    var q = ui.searchQuery || '';
    var res = Data.searchFTS5(q);
    var total = res.almacenes.length + res.cajas.length + res.productos.length;

    var chips = ['luces', '#14', 'hdmi', 'taladro', 'galpon', 'navidad']
      .map(function (term) {
        return '<button type="button" class="filter-chip" data-action="search-chip" data-q="' + esc(term) + '">' + esc(term) + '</button>';
      })
      .join('');

    var bodyHtml = '';
    if (!q.trim()) {
      bodyHtml =
        '<div class="card">' +
        '<h3 style="margin:0 0 6px">Índice instantáneo FTS5</h3>' +
        '<p class="muted" style="margin:0">Escribí cualquier palabra (ej. <code>"luces"</code>, <code>"arbol"</code> sin tilde o <code>"#14"</code>). ' +
        'Solo se indexan registros activos (<code>fecha_baja IS NULL</code>) con tokenizador <code>unicode61 remove_diacritics 2</code>.</p>' +
        '</div>';
    } else if (total === 0) {
      bodyHtml = '<div class="card"><p class="muted">Sin coincidencias activas para <strong>"' + esc(q) + '"</strong>.</p></div>';
    } else {
      if (res.productos.length) {
        bodyHtml += '<h3 class="section-title" style="margin:14px 0 8px">Objetos en cajas (' + res.productos.length + ')</h3>';
        bodyHtml += res.productos
          .map(function (row) {
            return (
              '<div class="search-result-row">' +
              '<div>' +
              '<div style="display:flex;align-items:center;gap:8px;flex-wrap:wrap">' +
              '<strong>' + esc(row.item.nombre) + '</strong>' +
              '<span class="pill pill--id">' + row.item.contiene + ' unid.</span>' +
              '</div>' +
              '<div class="small muted" style="margin-top:3px">' +
              esc(row.almacen ? row.almacen.ubicacion : '') +
              ' → <strong>Caja #' + row.box.id_caja + ' · ' + esc(row.box.nombre) + '</strong></div>' +
              (row.item.descripcion ? '<div class="small muted">' + esc(row.item.descripcion) + '</div>' : '') +
              '</div>' +
              '<button type="button" class="btn btn--dark btn--sm" data-action="open-caja" data-id="' + row.box.id_caja + '">Abrir caja →</button>' +
              '</div>'
            );
          })
          .join('');
      }
      if (res.cajas.length) {
        bodyHtml += '<h3 class="section-title" style="margin:14px 0 8px">Cajas (' + res.cajas.length + ')</h3>';
        bodyHtml += res.cajas
          .map(function (box) {
            var alm = Data.getAlmacenById(box.id_almacen);
            return (
              '<div class="search-result-row">' +
              '<div>' +
              '<span class="pill pill--id">#' + box.id_caja + '</span> ' +
              '<strong>' + esc(box.nombre) + '</strong>' +
              '<div class="small muted" style="margin-top:3px">📍 ' + esc(alm ? alm.ubicacion : '') + ' · ' + Data.countActiveUnitsInCaja(box.id_caja) + ' unid.</div>' +
              '</div>' +
              '<button type="button" class="btn btn--dark btn--sm" data-action="open-caja" data-id="' + box.id_caja + '">Abrir ficha →</button>' +
              '</div>'
            );
          })
          .join('');
      }
      if (res.almacenes.length) {
        bodyHtml += '<h3 class="section-title" style="margin:14px 0 8px">Almacenes (' + res.almacenes.length + ')</h3>';
        bodyHtml += res.almacenes
          .map(function (alm) {
            return (
              '<div class="search-result-row">' +
              '<div><strong>' + esc(alm.ubicacion) + '</strong><div class="small muted">' + esc(alm.descripcion) + '</div></div>' +
              '<button type="button" class="btn btn--dark btn--sm" data-action="open-almacen" data-id="' + alm.id_almacen + '">Ver cajas →</button>' +
              '</div>'
            );
          })
          .join('');
      }
    }

    return (
      '<div class="search-hero">' +
      iconSearch() +
      '<input type="text" id="global-search-input" value="' +
      esc(q) +
      '" placeholder="Buscar en almacenes, cajas (#14) o productos..." aria-label="Buscador global FTS5">' +
      (q ? '<button type="button" class="btn btn--outline btn--sm" data-action="clear-search">Limpiar</button>' : '') +
      '</div>' +
      '<div class="chip-row">' +
      '<span class="small muted" style="align-self:center">Sugerencias:</span>' +
      chips +
      '</div>' +
      '<div id="search-results-mount">' +
      bodyHtml +
      '</div>'
    );
  }

  function viewQrScanner() {
    var qr14 = QR.toSvg('boxhome://caja/14', { margin: 2, color: '#FFFFFF', bg: '#0F172A' });
    return (
      '<div class="scanner-layout">' +
      '<section class="viewfinder">' +
      '<div class="reticle">' +
      '<div style="width:120px;height:120px;opacity:0.9">' + qr14 + '</div>' +
      '<div class="scan-laser"></div>' +
      '</div>' +
      '<div style="text-align:center">' +
      '<strong>Simulador de Cámara QR (RF-06 / RF-08)</strong>' +
      '<div class="small" style="color:#CBD5E1;margin-top:4px">En Android/Desktop abrirá la cámara o recibirá el deep link del sistema.</div>' +
      '</div>' +
      '<div style="display:flex;flex-wrap:wrap;gap:8px;justify-content:center">' +
      '<button type="button" class="btn btn--primary btn--sm" data-action="sim-deeplink" data-uri="boxhome://caja/14">Simular QR Caja #14 (Activa)</button>' +
      '<button type="button" class="btn btn--outline btn--sm" style="background:#1E293B;color:#fff;border-color:#475569" data-action="sim-deeplink" data-uri="boxhome://caja/9">Simular QR Caja #9 (Papelera)</button>' +
      '<button type="button" class="btn btn--outline btn--sm" style="background:#1E293B;color:#fff;border-color:#475569" data-action="sim-deeplink" data-uri="boxhome://conectar?folder=1aBcHogarCompartido2026">Simular QR Invitación Drive</button>' +
      '</div>' +
      '</section>' +
      '<section class="card">' +
      '<h3 style="margin:0 0 8px">Acceso manual por #ID, nombre o Deep Link</h3>' +
      '<p class="muted small" style="margin:0 0 14px">Si la etiqueta está sucia o usás una PC sin cámara, ingresá el número <code>#14</code>, parte del nombre o una URI <code>boxhome://...</code>.</p>' +
      '<form data-form="manual-qr">' +
      '<div class="field">' +
      '<label for="manual-qr-input">Identificador o URI</label>' +
      '<input type="text" id="manual-qr-input" placeholder="Ej: 14, #14, Cosas de Navidad o boxhome://caja/14" required>' +
      '</div>' +
      '<button type="submit" class="btn btn--dark" style="width:100%">Abrir directamente →</button>' +
      '</form>' +
      '<hr style="border:none;border-top:1px solid var(--slate-200);margin:16px 0">' +
      '<div class="small muted"><strong>Deep Links oficiales soportados:</strong><br>' +
      '<code>boxhome://caja/&lt;id_caja&gt;</code><br>' +
      '<code>boxhome://conectar?folder=&lt;id_carpeta_drive&gt;</code></div>' +
      '</section>' +
      '</div>'
    );
  }

  function renderPdfSheetInner() {
    var selectedBoxes = ui.pdf.selectedBoxIds
      .map(function (id) { return Data.getCajaById(id); })
      .filter(function (b) { return b && b.fecha_baja === null; });

    var gridClass =
      ui.pdf.template === '3x7'
        ? 'pdf-grid pdf-grid--3x7'
        : ui.pdf.template === '1x1'
          ? 'pdf-grid pdf-grid--1x1'
          : 'pdf-grid pdf-grid--2x4';

    var labelsHtml = selectedBoxes
      .map(function (box) {
        var alm = Data.getAlmacenById(box.id_almacen);
        var uri = 'boxhome://caja/' + box.id_caja;
        var qr = QR.toSvg(uri, { margin: 1 });
        return (
          '<div class="pdf-label' +
          (ui.pdf.showCutLines ? ' with-cut' : '') +
          '">' +
          '<div class="pdf-label__qr">' +
          qr +
          '</div>' +
          '<div class="pdf-label__body">' +
          '<span class="pdf-label__id">#' +
          box.id_caja +
          '</span>' +
          '<div class="pdf-label__name">' +
          esc(box.nombre) +
          '</div>' +
          (ui.pdf.showLocation && alm ? '<div class="pdf-label__loc">📍 ' + esc(alm.ubicacion) + '</div>' : '') +
          (ui.pdf.showUri ? '<div class="pdf-label__uri">' + esc(uri) + '</div>' : '') +
          '</div>' +
          '</div>'
        );
      })
      .join('');

    var paperName = ui.pdf.paper === 'letter' ? 'Carta (Letter · 215.9 × 279.4 mm)' : 'A4 (210 × 297 mm)';
    var tplName =
      ui.pdf.template === '3x7' ? 'Grilla 3 × 7 (compacta)' : ui.pdf.template === '1x1' ? 'Etiqueta Grande Individual' : 'Grilla 2 × 4 (estándar)';

    return (
      '<div class="paper-sheet' +
      (ui.pdf.paper === 'letter' ? ' is-letter' : '') +
      '">' +
      '<div class="paper-sheet__meta">' +
      '<span><strong>BoxHome</strong> · Etiquetas PDF</span>' +
      '<span>' +
      esc(paperName) +
      ' · ' +
      esc(tplName) +
      '</span>' +
      '</div>' +
      (selectedBoxes.length
        ? '<div class="' + gridClass + '">' + labelsHtml + '</div>'
        : '<div class="muted" style="padding:40px;text-align:center">Seleccioná al menos una caja activa para generar la vista previa PDF.</div>') +
      '</div>'
    );
  }

  function syncPrintSheet() {
    var root = document.getElementById('print-sheet-root');
    if (root) {
      root.innerHTML = renderPdfSheetInner();
    }
  }

  function viewPdfLabels() {
    var activeBoxes = Data.getActiveCajas();
    var boxChecks = activeBoxes
      .map(function (b) {
        var checked = ui.pdf.selectedBoxIds.indexOf(b.id_caja) !== -1;
        return (
          '<label class="checkbox-row">' +
          '<input type="checkbox" data-pdf-box="' + b.id_caja + '"' + (checked ? ' checked' : '') + '>' +
          '<span><strong class="mono">#' + b.id_caja + '</strong> ' + esc(b.nombre) + '</span>' +
          '</label>'
        );
      })
      .join('');

    return (
      '<div class="pdf-workspace">' +
      '<aside class="card pdf-controls">' +
      '<h3 style="margin:0">Configuración PDF (RF-05)</h3>' +
      '<div class="field">' +
      '<label for="pdf-paper-select">Tamaño de hoja</label>' +
      '<select id="pdf-paper-select">' +
      '<option value="a4"' + (ui.pdf.paper === 'a4' ? ' selected' : '') + '>A4 (210 × 297 mm)</option>' +
      '<option value="letter"' + (ui.pdf.paper === 'letter' ? ' selected' : '') + '>Carta / Letter (215.9 × 279.4 mm)</option>' +
      '</select>' +
      '</div>' +
      '<div class="field">' +
      '<label for="pdf-tpl-select">Plantilla de etiqueta</label>' +
      '<select id="pdf-tpl-select">' +
      '<option value="2x4"' + (ui.pdf.template === '2x4' ? ' selected' : '') + '>Plancha en Grilla 2 × 4 (8 por hoja)</option>' +
      '<option value="3x7"' + (ui.pdf.template === '3x7' ? ' selected' : '') + '>Plancha en Grilla 3 × 7 (21 por hoja)</option>' +
      '<option value="1x1"' + (ui.pdf.template === '1x1' ? ' selected' : '') + '>Etiqueta Grande Individual (1–2 por hoja)</option>' +
      '</select>' +
      '</div>' +
      '<div>' +
      '<div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:6px">' +
      '<strong class="small">Cajas a incluir</strong>' +
      '<button type="button" class="btn btn--outline btn--sm" data-action="pdf-select-all">Todas</button>' +
      '</div>' +
      boxChecks +
      '</div>' +
      '<div>' +
      '<strong class="small" style="display:block;margin-bottom:6px">Opciones de etiqueta</strong>' +
      '<label class="checkbox-row"><input type="checkbox" id="pdf-opt-loc"' + (ui.pdf.showLocation ? ' checked' : '') + '> Mostrar ubicación opcional</label>' +
      '<label class="checkbox-row"><input type="checkbox" id="pdf-opt-cut"' + (ui.pdf.showCutLines ? ' checked' : '') + '> Líneas guía de corte</label>' +
      '<label class="checkbox-row"><input type="checkbox" id="pdf-opt-uri"' + (ui.pdf.showUri ? ' checked' : '') + '> Mostrar URI boxhome://caja/&lt;id&gt;</label>' +
      '</div>' +
      '<button type="button" class="btn btn--primary" data-action="print-pdf">Imprimir / Guardar PDF</button>' +
      '</aside>' +
      '<section class="paper-stage">' +
      renderPdfSheetInner() +
      '</section>' +
      '</div>'
    );
  }

  function viewTrash() {
    var archived = Data.getArchivedEntities();
    var allRows = [];

    archived.almacenes.forEach(function (a) {
      allRows.push({
        kind: 'almacen',
        id: a.id_almacen,
        title: 'Almacén #' + a.id_almacen + ' · ' + a.ubicacion,
        context: a.descripcion || 'Espacio físico archivado',
        fecha_baja: a.fecha_baja,
        photoCount: a.fotos.length
      });
    });
    archived.cajas.forEach(function (c) {
      var alm = Data.getAlmacenById(c.id_almacen);
      allRows.push({
        kind: 'caja',
        id: c.id_caja,
        title: 'Caja #' + c.id_caja + ' · ' + c.nombre,
        context: 'Almacén: ' + (alm ? alm.ubicacion : '—'),
        fecha_baja: c.fecha_baja,
        photoCount: c.fotos.length
      });
    });
    archived.productos.forEach(function (p) {
      var box = Data.getCajaById(p.id_caja);
      allRows.push({
        kind: 'producto',
        id: p.id_producto_x_caja,
        title: p.nombre + ' (' + p.contiene + ' unid.)',
        context: box ? 'Dentro de Caja #' + box.id_caja + ' · ' + box.nombre : 'Caja eliminada',
        fecha_baja: p.fecha_baja,
        photoCount: p.fotos.length
      });
    });

    var filtered = allRows.filter(function (r) {
      return ui.trashFilter === 'all' ? true : r.kind === ui.trashFilter;
    });

    var filters = [
      { id: 'all', label: 'Todos (' + allRows.length + ')' },
      { id: 'almacen', label: 'Almacenes (' + archived.almacenes.length + ')' },
      { id: 'caja', label: 'Cajas (' + archived.cajas.length + ')' },
      { id: 'producto', label: 'Productos (' + archived.productos.length + ')' }
    ]
      .map(function (f) {
        return (
          '<button type="button" class="filter-chip' +
          (ui.trashFilter === f.id ? ' is-active' : '') +
          '" data-action="trash-filter" data-filter="' +
          f.id +
          '">' +
          esc(f.label) +
          '</button>'
        );
      })
      .join('');

    var rowsHtml = filtered
      .map(function (r) {
        var kindPill =
          r.kind === 'almacen'
            ? '<span class="pill pill--slate">Almacén</span>'
            : r.kind === 'caja'
              ? '<span class="pill pill--id">Caja</span>'
              : '<span class="pill pill--sky">Producto</span>';
        return (
          '<div class="item-row">' +
          '<div class="item-row__info">' +
          '<div class="item-row__top">' +
          kindPill +
          '<strong>' + esc(r.title) + '</strong>' +
          (r.photoCount ? '<span class="pill pill--danger">📷 ' + r.photoCount + ' .jpg en Drive</span>' : '') +
          '</div>' +
          '<div class="small muted" style="margin-top:4px">' + esc(r.context) + ' · Baja: <span class="mono">' + esc(formatShortDate(r.fecha_baja)) + '</span></div>' +
          '</div>' +
          '<div class="item-row__controls">' +
          '<button type="button" class="btn btn--emerald btn--sm" data-action="restore-entity" data-kind="' + r.kind + '" data-id="' + r.id + '">Restaurar</button>' +
          '<button type="button" class="btn btn--danger-outline btn--sm" data-action="confirm-purge" data-kind="' + r.kind + '" data-id="' + r.id + '" data-title="' + esc(r.title) + '" data-photos="' + r.photoCount + '">Eliminar definitivo</button>' +
          '</div>' +
          '</div>'
        );
      })
      .join('');

    return (
      '<div class="card" style="margin-bottom:16px">' +
      '<h3 style="margin:0 0 6px">Borrado lógico y purga física sincronizada (RF-09)</h3>' +
      '<p class="muted small" style="margin:0">Los elementos aquí listados tienen <code>fecha_baja IS NOT NULL</code> y permanecen ocultos del buscador <code>FTS5</code>. ' +
      'Restaurar devuelve <code>fecha_baja = NULL</code>; eliminar definitivamente borra la fila SQLite y elimina los <code>.jpg</code> asociados en Google Drive.</p>' +
      '</div>' +
      '<div class="chip-row">' + filters + '</div>' +
      (filtered.length
        ? '<div class="item-list">' + rowsHtml + '</div>'
        : '<div class="card"><p class="muted">No hay elementos archivados en esta categoría.</p></div>')
    );
  }

  function viewSettings() {
    var st = Data.getState();
    var shareUri = 'boxhome://conectar?folder=' + st.drive.folderId;
    var shareQr = QR.toSvg(shareUri, { margin: 2 });

    return (
      '<div class="settings-grid">' +
      '<section class="card">' +
      '<div style="display:flex;justify-content:space-between;align-items:center;gap:8px;margin-bottom:10px">' +
      '<h3 style="margin:0">Compartir Inventario (RF-08)</h3>' +
      '<span class="pill pill--emerald">Sin cuentas propias</span>' +
      '</div>' +
      '<p class="muted small">Cualquier miembro del hogar escanea este QR o abre el enlace para vincular su dispositivo a la carpeta compartida en Google Drive.</p>' +
      '<div style="display:flex;gap:16px;align-items:center;flex-wrap:wrap;margin:14px 0">' +
      '<div class="share-qr-box">' + shareQr + '</div>' +
      '<div style="flex:1;min-width:190px">' +
      '<div class="small muted">Enlace compartible:</div>' +
      '<div class="mono small" style="background:var(--slate-100);padding:8px 10px;border-radius:8px;margin:6px 0 10px;word-break:break-all">' +
      esc(shareUri) +
      '</div>' +
      '<button type="button" class="btn btn--primary btn--sm" data-action="copy-share" data-uri="' + esc(shareUri) + '">Copiar enlace</button>' +
      '</div>' +
      '</div>' +
      '</section>' +
      '<section class="card">' +
      '<h3 style="margin:0 0 10px">Carpeta en Google Drive y Picker</h3>' +
      '<div class="small" style="display:flex;flex-direction:column;gap:6px;margin-bottom:14px">' +
      '<div><strong>Carpeta:</strong> ' + esc(st.drive.folderName) + '</div>' +
      '<div><strong>ID Carpeta:</strong> <code class="mono">' + esc(st.drive.folderId) + '</code></div>' +
      '<div><strong>Cuenta OAuth:</strong> ' + esc(st.drive.accountEmail) + '</div>' +
      '<div><strong>Permiso:</strong> <span class="pill pill--sky">' + esc(st.drive.scope) + '</span></div>' +
      '</div>' +
      '<button type="button" class="btn btn--outline btn--sm" data-action="open-picker-sim">Elegir otra carpeta (Google Picker)</button>' +
      '</section>' +
      '<section class="card">' +
      '<h3 style="margin:0 0 10px">Sincronización, Lock y Esquema</h3>' +
      '<div class="small" style="display:flex;flex-direction:column;gap:7px">' +
      '<div><strong>Archivo .lock único:</strong> <code class="mono">' + esc(st.drive.lockFileId) + '</code></div>' +
      '<div><strong>ETag actual:</strong> <code class="mono">' + esc(st.drive.etag) + '</code> (TTL 60s)</div>' +
      '<div><strong>PRAGMA user_version:</strong> <code class="mono">' + st.remoteUserVersion + '</code> (Soportado: v' + st.appSupportedVersion + ')</div>' +
      '<div><strong>PRAGMA foreign_keys:</strong> <span class="pill pill--emerald">ON</span></div>' +
      '<div><strong>Última sync:</strong> <span class="mono">' + esc(formatShortDate(st.drive.lastSyncAt)) + '</span></div>' +
      '</div>' +
      '</section>' +
      '<section class="card" style="background:var(--slate-50)">' +
      '<div style="display:flex;justify-content:space-between;align-items:center;gap:8px;margin-bottom:8px">' +
      '<h3 style="margin:0">Asistente IA · Lenguaje Natural</h3>' +
      '<span class="pill pill--slate">Planificado Fase 6</span>' +
      '</div>' +
      '<p class="muted small">Permitirá preguntar <em>"¿Dónde están las luces de navidad?"</em> usando tu propia clave gratuita de Gemini API (BYOK), ' +
      'guardada únicamente en <code>flutter_secure_storage</code> (nunca dentro de <code>inventario.db</code>).</p>' +
      '<div class="field" style="margin-bottom:6px">' +
      '<label>Gemini API Key (BYOK — Deshabilitado en prototipo)</label>' +
      '<input type="text" disabled value="AIzaSy•••••••••••••• (disponible en Fase 6)">' +
      '</div>' +
      '</section>' +
      '</div>'
    );
  }

  function renderSyncDrawer() {
    var drawer = document.getElementById('synclog-drawer');
    drawer.classList.toggle('hidden', !ui.syncDrawerOpen);
    if (!ui.syncDrawerOpen) return;

    var st = Data.getState();
    document.getElementById('synclog-meta').innerHTML =
      '<div><strong>Archivo DB:</strong> <code class="mono">inventario.db</code> · <code>user_version=' +
      st.remoteUserVersion +
      '</code></div>' +
      '<div><strong>Lock único:</strong> <code class="mono">' +
      esc(st.drive.lockFileId) +
      '</code> · ETag <code class="mono">' +
      esc(st.drive.etag) +
      '</code></div>';

    document.getElementById('synclog-list').innerHTML = st.syncLog
      .map(function (entry) {
        return (
          '<li class="synclog-item">' +
          '<div class="synclog-item__top"><span>' +
          esc(entry.op) +
          '</span><span>' +
          esc(entry.ts.slice(11, 19)) +
          '</span></div>' +
          '<div>' +
          esc(entry.detail) +
          '</div>' +
          '</li>'
        );
      })
      .join('');
  }

  /* ================= MODALES ================= */

  function openModal(html) {
    document.getElementById('modal-card').innerHTML = html;
    document.getElementById('modal-root').classList.remove('hidden');
  }

  function closeModal() {
    document.getElementById('modal-root').classList.add('hidden');
    document.getElementById('modal-card').innerHTML = '';
  }

  function openAlmacenModal(idAlmacen) {
    var alm = idAlmacen ? Data.getAlmacenById(idAlmacen) : null;
    openModal(
      '<div class="modal-head"><h3>' +
        (alm ? 'Editar Almacén #' + alm.id_almacen : 'Nuevo Almacén') +
        '</h3><button type="button" class="icon-btn" data-action="close-modal">✕</button></div>' +
        '<form data-form="save-almacen" data-id="' + (alm ? alm.id_almacen : '') + '">' +
        '<div class="field"><label>Ubicación *</label><input type="text" name="ubicacion" required value="' + esc(alm ? alm.ubicacion : '') + '" placeholder="Ej: Galpón - Piso de arriba"></div>' +
        '<div class="field"><label>Descripción</label><textarea name="descripcion" rows="2" placeholder="Estantería o referencia visual...">' + esc(alm ? alm.descripcion : '') + '</textarea></div>' +
        (!alm
          ? '<label class="checkbox-row"><input type="checkbox" name="addPhoto"> Adjuntar foto comprimida (≤1600 px · JPEG 80% → /fotos/)</label>'
          : '') +
        '<div class="modal-foot">' +
        '<button type="button" class="btn btn--outline" data-action="close-modal">Cancelar</button>' +
        '<button type="submit" class="btn btn--primary">Guardar en Drive</button>' +
        '</div></form>'
    );
  }

  function openCajaModal(idCaja, defaultAlmacenId) {
    var box = idCaja ? Data.getCajaById(idCaja) : null;
    var activeAlms = Data.getActiveAlmacenes();
    var targetAlm = box ? box.id_almacen : defaultAlmacenId || (activeAlms[0] && activeAlms[0].id_almacen);
    var almOpts = activeAlms
      .map(function (a) {
        return '<option value="' + a.id_almacen + '"' + (Number(targetAlm) === a.id_almacen ? ' selected' : '') + '>' + esc(a.ubicacion) + '</option>';
      })
      .join('');

    openModal(
      '<div class="modal-head"><h3>' +
        (box ? 'Editar / Reubicar Caja #' + box.id_caja : 'Nueva Caja Física') +
        '</h3><button type="button" class="icon-btn" data-action="close-modal">✕</button></div>' +
        '<form data-form="save-caja" data-id="' + (box ? box.id_caja : '') + '">' +
        '<div class="field"><label>Almacén contenedor *</label><select name="id_almacen" required>' + almOpts + '</select></div>' +
        '<div class="field"><label>Nombre corto de la caja *</label><input type="text" name="nombre" required value="' + esc(box ? box.nombre : '') + '" placeholder="Ej: Cosas de Navidad"></div>' +
        '<div class="field"><label>Descripción</label><textarea name="descripcion" rows="2" placeholder="Color, tapa, tamaño...">' + esc(box ? box.descripcion : '') + '</textarea></div>' +
        (!box
          ? '<label class="checkbox-row"><input type="checkbox" name="addPhoto"> Adjuntar foto de la caja (≤1600 px · JPEG 80%)</label>'
          : '') +
        '<div class="modal-foot">' +
        '<button type="button" class="btn btn--outline" data-action="close-modal">Cancelar</button>' +
        '<button type="submit" class="btn btn--primary">Guardar con .lock</button>' +
        '</div></form>'
    );
  }

  function openItemModal(idCaja, idItem) {
    var it = idItem ? Data.getItemById(idItem) : null;
    var st = Data.getState();
    var catalogOpts = ['<option value="">— Carga directa sin catálogo (id_producto = NULL) —</option>']
      .concat(
        st.tbl_producto.map(function (p) {
          var sel = it && it.id_producto === p.id_producto ? ' selected' : '';
          return '<option value="' + p.id_producto + '"' + sel + '>Catálogo #' + p.id_producto + ': ' + esc(p.nombre) + '</option>';
        })
      )
      .join('');

    openModal(
      '<div class="modal-head"><h3>' +
        (it ? 'Editar Artículo' : 'Agregar Objeto a Caja #' + idCaja) +
        '</h3><button type="button" class="icon-btn" data-action="close-modal">✕</button></div>' +
        '<form data-form="save-item" data-caja="' + idCaja + '" data-id="' + (it ? it.id_producto_x_caja : '') + '">' +
        '<div class="field"><label>Catálogo reutilizable (opcional)</label><select name="id_producto" id="item-catalog-select">' + catalogOpts + '</select></div>' +
        '<div class="field"><label>Nombre visible del objeto *</label><input type="text" name="nombre" id="item-name-input" required value="' + esc(it ? it.nombre : '') + '" placeholder="Ej: Árbol de Navidad"></div>' +
        '<div class="field"><label>Cantidad (contiene) *</label><input type="number" name="contiene" min="0" required value="' + (it ? it.contiene : 1) + '"></div>' +
        '<div class="field"><label>Descripción / Notas en esta caja</label><textarea name="descripcion" rows="2" placeholder="Medidas, estado, detalles...">' + esc(it ? it.descripcion : '') + '</textarea></div>' +
        (!it
          ? '<label class="checkbox-row"><input type="checkbox" name="saveToCatalog"> También guardar en catálogo reutilizable (<code>tbl_producto</code>)</label>' +
            '<label class="checkbox-row"><input type="checkbox" name="addPhoto"> Subir foto comprimida (≤1600 px · JPEG 80% → /fotos/)</label>'
          : '') +
        '<div class="modal-foot">' +
        '<button type="button" class="btn btn--outline" data-action="close-modal">Cancelar</button>' +
        '<button type="submit" class="btn btn--primary">Guardar en SQLite</button>' +
        '</div></form>'
    );
  }

  function openMoveItemModal(idItem) {
    var it = Data.getItemById(idItem);
    if (!it) return;
    var otherBoxes = Data.getActiveCajas().filter(function (c) { return c.id_caja !== it.id_caja; });
    if (!otherBoxes.length) {
      showToast('Creá otra caja activa primero para poder mover unidades.', 'error');
      return;
    }
    var opts = otherBoxes
      .map(function (b) {
        var alm = Data.getAlmacenById(b.id_almacen);
        return '<option value="' + b.id_caja + '">Caja #' + b.id_caja + ' · ' + esc(b.nombre) + ' (' + esc(alm ? alm.ubicacion : '') + ')</option>';
      })
      .join('');

    openModal(
      '<div class="modal-head"><h3>Mover unidades entre cajas (RF-04)</h3><button type="button" class="icon-btn" data-action="close-modal">✕</button></div>' +
        '<p class="muted small" style="margin-top:0">Transferencia atómica dentro de una misma transacción SQLite bajo bloqueo <code>If-Match</code>.</p>' +
        '<form data-form="move-item" data-id="' + it.id_producto_x_caja + '">' +
        '<div class="field"><label>Artículo</label><input type="text" disabled value="' + esc(it.nombre) + ' (actual: ' + it.contiene + ' unid.)"></div>' +
        '<div class="field"><label>Caja destino *</label><select name="target_caja" required>' + opts + '</select></div>' +
        '<div class="field"><label>Cantidad a mover (1–' + it.contiene + ') *</label><input type="number" name="qty" min="1" max="' + it.contiene + '" value="' + it.contiene + '" required></div>' +
        '<div class="modal-foot">' +
        '<button type="button" class="btn btn--outline" data-action="close-modal">Cancelar</button>' +
        '<button type="submit" class="btn btn--primary">Confirmar transferencia</button>' +
        '</div></form>'
    );
  }

  function openPhotoModal(fileId) {
    var res = Data.downloadPhotoOnDemand(fileId);
    if (!res.ok) {
      showToast(res.message, 'error');
      return;
    }
    var ph = res.photo;
    renderChrome();
    renderSyncDrawer();

    openModal(
      '<div class="modal-head"><h3>Foto bajo demanda · Google Drive</h3><button type="button" class="icon-btn" data-action="close-modal">✕</button></div>' +
        '<div style="border-radius:14px;overflow:hidden;border:1px solid var(--slate-200);margin-bottom:12px">' +
        buildPhotoSceneSvg(ph.scene, ph.caption) +
        '</div>' +
        '<div class="small" style="display:flex;flex-direction:column;gap:4px">' +
        '<div><strong>Descripción:</strong> ' + esc(ph.caption) + '</div>' +
        '<div><strong>Archivo en /fotos/:</strong> <code class="mono">' + esc(ph.filename) + '</code> (<code>fileId=' + esc(ph.fileId) + '</code>)</div>' +
        '<div><strong>Optimización:</strong> <span class="pill pill--emerald">' + esc(ph.dimensions) + ' · ' + ph.sizeKb + ' KB · En caché local</span></div>' +
        '</div>' +
        '<div class="modal-foot"><button type="button" class="btn btn--dark" data-action="close-modal">Cerrar</button></div>'
    );
  }

  function buildPhotoSceneSvg(scene, title) {
    var accent = scene === 'christmas_box' ? '#DC2626' : scene === 'lights' ? '#F59E0B' : scene === 'tools' ? '#0284C7' : scene === 'archived_item' ? '#64748B' : '#059669';
    return (
      '<svg viewBox="0 0 640 340" style="display:block;width:100%;height:auto;background:#F1F5F9">' +
      '<rect width="640" height="340" fill="#F8FAFC"/>' +
      '<rect x="0" y="250" width="640" height="90" fill="#E2E8F0"/>' +
      '<rect x="170" y="95" width="300" height="175" rx="18" fill="#1E293B"/>' +
      '<rect x="156" y="78" width="328" height="38" rx="12" fill="' + accent + '"/>' +
      '<rect x="245" y="145" width="150" height="72" rx="10" fill="#FFFFFF"/>' +
      '<rect x="260" y="160" width="42" height="42" rx="6" fill="#0F172A"/>' +
      '<rect x="314" y="164" width="64" height="12" rx="6" fill="#D97706"/>' +
      '<rect x="314" y="185" width="52" height="10" rx="5" fill="#94A3B8"/>' +
      '<text x="320" y="308" text-anchor="middle" font-family="Fira Sans, sans-serif" font-size="18" font-weight="700" fill="#334155">' +
      esc(title) +
      '</text>' +
      '</svg>'
    );
  }

  function openPurgeConfirmModal(kind, id, title, photoCount) {
    openModal(
      '<div class="modal-head"><h3>Eliminar definitivamente</h3><button type="button" class="icon-btn" data-action="close-modal">✕</button></div>' +
        '<p style="margin-top:0">¿Confirmás eliminar definitivamente <strong>' + esc(title) + '</strong>?</p>' +
        '<div class="archived-banner" style="margin-bottom:0">' +
        '<div class="small">Esta acción no se puede deshacer: borrará el registro en <code>inventario.db</code>' +
        (Number(photoCount) > 0 ? ' y eliminará <strong>' + photoCount + ' archivo(s) .jpg</strong> en <code>/fotos/</code> de Google Drive.' : '.') +
        '</div></div>' +
        '<div class="modal-foot">' +
        '<button type="button" class="btn btn--outline" data-action="close-modal">Cancelar</button>' +
        '<button type="button" class="btn btn--danger" data-action="execute-purge" data-kind="' + esc(kind) + '" data-id="' + esc(id) + '">Sí, purgar definitivamente</button>' +
        '</div>'
    );
  }

  function openDeepLinkConnectModal(folderId) {
    openModal(
      '<div class="modal-head"><h3>Vincular carpeta compartida (RF-08)</h3><button type="button" class="icon-btn" data-action="close-modal">✕</button></div>' +
        '<p class="muted small" style="margin-top:0">Se detectó el enlace compartible <code>boxhome://conectar?folder=' + esc(folderId) + '</code>.</p>' +
        '<p class="small">Al aceptar, este dispositivo autoriza el scope <code>drive.file</code> y queda sincronizado con la carpeta del hogar sin crear cuentas nuevas.</p>' +
        '<div class="modal-foot">' +
        '<button type="button" class="btn btn--outline" data-action="close-modal">Cancelar</button>' +
        '<button type="button" class="btn btn--primary" data-action="confirm-link-folder" data-folder="' + esc(folderId) + '">Conectar dispositivo</button>' +
        '</div>'
    );
  }

  function handleDeepLink(uri) {
    var parsed = Data.resolveDeepLink(uri);
    if (!parsed) {
      showToast('URI no reconocida. Usá boxhome://caja/<id> o boxhome://conectar?folder=<id>', 'error');
      return;
    }
    if (parsed.type === 'caja') {
      var box = Data.getCajaById(parsed.id_caja);
      if (!box) {
        showToast('No existe la Caja #' + parsed.id_caja + ' en inventario.db', 'error');
        return;
      }
      navigate('caja_detail', { id_caja: box.id_caja });
      showToast(
        box.fecha_baja ? 'Caja #' + box.id_caja + ' encontrada en Papelera.' : 'Abierta Caja #' + box.id_caja + ' · ' + box.nombre,
        box.fecha_baja ? 'error' : 'ok'
      );
    } else if (parsed.type === 'conectar') {
      openDeepLinkConnectModal(parsed.folderId);
    }
  }

  /* ================= EVENT DELEGATION ================= */

  document.addEventListener('click', function (ev) {
    var navBtn = ev.target.closest('[data-nav]');
    if (navBtn) {
      navigate(navBtn.getAttribute('data-nav'));
      return;
    }

    var actionBtn = ev.target.closest('[data-action]');
    if (!actionBtn) return;
    var act = actionBtn.getAttribute('data-action');

    if (act === 'close-modal') return closeModal();

    if (act === 'open-almacen') return navigate('almacen_detail', { id_almacen: actionBtn.getAttribute('data-id') });
    if (act === 'open-caja') return navigate('caja_detail', { id_caja: actionBtn.getAttribute('data-id') });

    if (act === 'new-almacen') return openAlmacenModal(null);
    if (act === 'edit-almacen') return openAlmacenModal(actionBtn.getAttribute('data-id'));
    if (act === 'archive-almacen') {
      if (handleWriteResult(Data.archiveAlmacen(actionBtn.getAttribute('data-id')), 'Almacén enviado a papelera.')) {
        navigate('almacenes');
      }
      return;
    }

    if (act === 'new-caja') return openCajaModal(null, actionBtn.getAttribute('data-almacen'));
    if (act === 'edit-caja') return openCajaModal(actionBtn.getAttribute('data-id'));
    if (act === 'archive-caja') {
      if (handleWriteResult(Data.archiveCaja(actionBtn.getAttribute('data-id')), 'Caja enviada a Archivados / Papelera.')) {
        navigate('almacen_detail', { id_almacen: ui.selectedAlmacenId });
      }
      return;
    }
    if (act === 'restore-caja') {
      if (handleWriteResult(Data.restoreCaja(actionBtn.getAttribute('data-id')), 'Caja restaurada y reindexada en FTS5.')) {
        render();
      }
      return;
    }

    if (act === 'add-item') return openItemModal(actionBtn.getAttribute('data-caja'), null);
    if (act === 'edit-item') {
      var item = Data.getItemById(actionBtn.getAttribute('data-id'));
      if (item) openItemModal(item.id_caja, item.id_producto_x_caja);
      return;
    }
    if (act === 'move-item') return openMoveItemModal(actionBtn.getAttribute('data-id'));
    if (act === 'qty-inc') {
      if (handleWriteResult(Data.adjustItemQty(actionBtn.getAttribute('data-id'), 1), 'Stock actualizado y sincronizado en Drive.')) render();
      return;
    }
    if (act === 'qty-dec') {
      if (handleWriteResult(Data.adjustItemQty(actionBtn.getAttribute('data-id'), -1), 'Stock actualizado y sincronizado en Drive.')) render();
      return;
    }
    if (act === 'archive-item') {
      if (handleWriteResult(Data.archiveItem(actionBtn.getAttribute('data-id')), 'Artículo enviado a papelera.')) render();
      return;
    }

    if (act === 'view-photo') return openPhotoModal(actionBtn.getAttribute('data-fid'));

    if (act === 'search-chip') {
      ui.searchQuery = actionBtn.getAttribute('data-q');
      renderMain();
      var inp = document.getElementById('global-search-input');
      if (inp) inp.focus();
      return;
    }
    if (act === 'clear-search') {
      ui.searchQuery = '';
      renderMain();
      return;
    }

    if (act === 'sim-deeplink') return handleDeepLink(actionBtn.getAttribute('data-uri'));

    if (act === 'print-single-pdf') {
      ui.pdf.selectedBoxIds = [Number(actionBtn.getAttribute('data-id'))];
      ui.pdf.template = '1x1';
      navigate('pdf_labels');
      return;
    }
    if (act === 'pdf-select-all') {
      ui.pdf.selectedBoxIds = Data.getActiveCajas().map(function (c) { return c.id_caja; });
      renderMain();
      syncPrintSheet();
      return;
    }
    if (act === 'print-pdf') {
      syncPrintSheet();
      global.print();
      return;
    }

    if (act === 'trash-filter') {
      ui.trashFilter = actionBtn.getAttribute('data-filter');
      renderMain();
      return;
    }
    if (act === 'restore-entity') {
      var kind = actionBtn.getAttribute('data-kind');
      var id = actionBtn.getAttribute('data-id');
      var res = kind === 'almacen' ? Data.restoreAlmacen(id) : kind === 'caja' ? Data.restoreCaja(id) : Data.restoreItem(id);
      if (handleWriteResult(res, 'Elemento restaurado al inventario activo.')) render();
      return;
    }
    if (act === 'confirm-purge') {
      openPurgeConfirmModal(
        actionBtn.getAttribute('data-kind'),
        actionBtn.getAttribute('data-id'),
        actionBtn.getAttribute('data-title'),
        actionBtn.getAttribute('data-photos')
      );
      return;
    }
    if (act === 'execute-purge') {
      var pRes = Data.purgeEntity(actionBtn.getAttribute('data-kind'), actionBtn.getAttribute('data-id'));
      closeModal();
      if (handleWriteResult(pRes, 'Registro purgado y fotos .jpg eliminadas en Drive (' + (pRes.data ? pRes.data.deletedPhotos : 0) + ').')) {
        render();
      }
      return;
    }

    if (act === 'copy-share') {
      var uri = actionBtn.getAttribute('data-uri');
      if (navigator.clipboard && navigator.clipboard.writeText) {
        navigator.clipboard.writeText(uri).catch(function () {});
      }
      showToast('Enlace copiado: ' + uri, 'ok');
      return;
    }
    if (act === 'confirm-link-folder') {
      var cRes = Data.connectDriveFolder(actionBtn.getAttribute('data-folder'), 'Inventario Familiar Vinculado');
      closeModal();
      if (cRes.ok) {
        showToast('Dispositivo vinculado a carpeta ' + actionBtn.getAttribute('data-folder'), 'ok');
        render();
      }
      return;
    }
    if (act === 'open-picker-sim') {
      Data.connectDriveFolder('1PickerNuevaCarpeta2026', 'Inventario Casa (Google Picker)');
      showToast('Carpeta seleccionada mediante Google Picker (drive.file).', 'ok');
      render();
    }
  });

  document.addEventListener('submit', function (ev) {
    var form = ev.target;
    var fType = form.getAttribute('data-form');
    if (!fType) return;
    ev.preventDefault();

    if (fType === 'quick-search') {
      var qVal = (document.getElementById('home-quick-search') || {}).value || '';
      navigate('search', { searchQuery: qVal });
      return;
    }

    if (fType === 'manual-qr') {
      var raw = (document.getElementById('manual-qr-input') || {}).value || '';
      var trimmed = raw.trim();
      if (/^boxhome:\/\//i.test(trimmed)) return handleDeepLink(trimmed);
      var num = trimmed.replace(/^#/, '');
      if (/^\d+$/.test(num)) return handleDeepLink('boxhome://caja/' + num);
      navigate('search', { searchQuery: trimmed });
      return;
    }

    if (fType === 'save-almacen') {
      var idAlm = form.getAttribute('data-id');
      var ubic = form.ubicacion.value;
      var desc = form.descripcion.value;
      var addPhoto = form.addPhoto ? form.addPhoto.checked : false;
      var resAlm = idAlm ? Data.updateAlmacen(idAlm, ubic, desc) : Data.createAlmacen(ubic, desc, addPhoto);
      closeModal();
      if (handleWriteResult(resAlm, idAlm ? 'Almacén actualizado.' : 'Almacén creado y sincronizado.')) render();
      return;
    }

    if (fType === 'save-caja') {
      var idCaja = form.getAttribute('data-id');
      var almId = form.id_almacen.value;
      var nombre = form.nombre.value;
      var descCaja = form.descripcion.value;
      var addBoxPhoto = form.addPhoto ? form.addPhoto.checked : false;
      var resCaja = idCaja ? Data.updateCaja(idCaja, nombre, descCaja, almId) : Data.createCaja(almId, nombre, descCaja, addBoxPhoto);
      closeModal();
      if (handleWriteResult(resCaja, idCaja ? 'Caja actualizada.' : 'Caja #' + resCaja.data.id_caja + ' creada con QR listo.')) {
        render();
      }
      return;
    }

    if (fType === 'save-item') {
      var idItem = form.getAttribute('data-id');
      var cajaId = form.getAttribute('data-caja');
      var idProd = form.id_producto.value || null;
      var itemName = form.nombre.value;
      var qty = form.contiene.value;
      var itemDesc = form.descripcion.value;
      var resIt = idItem
        ? Data.updateItem(idItem, itemName, itemDesc, qty, idProd)
        : Data.addItemToCaja({
            id_caja: cajaId,
            id_producto: idProd,
            nombre: itemName,
            contiene: qty,
            descripcion: itemDesc,
            saveToCatalog: form.saveToCatalog ? form.saveToCatalog.checked : false,
            addPhoto: form.addPhoto ? form.addPhoto.checked : false
          });
      closeModal();
      if (handleWriteResult(resIt, idItem ? 'Artículo actualizado.' : 'Artículo guardado en la caja.')) render();
      return;
    }

    if (fType === 'move-item') {
      var mId = form.getAttribute('data-id');
      var target = form.target_caja.value;
      var moveQty = form.qty.value;
      var mRes = Data.moveItemUnits(mId, target, moveQty);
      closeModal();
      if (handleWriteResult(mRes, 'Transferidas ' + moveQty + ' unidad(es) a Caja #' + target + '.')) render();
    }
  });

  document.addEventListener('input', function (ev) {
    if (ev.target.id === 'global-search-input') {
      ui.searchQuery = ev.target.value;
      var mount = document.getElementById('search-results-mount');
      if (mount) {
        var temp = document.createElement('div');
        temp.innerHTML = viewSearch();
        var nextMount = temp.querySelector('#search-results-mount');
        if (nextMount) mount.innerHTML = nextMount.innerHTML;
      }
    }
    if (ev.target.id === 'item-catalog-select') {
      var val = ev.target.value;
      if (val) {
        var prod = Data.getProductoById(val);
        var nameInput = document.getElementById('item-name-input');
        if (prod && nameInput && !nameInput.value.trim()) {
          nameInput.value = prod.nombre;
        }
      }
    }
  });

  document.addEventListener('change', function (ev) {
    var t = ev.target;
    if (t.id === 'pdf-paper-select') { ui.pdf.paper = t.value; renderMain(); syncPrintSheet(); }
    if (t.id === 'pdf-tpl-select') { ui.pdf.template = t.value; renderMain(); syncPrintSheet(); }
    if (t.id === 'pdf-opt-loc') { ui.pdf.showLocation = t.checked; renderMain(); syncPrintSheet(); }
    if (t.id === 'pdf-opt-cut') { ui.pdf.showCutLines = t.checked; renderMain(); syncPrintSheet(); }
    if (t.id === 'pdf-opt-uri') { ui.pdf.showUri = t.checked; renderMain(); syncPrintSheet(); }
    var boxAttr = t.getAttribute('data-pdf-box');
    if (boxAttr) {
      var bid = Number(boxAttr);
      var idx = ui.pdf.selectedBoxIds.indexOf(bid);
      if (t.checked && idx === -1) ui.pdf.selectedBoxIds.push(bid);
      if (!t.checked && idx !== -1) ui.pdf.selectedBoxIds.splice(idx, 1);
      renderMain();
      syncPrintSheet();
    }
  });

  /* ================= CONTROLES DEL SIMULADOR ================= */

  function bindShellControls() {
    document.getElementById('sim-online-btn').addEventListener('click', function () {
      Data.setSimulatorFlag('isOnline', !Data.getState().isOnline);
      render();
    });
    document.getElementById('reconnect-btn').addEventListener('click', function () {
      Data.setSimulatorFlag('isOnline', true);
      showToast('Conexión restablecida y sincronizada con Google Drive.', 'ok');
      render();
    });
    document.getElementById('sim-lock-btn').addEventListener('click', function () {
      Data.setSimulatorFlag('simulateRemoteLock', !Data.getState().simulateRemoteLock);
      render();
    });
    document.getElementById('sim-version-btn').addEventListener('click', function () {
      var cur = Data.getState().remoteUserVersion;
      Data.setSimulatorFlag('remoteUserVersion', cur === 1 ? 2 : 1);
      render();
    });
    document.getElementById('revert-version-btn').addEventListener('click', function () {
      Data.setSimulatorFlag('remoteUserVersion', 1);
      render();
    });
    document.getElementById('vp-desktop-btn').addEventListener('click', function () {
      ui.viewportMode = 'desktop';
      renderChrome();
    });
    document.getElementById('vp-mobile-btn').addEventListener('click', function () {
      ui.viewportMode = 'mobile';
      renderChrome();
    });
    document.getElementById('toggle-synclog-btn').addEventListener('click', function () {
      ui.syncDrawerOpen = !ui.syncDrawerOpen;
      renderSyncDrawer();
    });
    document.getElementById('header-sync-btn').addEventListener('click', function () {
      ui.syncDrawerOpen = !ui.syncDrawerOpen;
      renderSyncDrawer();
    });
    document.getElementById('close-synclog-btn').addEventListener('click', function () {
      ui.syncDrawerOpen = false;
      renderSyncDrawer();
    });
    document.getElementById('header-qr-btn').addEventListener('click', function () {
      navigate('qr_scanner');
    });
    document.getElementById('modal-backdrop').addEventListener('click', closeModal);
    document.getElementById('reset-demo-btn').addEventListener('click', function () {
      Data.resetAll();
      ui.selectedAlmacenId = 1;
      ui.selectedCajaId = 14;
      ui.searchQuery = '';
      navigate('almacenes');
      showToast('Datos de ejemplo restaurados al estado inicial.', 'ok');
    });
  }

  /* ================= ICONOS SVG INLINE ================= */

  function iconHome() {
    return '<svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 9l9-7 9 7v11a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"></path><polyline points="9 22 9 12 15 12 15 22"></polyline></svg>';
  }
  function iconSearch() {
    return '<svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="11" cy="11" r="8"></circle><line x1="21" y1="21" x2="16.65" y2="16.65"></line></svg>';
  }
  function iconQr() {
    return '<svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="3" width="7" height="7"></rect><rect x="14" y="3" width="7" height="7"></rect><rect x="3" y="14" width="7" height="7"></rect><path d="M14 14h3v3h-3zM20 14v3h-3M14 20h6M20 20v-3"></path></svg>';
  }
  function iconPrint() {
    return '<svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="6 9 6 2 18 2 18 9"></polyline><path d="M6 18H4a2 2 0 0 1-2-2v-5a2 2 0 0 1 2-2h16a2 2 0 0 1 2 2v5a2 2 0 0 1-2 2h-2"></path><rect x="6" y="14" width="12" height="8"></rect></svg>';
  }
  function iconTrash() {
    return '<svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="3 6 5 6 21 6"></polyline><path d="M19 6l-1 14a2 2 0 0 1-2 2H8a2 2 0 0 1-2-2L5 6"></path><path d="M10 11v6"></path><path d="M14 11v6"></path></svg>';
  }
  function iconSettings() {
    return '<svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="3"></circle><path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 1 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 0 1-4 0v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 1 1-2.83-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 0 1 0-4h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 1 1 2.83-2.83l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 0 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 1 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9a1.65 1.65 0 0 0 1.51 1H21a2 2 0 0 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1z"></path></svg>';
  }

  document.addEventListener('DOMContentLoaded', function () {
    bindShellControls();
    render();
  });
})(typeof window !== 'undefined' ? window : globalThis);
