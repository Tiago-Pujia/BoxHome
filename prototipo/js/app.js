/**
 * BoxHomeApp — Controlador del prototipo interactivo de interfaz (Fase 1).
 */
(function (global) {
  'use strict';

  var Data = global.BoxHomeData;
  var QR = global.BoxHomeQR;

  var ui = {
    view: 'almacenes', // almacenes | almacen_detail | caja_detail | search | qr_scanner | pdf_labels | trash | settings
    homeTab: 'almacenes', // almacenes | catalogo
    selectedAlmacenId: 1,
    selectedCajaId: 14,
    searchQuery: '',
    trashFilter: 'all',
    viewportMode: 'desktop',
    syncDrawerOpen: false,
    itemCatalogBrowse: false,
    moveModal: {
      itemId: null,
      filterAlmacen: '',
      filterQuery: '',
      selectedCajaId: null
    },
    modalPhotos: [], // [{ mode: 'existing' | 'custom' | 'sample', fileId, data }]
    modalPhotoMultiple: false,
    photoGallery: {
      ids: [],
      index: 0
    },
    pdf: {
      paper: 'a4', // a4 | letter | thermal57
      template: '2x4', // 2x4 | 3x7 | 1x1
      selectedBoxIds: [14, 15, 7],
      boxCopies: { 14: 1, 15: 1, 7: 1 },
      filterAlmacen: '',
      filterQuery: ''
    },
    oauthTutorialStep: 0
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
    var m = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}:\d{2})/.exec(iso);
    if (!m) return iso;
    return m[3] + '/' + m[2] + '/' + m[1] + ' · ' + m[4];
  }

  function showToast(msg, kind, opts) {
    opts = opts || {};
    var container = document.getElementById('toast-container');
    var el = document.createElement('div');
    el.className = 'toast' + (kind ? ' toast--' + kind : '') + (opts.actionLabel ? ' toast--has-action' : '');

    var textEl = document.createElement('span');
    textEl.className = 'toast__msg';
    textEl.textContent = msg;
    el.appendChild(textEl);

    var duration = typeof opts.duration === 'number' ? opts.duration : (opts.actionLabel ? 8000 : 3600);
    var remaining = duration;
    var startedAt = Date.now();
    var timerId = null;
    var dismissed = false;

    function dismissToast() {
      if (dismissed) return;
      dismissed = true;
      if (timerId) {
        clearTimeout(timerId);
        timerId = null;
      }
      if (el.parentNode) el.parentNode.removeChild(el);
    }

    function scheduleDismiss(delayMs) {
      if (timerId) clearTimeout(timerId);
      startedAt = Date.now();
      remaining = delayMs;
      timerId = setTimeout(dismissToast, delayMs);
    }

    if (opts.actionLabel && typeof opts.onAction === 'function') {
      var actionEl = document.createElement('button');
      actionEl.type = 'button';
      actionEl.className = 'toast__action';
      actionEl.textContent = opts.actionLabel;
      if (opts.actionTitle) {
        actionEl.title = opts.actionTitle;
        actionEl.setAttribute('aria-label', opts.actionTitle);
      }
      actionEl.addEventListener('click', function () {
        dismissToast();
        opts.onAction();
      });
      el.appendChild(actionEl);
    }

    el.addEventListener('mouseenter', function () {
      if (timerId) {
        clearTimeout(timerId);
        timerId = null;
        remaining = Math.max(2000, remaining - (Date.now() - startedAt));
      }
    });
    el.addEventListener('mouseleave', function () {
      if (!dismissed && !timerId) scheduleDismiss(remaining);
    });

    container.appendChild(el);
    scheduleDismiss(duration);
  }

  function handleWriteResult(res, successMsg, toastOpts) {
    if (!res.ok) {
      showToast(res.message, 'error');
      renderChrome();
      return false;
    }
    if (successMsg) showToast(successMsg, 'ok', toastOpts);
    return true;
  }

  function archiveEntityWithUndo(kind, id) {
    var config = {
      almacen: {
        archive: Data.archiveAlmacen,
        restore: Data.restoreAlmacen,
        archivedMsg: 'Almacén enviado a papelera.',
        restoredMsg: 'Almacén restaurado al inventario.'
      },
      caja: {
        archive: Data.archiveCaja,
        restore: Data.restoreCaja,
        archivedMsg: 'Caja enviada a papelera.',
        restoredMsg: 'Caja restaurada al inventario.'
      },
      item: {
        archive: Data.archiveItem,
        restore: Data.restoreItem,
        archivedMsg: 'Producto enviado a papelera.',
        restoredMsg: 'Producto restaurado a la caja.'
      },
      catalogo: {
        archive: Data.archiveCatalogo,
        restore: Data.restoreCatalogo,
        archivedMsg: 'Artículo quitado del catálogo (enviado a papelera).',
        restoredMsg: 'Artículo restaurado al catálogo.'
      }
    }[kind];
    if (!config) return false;

    return handleWriteResult(config.archive(id), config.archivedMsg, {
      duration: 8000,
      actionLabel: 'Deshacer',
      actionTitle: 'Revertir envío a papelera',
      onAction: function () {
        var undoRes = config.restore(id);
        if (!undoRes.ok) {
          showToast(undoRes.message, 'error');
          renderChrome();
          return;
        }
        if (!undoRes.data) {
          showToast('El elemento ya no está disponible para restaurar.', 'error');
          render();
          return;
        }
        showToast(config.restoredMsg, 'ok');
        render();
      }
    });
  }

  function getNavItems() {
    var archived = Data.getArchivedEntities();
    var trashCount = archived.almacenes.length + archived.cajas.length + archived.productos.length + archived.catalogo.length;
    return [
      { id: 'almacenes', label: 'Almacenes', mobLabel: 'Inicio', icon: iconHome(), badge: Data.getActiveAlmacenes().length },
      { id: 'qr_scanner', label: 'Escáner QR / #ID', mobLabel: 'QR', icon: iconQr(), badge: null },
      { id: 'pdf_labels', label: 'Etiquetas PDF', mobLabel: 'Etiquetas', icon: iconPrint(), badge: null },
      { id: 'trash', label: 'Papelera', mobLabel: 'Papelera', icon: iconTrash(), badge: trashCount || null },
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
    if (params.homeTab !== undefined) ui.homeTab = params.homeTab;
    if (params.id_almacen !== undefined) ui.selectedAlmacenId = Number(params.id_almacen);
    if (params.id_caja !== undefined) ui.selectedCajaId = Number(params.id_caja);
    if (params.searchQuery !== undefined) {
      ui.searchQuery = params.searchQuery;
    } else if (viewName === 'almacenes') {
      ui.searchQuery = '';
    }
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

    // Simulador bar (controles de prueba del prototipo)
    var onlineBtn = document.getElementById('sim-online-btn');
    var onlineTxt = document.getElementById('sim-online-text');
    onlineBtn.className = 'sim-chip ' + (st.isOnline ? 'sim-chip--ok' : 'sim-chip--danger');
    onlineTxt.textContent = st.isOnline ? 'Red: Conectado' : 'Red: Sin Internet';

    var lockBtn = document.getElementById('sim-lock-btn');
    var lockTxt = document.getElementById('sim-lock-text');
    lockBtn.className = 'sim-chip ' + (st.simulateRemoteLock ? 'sim-chip--warn' : 'sim-chip--ok');
    lockTxt.textContent = st.simulateRemoteLock ? 'Sync: Ocupado' : 'Sync: Libre';

    var verBtn = document.getElementById('sim-version-btn');
    var verTxt = document.getElementById('sim-version-text');
    verBtn.className = 'sim-chip ' + (st.remoteUserVersion > st.appSupportedVersion ? 'sim-chip--warn' : '');
    verTxt.textContent = st.remoteUserVersion > st.appSupportedVersion ? 'Versión: Desactualizada' : 'Versión: Compatible';

    // Guards
    document.getElementById('offline-blocker').classList.toggle('hidden', st.isOnline);
    document.getElementById('version-blocker').classList.toggle('hidden', !st.isOnline || st.remoteUserVersion <= st.appSupportedVersion);

    // Viewport mode
    var stage = document.getElementById('stage-wrapper');
    stage.classList.toggle('mode-desktop', ui.viewportMode === 'desktop');
    stage.classList.toggle('mode-mobile', ui.viewportMode === 'mobile');
    document.getElementById('vp-desktop-btn').classList.toggle('is-active', ui.viewportMode === 'desktop');
    document.getElementById('vp-mobile-btn').classList.toggle('is-active', ui.viewportMode === 'mobile');

    // Header Sync Pill
    var syncPill = document.getElementById('header-sync-btn');
    var syncLbl = document.getElementById('header-sync-label');
    syncPill.className = 'sync-pill' + (!st.isOnline ? ' is-offline' : st.simulateRemoteLock ? ' is-locked' : '');
    syncLbl.textContent = !st.isOnline ? 'Sin conexión' : st.simulateRemoteLock ? 'Guardando otro dispositivo' : 'Sincronizado';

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
    mobNav.innerHTML = navItems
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
        subtitle: 'Espacios físicos de tu casa',
        route: 'Almacenes'
      };
    }
    if (ui.view === 'almacen_detail') {
      var alm = Data.getAlmacenById(ui.selectedAlmacenId);
      return {
        title: alm ? alm.ubicacion : 'Almacén',
        subtitle: 'Cajas guardadas en este espacio',
        route: 'Almacenes → ' + (alm ? alm.ubicacion : '')
      };
    }
    if (ui.view === 'caja_detail') {
      var box = Data.getCajaById(ui.selectedCajaId);
      var parent = box ? Data.getAlmacenById(box.id_almacen) : null;
      return {
        title: box ? 'Caja #' + box.id_caja + ' · ' + box.nombre : 'Ficha de Caja',
        subtitle: parent ? 'Ubicada en ' + parent.ubicacion : 'Contenido y cantidades',
        route: 'Almacenes → ' + (parent ? parent.ubicacion + ' → ' : '') + (box ? 'Caja #' + box.id_caja : '')
      };
    }
    if (ui.view === 'qr_scanner') {
      return { title: 'Escáner QR y Acceso Manual', subtitle: 'Escaneá la etiqueta de una caja o ingresá su número', route: 'Escáner QR' };
    }
    if (ui.view === 'pdf_labels') {
      return { title: 'Etiquetas PDF', subtitle: 'Imprimí etiquetas en A4, Carta o rollo térmico portátil', route: 'Etiquetas PDF' };
    }
    if (ui.view === 'trash') {
      return { title: 'Papelera', subtitle: 'Restaurá elementos o eliminalos definitivamente', route: 'Papelera' };
    }
    return { title: 'Compartir y Ajustes', subtitle: 'Invitá a tu casa y gestioná tu carpeta de Google Drive', route: 'Compartir y Ajustes' };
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

  function renderSearchResultsHtml(q) {
    var res = Data.searchFTS5(q);
    var total = res.almacenes.length + res.cajas.length + res.productos.length;
    var bodyHtml = '';

    if (total === 0) {
      return '<div class="card"><p class="muted">No encontramos resultados activos para <strong>"' + esc(q) + '"</strong>.</p></div>';
    }

    if (res.productos.length) {
      bodyHtml += '<h3 class="section-title" style="margin:4px 0 8px">Objetos encontrados (' + res.productos.length + ')</h3>';
      bodyHtml += res.productos
        .map(function (row) {
          var qtyPill = row.item.mostrar_cantidad
            ? '<span class="pill pill--id">' + row.item.cantidad + ' unid.</span>'
            : '';
          return (
            '<div class="search-result-row">' +
            '<div>' +
            '<div style="display:flex;align-items:center;gap:8px;flex-wrap:wrap">' +
            '<strong>' + esc(row.item.nombre) + '</strong>' +
            qtyPill +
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
          var count = Data.getActiveItemsInCaja(box.id_caja).length;
          return (
            '<div class="search-result-row">' +
            '<div>' +
            '<span class="pill pill--id">#' + box.id_caja + '</span> ' +
            '<strong>' + esc(box.nombre) + '</strong>' +
            '<div class="small muted" style="margin-top:3px">' + esc(alm ? alm.ubicacion : '') + ' · ' + count + (count === 1 ? ' artículo' : ' artículos') + '</div>' +
            '</div>' +
            '<button type="button" class="btn btn--dark btn--sm" data-action="open-caja" data-id="' + box.id_caja + '">Abrir caja →</button>' +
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

    return bodyHtml;
  }

  function formatCatalogUsageSummary(usage) {
    if (!usage || usage.itemsCount === 0) return 'Sin unidades en cajas';
    var boxWord = usage.boxes.length === 1 ? '1 caja' : usage.boxes.length + ' cajas';
    if (usage.hasCountedItems) {
      return usage.totalUnits + ' unid. en ' + boxWord;
    }
    return 'En ' + boxWord;
  }

  function renderHomeModeTabsHtml(almacenCount, catalogCount) {
    return (
      '<div class="home-tabs" role="tablist" aria-label="Vista de inventario">' +
      '<button type="button" role="tab" aria-selected="' + (ui.homeTab === 'almacenes' ? 'true' : 'false') + '" class="home-tab' +
      (ui.homeTab === 'almacenes' ? ' is-active' : '') +
      '" data-action="switch-home-tab" data-tab="almacenes">' +
      '<span>Espacios del hogar</span>' +
      '<span class="home-tab__count">' + almacenCount + '</span>' +
      '</button>' +
      '<button type="button" role="tab" aria-selected="' + (ui.homeTab === 'catalogo' ? 'true' : 'false') + '" class="home-tab' +
      (ui.homeTab === 'catalogo' ? ' is-active' : '') +
      '" data-action="switch-home-tab" data-tab="catalogo">' +
      '<span>Catálogo reutilizable</span>' +
      '<span class="home-tab__count">' + catalogCount + '</span>' +
      '</button>' +
      '</div>'
    );
  }

  function renderCatalogoSectionBody() {
    var catalog = Data.getActiveCatalogo();
    var cards = catalog
      .map(function (cat) {
        var usage = Data.getCatalogoUsage(cat.id_catalogo);
        var boxChips = usage.boxes
          .map(function (m) {
            var qtyTxt = m.item.mostrar_cantidad ? ' · ' + m.item.cantidad + ' u.' : '';
            return (
              '<button type="button" class="catalog-box-chip" data-action="open-caja" data-id="' + m.box.id_caja + '" title="Abrir Caja #' + m.box.id_caja + '">' +
              '<span class="mono">#' + m.box.id_caja + '</span> ' +
              esc(m.box.nombre) +
              esc(qtyTxt) +
              '</button>'
            );
          })
          .join('');

        return (
          '<article class="card entity-card">' +
          '<div class="entity-card__head">' +
          '<div>' +
          '<span class="pill pill--sky">Catálogo</span>' +
          '<h3 class="entity-card__title" style="margin-top:8px">' + esc(cat.nombre) + '</h3>' +
          '<p class="entity-card__desc">' + esc(cat.descripcion || 'Sin descripción base.') + '</p>' +
          '</div>' +
          '</div>' +
          '<div class="entity-card__meta">' +
          '<span class="pill ' + (usage.itemsCount ? 'pill--id' : 'pill--slate') + '">' + esc(formatCatalogUsageSummary(usage)) + '</span>' +
          '</div>' +
          (boxChips ? '<div class="catalog-box-chips">' + boxChips + '</div>' : '') +
          '<div class="entity-card__actions">' +
          '<button type="button" class="btn btn--outline btn--sm" data-action="edit-catalogo" data-id="' + cat.id_catalogo + '">Editar</button>' +
          '<button type="button" class="btn btn--danger-outline btn--sm" data-action="archive-catalogo" data-id="' + cat.id_catalogo + '">Papelera</button>' +
          '</div>' +
          '</article>'
        );
      })
      .join('');

    return (
      '<div class="section-bar">' +
      '<h2 class="section-title">Artículos reutilizables (' + catalog.length + ')</h2>' +
      '<button type="button" class="btn btn--primary btn--sm" data-action="new-catalogo">+ Nuevo en catálogo</button>' +
      '</div>' +
      (catalog.length
        ? '<div class="grid-cards">' + cards + '</div>'
        : '<div class="card"><p class="muted">Todavía no tenés artículos en tu catálogo. Podés crear uno con "+ Nuevo en catálogo" o marcar "Guardar en el catálogo" al cargar un objeto en una caja.</p></div>')
    );
  }

  function renderEntityPhotoButton(entity, st, emptyTitle) {
    var photoFid = entity.fotos && entity.fotos.length && st.photosCatalog[entity.fotos[0]]
      ? entity.fotos[0]
      : null;
    if (photoFid) {
      return '<button type="button" class="btn btn--outline btn--sm" data-action="view-photo" data-fid="' + esc(photoFid) + '">' + iconPhoto() + '<span>Ver foto</span></button>';
    }
    return '<button type="button" class="btn btn--outline btn--sm" disabled title="' + esc(emptyTitle) + '">' + iconPhoto() + '<span>Ver foto</span></button>';
  }

  function renderAlmacenesDefaultBody() {
    var st = Data.getState();
    var almacenes = Data.getActiveAlmacenes();
    var cajas = Data.getActiveCajas();
    var catalog = Data.getActiveCatalogo();
    var totalItems = cajas.reduce(function (acc, b) { return acc + Data.getActiveItemsInCaja(b.id_caja).length; }, 0);

    var cards = almacenes
      .map(function (alm) {
        var boxCount = Data.countActiveBoxesInAlmacen(alm.id_almacen);
        var itemCount = Data.countActiveItemsInAlmacen(alm.id_almacen);
        var almPhotoBtn = renderEntityPhotoButton(alm, st, 'Este almacén no tiene foto');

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
          '<span class="pill pill--slate">' + itemCount + (itemCount === 1 ? ' artículo' : ' artículos') + '</span>' +
          '</div>' +
          '<div class="entity-card__actions box-card-actions">' +
          '<div class="box-card-actions__row">' +
          '<button type="button" class="btn btn--dark btn--sm" data-action="open-almacen" data-id="' + alm.id_almacen + '">Ver cajas →</button>' +
          almPhotoBtn +
          '</div>' +
          '<div class="box-card-actions__row box-card-actions__row--edit-trash">' +
          '<button type="button" class="btn btn--outline btn--sm" data-action="edit-almacen" data-id="' + alm.id_almacen + '">Editar</button>' +
          '<button type="button" class="btn btn--danger-outline btn--sm box-card-actions__trash" data-action="archive-almacen" data-id="' + alm.id_almacen + '" title="Enviar almacén a papelera" aria-label="Enviar almacén a papelera">' + iconTrash() + '</button>' +
          '</div>' +
          '</div>' +
          '</article>'
        );
      })
      .join('');

    var sectionBody =
      ui.homeTab === 'catalogo'
        ? renderCatalogoSectionBody()
        : '<div class="section-bar">' +
          '<h2 class="section-title">Espacios del hogar</h2>' +
          '<button type="button" class="btn btn--primary btn--sm" data-action="new-almacen">+ Nuevo Almacén</button>' +
          '</div>' +
          (almacenes.length
            ? '<div class="grid-cards">' + cards + '</div>'
            : '<div class="card"><p class="muted">No hay almacenes activos. Creá el primero o restaurá alguno desde Papelera.</p></div>');

    var statsHtml = [
      { val: almacenes.length, label: 'Almacenes activos', tone: 'slate', icon: iconHome() },
      { val: cajas.length, label: 'Cajas activas', tone: 'amber', icon: iconBox() },
      { val: totalItems, label: 'Artículos guardados', tone: 'sky', icon: iconLayers() }
    ]
      .map(function (s) {
        return (
          '<div class="stat-box stat-box--' + s.tone + '">' +
          '<div class="stat-box__icon" aria-hidden="true">' + s.icon + '</div>' +
          '<div class="stat-box__val">' + s.val + '</div>' +
          '<div class="stat-box__lbl">' + esc(s.label) + '</div>' +
          '</div>'
        );
      })
      .join('');

    return (
      '<div class="stats-strip">' +
      statsHtml +
      '</div>' +
      renderHomeModeTabsHtml(almacenes.length, catalog.length) +
      sectionBody
    );
  }

  function viewAlmacenes() {
    var q = ui.searchQuery || '';
    var hasQuery = q.trim().length > 0;
    var bodyContent = hasQuery ? renderSearchResultsHtml(q) : renderAlmacenesDefaultBody();

    return (
      '<form class="search-hero" data-form="quick-search">' +
      iconSearch() +
      '<input type="text" id="home-quick-search" value="' +
      esc(q) +
      '" placeholder="Buscar artículo, caja o #ID (ej. luces, #14, hdmi)..." aria-label="Buscar en todo el inventario">' +
      '<button type="button" id="home-search-clear" class="btn btn--outline btn--sm' +
      (hasQuery ? '' : ' hidden') +
      '" data-action="clear-search">Limpiar</button>' +
      '</form>' +
      '<div id="almacenes-body-mount">' +
      bodyContent +
      '</div>'
    );
  }

  function viewAlmacenDetail() {
    var alm = Data.getAlmacenById(ui.selectedAlmacenId);
    if (!alm) return '<div class="card">Almacén no encontrado.</div>';

    var boxes = Data.getActiveCajas(alm.id_almacen);
    var st = Data.getState();
    var totalItems = Data.countActiveItemsInAlmacen(alm.id_almacen);

    var photoControls = alm.fotos
      .map(function (fid) {
        if (!st.photosCatalog[fid]) return '';
        return '<button type="button" class="btn btn--outline btn--sm" data-action="view-photo" data-fid="' + esc(fid) + '">' + iconPhoto() + '<span>Ver foto</span></button>';
      })
      .join('');

    var boxCards = boxes
      .map(function (box) {
        var itemsCount = Data.getActiveItemsInCaja(box.id_caja).length;
        var qrThumb = QR.toSvg('boxhome://caja/' + box.id_caja, { margin: 1 });
        var boxPhotoBtn = renderEntityPhotoButton(box, st, 'Esta caja no tiene foto');
        return (
          '<article class="card entity-card">' +
          '<div class="entity-card__head">' +
          '<div style="min-width:0">' +
          '<span class="pill pill--id">#' + box.id_caja + '</span>' +
          '<h3 class="entity-card__title" style="margin-top:8px">' + esc(box.nombre) + '</h3>' +
          '<p class="entity-card__desc">' + esc(box.descripcion || 'Sin notas.') + '</p>' +
          '</div>' +
          '<div class="box-mini-qr" title="Código QR Caja #' + box.id_caja + '">' + qrThumb + '</div>' +
          '</div>' +
          '<div class="entity-card__meta">' +
          '<span class="pill pill--slate">' + itemsCount + (itemsCount === 1 ? ' artículo' : ' artículos') + '</span>' +
          '</div>' +
          '<div class="entity-card__actions box-card-actions">' +
          '<div class="box-card-actions__row">' +
          '<button type="button" class="btn btn--dark btn--sm" data-action="open-caja" data-id="' + box.id_caja + '">Abrir caja →</button>' +
          boxPhotoBtn +
          '</div>' +
          '<div class="box-card-actions__row box-card-actions__row--3">' +
          '<button type="button" class="btn btn--outline btn--sm" data-action="edit-caja" data-id="' + box.id_caja + '">Editar / Mover</button>' +
          '<button type="button" class="btn btn--outline btn--sm" data-action="print-single-pdf" data-id="' + box.id_caja + '">Etiqueta PDF</button>' +
          '<button type="button" class="btn btn--danger-outline btn--sm box-card-actions__trash" data-action="archive-caja" data-id="' + box.id_caja + '" title="Enviar caja a papelera" aria-label="Enviar caja a papelera">' + iconTrash() + '</button>' +
          '</div>' +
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
      '<section class="detail-hero">' +
      '<div class="detail-hero__box">' +
      '<div class="detail-hero__top">' +
      '<div class="detail-hero__info">' +
      '<span class="pill pill--id">Almacén #' + alm.id_almacen + '</span>' +
      '<h2 style="margin:8px 0 4px">' + esc(alm.ubicacion) + '</h2>' +
      '<p class="entity-card__desc">' + esc(alm.descripcion || 'Sin descripción.') + '</p>' +
      '<div class="detail-attrs">' +
      '<span class="pill pill--slate">' + boxes.length + (boxes.length === 1 ? ' caja' : ' cajas') + '</span>' +
      '<span class="pill pill--slate">' + totalItems + (totalItems === 1 ? ' artículo' : ' artículos') + '</span>' +
      '<span class="pill pill--slate">Creado: ' + esc(formatShortDate(alm.fecha_alta)) + '</span>' +
      '<span class="pill pill--slate">Editado: ' + esc(formatShortDate(alm.fecha_modificacion)) + '</span>' +
      '</div>' +
      '</div>' +
      '</div>' +
      '</div>' +
      '<div class="entity-card__actions hero-actions">' +
      photoControls +
      '<button type="button" class="btn btn--outline btn--sm" data-action="edit-almacen" data-id="' + alm.id_almacen + '">Editar</button>' +
      '<button type="button" class="btn btn--danger-outline btn--sm hero-actions__danger" data-action="archive-almacen" data-id="' + alm.id_almacen + '">Papelera</button>' +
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
        if (!st.photosCatalog[fid]) return '';
        return '<button type="button" class="btn btn--outline btn--sm" data-action="view-photo" data-fid="' + esc(fid) + '">' + iconPhoto() + '<span>Ver foto</span></button>';
      })
      .join('');

    var archivedBanner =
      box.fecha_baja !== null
        ? '<div class="archived-banner">' +
          '<div><strong>Esta caja está en la Papelera</strong><div class="small">Enviada el ' +
          esc(formatShortDate(box.fecha_baja)) +
          '. Restaurála en un toque para que vuelva a aparecer en el inventario.</div></div>' +
          '<button type="button" class="btn btn--emerald btn--sm" data-action="restore-caja" data-id="' + box.id_caja + '">Restaurar caja ahora</button>' +
          '</div>'
        : '';

    var itemsHtml = items
      .map(function (it) {
        var validPhotoIds = (it.fotos || []).filter(function (fid) {
          return Boolean(st.photosCatalog[fid]);
        });
        var firstPhotoId = validPhotoIds[0] || null;
        var itemPhoto = firstPhotoId ? st.photosCatalog[firstPhotoId] : null;
        var fidsAttr = validPhotoIds.join(',');
        var itemThumbHtml = '';
        var itemPhotoBtn = '';
        if (itemPhoto) {
          var thumbMedia = itemPhoto.dataUrl
            ? '<img src="' + esc(itemPhoto.dataUrl) + '" alt="' + esc(it.nombre) + '">'
            : buildPhotoSceneSvg(itemPhoto.scene, '');
          var multiBadge =
            validPhotoIds.length > 1
              ? '<span class="item-row__thumb-badge" aria-hidden="true">+' + (validPhotoIds.length - 1) + '</span>'
              : '';
          var expandLabel = validPhotoIds.length > 1 ? 'Expandir fotos (' + validPhotoIds.length + ')' : 'Expandir foto';
          itemThumbHtml =
            '<button type="button" class="item-row__thumb" data-action="view-photo" data-fid="' +
            esc(itemPhoto.fileId) +
            '" data-fids="' +
            esc(fidsAttr) +
            '" title="' +
            esc(expandLabel) +
            '">' +
            thumbMedia +
            multiBadge +
            '</button>';
          itemPhotoBtn =
            '<button type="button" class="btn btn--outline btn--sm" data-action="view-photo" data-fid="' +
            esc(itemPhoto.fileId) +
            '" data-fids="' +
            esc(fidsAttr) +
            '">' +
            iconExpand() +
            '<span>' +
            esc(expandLabel) +
            '</span>' +
            '</button>';
        } else {
          itemThumbHtml =
            '<div class="item-row__thumb item-row__thumb--empty" aria-label="No hay ninguna foto">' +
            iconPhoto() +
            '<span>No hay ninguna foto</span>' +
            '</div>';
        }
        var qtyStepperHtml = it.mostrar_cantidad
          ? '<div class="qty-stepper" aria-label="Ajustar cantidad de ' + esc(it.nombre) + '">' +
            '<button type="button" data-action="qty-dec" data-id="' + it.id_producto_x_caja + '" title="Restar 1 unidad">−</button>' +
            '<span class="qty-stepper__val">' + it.cantidad + ' unid.</span>' +
            '<button type="button" data-action="qty-inc" data-id="' + it.id_producto_x_caja + '" title="Sumar 1 unidad">+</button>' +
            '</div>'
          : '';
        var catEntry = it.id_catalogo ? Data.getCatalogoById(it.id_catalogo) : null;
        var catBadgeHtml = '';
        if (catEntry && catEntry.fecha_baja === null) {
          var catUsage = Data.getCatalogoUsage(catEntry.id_catalogo);
          var badgeTxt = catUsage.boxes.length > 1
            ? 'Catálogo · en ' + catUsage.boxes.length + ' cajas (' + catUsage.totalUnits + ' unid.)'
            : 'En catálogo reutilizable';
          catBadgeHtml =
            '<button type="button" class="pill pill--sky pill--btn" data-action="open-catalog-detail" data-id="' + catEntry.id_catalogo + '" title="Ver en qué otras cajas está guardado este artículo">' +
            esc(badgeTxt) +
            '</button>';
        }

        var extrasHtml =
          itemPhotoBtn || qtyStepperHtml
            ? '<div class="item-row__extras">' + itemPhotoBtn + qtyStepperHtml + '</div>'
            : '';

        return (
          '<div class="item-row">' +
          '<div class="item-row__lead">' +
          itemThumbHtml +
          '<div class="item-row__info">' +
          '<div class="item-row__top">' +
          '<span class="item-row__name">' + esc(it.nombre) + '</span>' +
          catBadgeHtml +
          '</div>' +
          '<p class="entity-card__desc" style="margin-top:4px">' + esc(it.descripcion || 'Sin notas adicionales.') + '</p>' +
          '<div class="small muted" style="margin-top:4px">Actualizado: ' + esc(formatShortDate(it.fecha_modificacion)) + '</div>' +
          '</div>' +
          '</div>' +
          '<div class="item-row__controls">' +
          '<div class="item-row__actions">' +
          '<button type="button" class="btn btn--outline btn--sm" data-action="move-item" data-id="' + it.id_producto_x_caja + '">Mover</button>' +
          '<button type="button" class="btn btn--outline btn--sm" data-action="edit-item" data-id="' + it.id_producto_x_caja + '">Editar</button>' +
          '<button type="button" class="btn btn--danger-outline btn--sm" data-action="archive-item" data-id="' + it.id_producto_x_caja + '" title="Enviar a papelera">' + iconTrash() + '</button>' +
          '</div>' +
          extrasHtml +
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
      '<section class="box-hero">' +
      '<div class="detail-hero__box">' +
      '<div class="box-hero__top">' +
      '<div class="detail-hero__info">' +
      '<div style="display:flex;align-items:center;gap:8px;flex-wrap:wrap">' +
      '<span class="pill pill--id">#' + box.id_caja + '</span>' +
      (alm ? '<span class="pill pill--slate">' + esc(alm.ubicacion) + '</span>' : '') +
      '</div>' +
      '<h2 style="margin:10px 0 6px">' + esc(box.nombre) + '</h2>' +
      '<p class="entity-card__desc">' + esc(box.descripcion || 'Sin descripción física.') + '</p>' +
      '<div class="detail-attrs">' +
      '<span class="pill pill--slate">Creada: ' + esc(formatShortDate(box.fecha_alta)) + '</span>' +
      '<span class="pill pill--slate">Actualizada: ' + esc(formatShortDate(box.fecha_modificacion)) + '</span>' +
      '</div>' +
      '</div>' +
      '<div class="box-hero__qr">' +
      qrSvg +
      '<span class="mono small muted">Caja #' + box.id_caja + '</span>' +
      '</div>' +
      '</div>' +
      '</div>' +
      '<div class="entity-card__actions hero-actions">' +
      '<button type="button" class="btn btn--primary btn--sm" data-action="add-item" data-caja="' + box.id_caja + '">+ Agregar objeto</button>' +
      '<button type="button" class="btn btn--outline btn--sm" data-action="print-single-pdf" data-id="' + box.id_caja + '">Etiqueta PDF</button>' +
      '<button type="button" class="btn btn--outline btn--sm" data-action="edit-caja" data-id="' + box.id_caja + '">Editar / Mover</button>' +
      boxPhotosHtml +
      (box.fecha_baja === null
        ? '<button type="button" class="btn btn--danger-outline btn--sm hero-actions__danger" data-action="archive-caja" data-id="' + box.id_caja + '">Papelera</button>'
        : '') +
      '</div>' +
      '</section>' +
      '<div class="section-bar">' +
      '<h2 class="section-title">Contenido de la caja (' + items.length + (items.length === 1 ? ' artículo)' : ' artículos)') + '</h2>' +
      '</div>' +
      (items.length
        ? '<div class="item-list">' + itemsHtml + '</div>'
        : '<div class="card"><p class="muted">Esta caja todavía no tiene objetos cargados. Tocá "+ Agregar Objeto" para empezar.</p></div>')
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
      '<strong>Simulador de Cámara QR</strong>' +
      '<div class="small" style="color:#CBD5E1;margin-top:4px">Apuntá la cámara a la etiqueta de una caja o a un QR de invitación familiar.</div>' +
      '</div>' +
      '<div style="display:flex;flex-wrap:wrap;gap:8px;justify-content:center">' +
      '<button type="button" class="btn btn--primary btn--sm" data-action="sim-deeplink" data-uri="boxhome://caja/14">Simular QR Caja #14 (Activa)</button>' +
      '<button type="button" class="btn btn--outline btn--sm" style="background:#1E293B;color:#fff;border-color:#475569" data-action="sim-deeplink" data-uri="boxhome://caja/9">Simular QR Caja #9 (Papelera)</button>' +
      '<button type="button" class="btn btn--outline btn--sm" style="background:#1E293B;color:#fff;border-color:#475569" data-action="sim-deeplink" data-uri="boxhome://conectar?folder=1aBcHogarCompartido2026">Simular QR Invitación</button>' +
      '</div>' +
      '</section>' +
      '<section class="card">' +
      '<h3 style="margin:0 0 8px">Acceso manual por número o nombre</h3>' +
      '<p class="muted small" style="margin:0 0 14px">Si la etiqueta está gastada o estás desde la compu sin cámara, escribí el número de caja (ej. <code>#14</code>) o su nombre.</p>' +
      '<form data-form="manual-qr">' +
      '<div class="field">' +
      '<label for="manual-qr-input">Número #ID, nombre o enlace</label>' +
      '<input type="text" id="manual-qr-input" placeholder="Ej: 14, #14 o Cosas de Navidad" required>' +
      '</div>' +
      '<button type="submit" class="btn btn--dark" style="width:100%">Abrir directamente →</button>' +
      '</form>' +
      '<hr style="border:none;border-top:1px solid var(--slate-200);margin:16px 0">' +
      '<div class="small muted"><strong>Enlaces directos compatibles:</strong><br>' +
      '<code>boxhome://caja/&lt;numero&gt;</code><br>' +
      '<code>boxhome://conectar?folder=&lt;carpeta&gt;</code></div>' +
      '</section>' +
      '</div>'
    );
  }

  function getPdfCopies(boxId) {
    var raw = ui.pdf.boxCopies && ui.pdf.boxCopies[boxId];
    var n = Number(raw);
    if (!Number.isFinite(n) || n < 1) return 1;
    return Math.min(50, Math.floor(n));
  }

  function setPdfCopies(boxId, qty) {
    var n = Math.floor(Number(qty));
    if (!Number.isFinite(n) || n < 1) n = 1;
    if (n > 50) n = 50;
    if (!ui.pdf.boxCopies) ui.pdf.boxCopies = {};
    ui.pdf.boxCopies[boxId] = n;
    return n;
  }

  function getSelectedActivePdfBoxes() {
    return ui.pdf.selectedBoxIds
      .map(function (id) { return Data.getCajaById(id); })
      .filter(function (b) { return b && b.fecha_baja === null; });
  }

  function renderPdfSheetInner() {
    var selectedBoxes = getSelectedActivePdfBoxes();
    var totalLabels = selectedBoxes.reduce(function (acc, b) {
      return acc + getPdfCopies(b.id_caja);
    }, 0);

    var isThermal = ui.pdf.paper === 'thermal57';

    var gridClass = isThermal
      ? 'pdf-grid pdf-grid--thermal57'
      : ui.pdf.template === '3x7'
        ? 'pdf-grid pdf-grid--3x7'
        : ui.pdf.template === '1x1'
          ? 'pdf-grid pdf-grid--1x1'
          : 'pdf-grid pdf-grid--2x4';

    var labelsHtml = selectedBoxes
      .map(function (box) {
        var alm = Data.getAlmacenById(box.id_almacen);
        var uri = 'boxhome://caja/' + box.id_caja;
        var qr = QR.toSvg(uri, { margin: 1 });
        var copies = getPdfCopies(box.id_caja);
        var singleLabel =
          '<div class="pdf-label with-cut">' +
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
          (alm ? '<div class="pdf-label__loc">📍 ' + esc(alm.ubicacion) + '</div>' : '') +
          (!isThermal ? '<div class="pdf-label__uri">' + esc(uri) + '</div>' : '') +
          '</div>' +
          '</div>';
        return new Array(copies + 1).join(singleLabel);
      })
      .join('');

    var paperName =
      ui.pdf.paper === 'thermal57'
        ? 'Térmica portátil 57 mm'
        : ui.pdf.paper === 'letter'
          ? 'Carta (215.9 × 279.4 mm)'
          : 'A4 (210 × 297 mm)';

    var tplName = isThermal
      ? '1 etiqueta por corte'
      : ui.pdf.template === '3x7'
        ? 'Grilla 3 × 7'
        : ui.pdf.template === '1x1'
          ? 'Etiqueta Grande Individual'
          : 'Grilla 2 × 4';

    return (
      '<div class="paper-sheet' +
      (ui.pdf.paper === 'letter' ? ' is-letter' : isThermal ? ' is-thermal57' : '') +
      '">' +
      '<div class="paper-sheet__meta">' +
      '<span><strong>BoxHome</strong> · Etiquetas</span>' +
      '<span>' +
      esc(paperName) +
      ' · ' +
      esc(tplName) +
      (totalLabels ? ' · ' + totalLabels + (totalLabels === 1 ? ' etiqueta' : ' etiquetas') : '') +
      '</span>' +
      '</div>' +
      (selectedBoxes.length
        ? '<div class="' + gridClass + '">' + labelsHtml + '</div>'
        : '<div class="muted" style="padding:40px;text-align:center">Seleccioná al menos una caja activa para generar la vista previa.</div>') +
      '</div>'
    );
  }

  function syncPrintSheet() {
    var root = document.getElementById('print-sheet-root');
    if (root) {
      root.innerHTML = renderPdfSheetInner();
    }
  }

  function filterBoxes(boxes, almFilter, rawQuery) {
    var q = Data.stripDiacritics(rawQuery || '').trim();
    var qNum = q.replace(/^#/, '');

    return boxes.filter(function (b) {
      if (almFilter && String(b.id_almacen) !== String(almFilter)) return false;
      if (!q) return true;
      var alm = Data.getAlmacenById(b.id_almacen);
      return (
        Data.stripDiacritics(b.nombre).indexOf(q) !== -1 ||
        (alm && Data.stripDiacritics(alm.ubicacion).indexOf(q) !== -1) ||
        ('#' + b.id_caja).indexOf(q) !== -1 ||
        (/^\d+$/.test(qNum) && String(b.id_caja).indexOf(qNum) !== -1)
      );
    });
  }

  function buildAlmacenFilterOptionsHtml(almacenes, selectedId) {
    return ['<option value="">Todos los almacenes</option>']
      .concat(
        almacenes.map(function (a) {
          var sel = String(selectedId || '') === String(a.id_almacen) ? ' selected' : '';
          return '<option value="' + a.id_almacen + '"' + sel + '>' + esc(a.ubicacion) + '</option>';
        })
      )
      .join('');
  }

  function getFilteredPdfBoxes() {
    return filterBoxes(Data.getActiveCajas(), ui.pdf.filterAlmacen, ui.pdf.filterQuery);
  }

  function hasPdfBoxFilter() {
    return Boolean(ui.pdf.filterAlmacen || (ui.pdf.filterQuery && ui.pdf.filterQuery.trim()));
  }

  function getPdfSelectionSummaryText() {
    var selectedBoxes = getSelectedActivePdfBoxes();
    var totalLabels = selectedBoxes.reduce(function (acc, b) {
      return acc + getPdfCopies(b.id_caja);
    }, 0);
    var base = !selectedBoxes.length
      ? 'Ninguna caja seleccionada'
      : selectedBoxes.length +
        (selectedBoxes.length === 1 ? ' caja' : ' cajas') +
        ' · ' +
        totalLabels +
        (totalLabels === 1 ? ' etiqueta a imprimir' : ' etiquetas a imprimir');
    if (hasPdfBoxFilter()) {
      var visibleCount = getFilteredPdfBoxes().length;
      base += ' · ' + visibleCount + (visibleCount === 1 ? ' visible' : ' visibles');
    }
    return base;
  }

  function renderPdfBoxListHtml() {
    var filteredBoxes = getFilteredPdfBoxes();
    if (!filteredBoxes.length) {
      return '<div class="small muted move-box-empty">No hay cajas que coincidan con ese filtro.</div>';
    }

    return filteredBoxes
      .map(function (b) {
        var checked = ui.pdf.selectedBoxIds.indexOf(b.id_caja) !== -1;
        var copies = getPdfCopies(b.id_caja);
        var alm = Data.getAlmacenById(b.id_almacen);
        return (
          '<div class="pdf-box-row' + (checked ? ' is-selected' : '') + '">' +
          '<label class="pdf-box-row__check">' +
          '<input type="checkbox" data-pdf-box="' + b.id_caja + '"' + (checked ? ' checked' : '') + '>' +
          '<span class="pill pill--id">#' + b.id_caja + '</span>' +
          '<span class="pdf-box-row__text">' +
          '<strong>' + esc(b.nombre) + '</strong>' +
          '<span class="small muted">' + esc(alm ? alm.ubicacion : '') + '</span>' +
          '</span>' +
          '</label>' +
          (checked
            ? '<div class="pdf-qty-stepper" aria-label="Copias para Caja #' + b.id_caja + '">' +
              '<button type="button" class="pdf-qty-btn" data-action="pdf-qty-dec" data-id="' + b.id_caja + '" title="Quitar una copia"' + (copies <= 1 ? ' disabled' : '') + '>−</button>' +
              '<input type="number" class="pdf-qty-input mono" data-pdf-qty="' + b.id_caja + '" min="1" max="50" value="' + copies + '" aria-label="Cantidad de etiquetas para Caja #' + b.id_caja + '">' +
              '<button type="button" class="pdf-qty-btn" data-action="pdf-qty-inc" data-id="' + b.id_caja + '" title="Agregar otra copia"' + (copies >= 50 ? ' disabled' : '') + '>+</button>' +
              '</div>'
            : '') +
          '</div>'
        );
      })
      .join('');
  }

  function refreshPdfBoxList() {
    var list = document.getElementById('pdf-box-list');
    if (list) {
      var prevScroll = list.scrollTop;
      list.innerHTML = renderPdfBoxListHtml();
      list.scrollTop = prevScroll;
    }
    var summary = document.getElementById('pdf-selection-summary');
    if (summary) {
      summary.textContent = getPdfSelectionSummaryText();
    }
  }

  function refreshPdfPreview() {
    var stage = document.getElementById('pdf-paper-stage');
    if (stage) {
      stage.innerHTML = renderPdfSheetInner();
    }
    var summary = document.getElementById('pdf-selection-summary');
    if (summary) {
      summary.textContent = getPdfSelectionSummaryText();
    }
    syncPrintSheet();
  }

  function viewPdfLabels() {
    var activeBoxes = Data.getActiveCajas();
    var availableAlms = Data.getActiveAlmacenes().filter(function (a) {
      return activeBoxes.some(function (b) { return b.id_almacen === a.id_almacen; });
    });
    var almOpts = buildAlmacenFilterOptionsHtml(availableAlms, ui.pdf.filterAlmacen);
    var isThermal = ui.pdf.paper === 'thermal57';

    var templateControl = isThermal
      ? '<div class="small muted" style="background:var(--slate-100);padding:9px 11px;border-radius:10px">Rollo térmico portátil de <strong>57 mm</strong> (compatible con rollos estándar 57/58 mm): imprime etiquetas continuas según la cantidad elegida por caja.</div>'
      : '<div class="field" style="margin-bottom:0">' +
        '<label for="pdf-tpl-select">Distribución en hoja</label>' +
        '<select id="pdf-tpl-select">' +
        '<option value="2x4"' + (ui.pdf.template === '2x4' ? ' selected' : '') + '>Grilla 2 × 4 (8 por hoja)</option>' +
        '<option value="3x7"' + (ui.pdf.template === '3x7' ? ' selected' : '') + '>Grilla 3 × 7 (21 por hoja)</option>' +
        '<option value="1x1"' + (ui.pdf.template === '1x1' ? ' selected' : '') + '>Etiqueta Grande Individual</option>' +
        '</select>' +
        '</div>';

    return (
      '<div class="pdf-workspace">' +
      '<aside class="card pdf-controls">' +
      '<h3 style="margin:0">Configuración PDF</h3>' +
      '<div class="field" style="margin-bottom:0">' +
      '<label for="pdf-paper-select">Tamaño de hoja / rollo</label>' +
      '<select id="pdf-paper-select">' +
      '<option value="a4"' + (ui.pdf.paper === 'a4' ? ' selected' : '') + '>A4 (210 × 297 mm)</option>' +
      '<option value="letter"' + (ui.pdf.paper === 'letter' ? ' selected' : '') + '>Carta / Letter (215.9 × 279.4 mm)</option>' +
      '<option value="thermal57"' + (ui.pdf.paper === 'thermal57' ? ' selected' : '') + '>Mini impresora térmica portátil (57 mm)</option>' +
      '</select>' +
      '</div>' +
      templateControl +
      '<div>' +
      '<div class="pdf-boxes-head">' +
      '<strong class="small">Cajas y cantidad</strong>' +
      '<div class="pdf-boxes-head__actions">' +
      '<button type="button" class="btn btn--outline btn--sm" data-action="pdf-select-all">Todas</button>' +
      '<button type="button" class="btn btn--outline btn--sm" data-action="pdf-select-none">Ninguna</button>' +
      '</div>' +
      '</div>' +
      '<div class="field pdf-filter-field">' +
      '<div class="box-filter-row">' +
      '<select id="pdf-filter-almacen" aria-label="Filtrar cajas por almacén">' + almOpts + '</select>' +
      '<input type="text" id="pdf-filter-query" placeholder="Buscar por #ID o nombre..." value="' + esc(ui.pdf.filterQuery || '') + '" aria-label="Filtrar caja por ID o nombre" autocomplete="off">' +
      '</div>' +
      '</div>' +
      '<div id="pdf-box-list" class="pdf-box-list">' +
      renderPdfBoxListHtml() +
      '</div>' +
      '<div id="pdf-selection-summary" class="small muted" style="margin-top:8px">' +
      esc(getPdfSelectionSummaryText()) +
      '</div>' +
      '</div>' +
      '<button type="button" class="btn btn--primary" data-action="print-pdf">Imprimir / Guardar PDF</button>' +
      '</aside>' +
      '<section id="pdf-paper-stage" class="paper-stage">' +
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
        context: a.descripcion || 'Espacio archivado',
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
        title: p.mostrar_cantidad ? p.nombre + ' (' + p.cantidad + ' unid.)' : p.nombre,
        context: box ? 'Dentro de Caja #' + box.id_caja + ' · ' + box.nombre : 'Caja eliminada',
        fecha_baja: p.fecha_baja,
        photoCount: p.fotos.length
      });
    });
    archived.catalogo.forEach(function (c) {
      allRows.push({
        kind: 'catalogo',
        id: c.id_catalogo,
        title: c.nombre,
        context: c.descripcion || 'Artículo del catálogo reutilizable',
        fecha_baja: c.fecha_baja,
        photoCount: 0
      });
    });

    var filtered = allRows.filter(function (r) {
      return ui.trashFilter === 'all' ? true : r.kind === ui.trashFilter;
    });

    var filters = [
      { id: 'all', label: 'Todos (' + allRows.length + ')' },
      { id: 'almacen', label: 'Almacenes (' + archived.almacenes.length + ')' },
      { id: 'caja', label: 'Cajas (' + archived.cajas.length + ')' },
      { id: 'producto', label: 'Productos (' + archived.productos.length + ')' },
      { id: 'catalogo', label: 'Catálogo (' + archived.catalogo.length + ')' }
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
              : r.kind === 'catalogo'
                ? '<span class="pill pill--emerald">Catálogo</span>'
                : '<span class="pill pill--sky">Producto</span>';
        return (
          '<div class="item-row">' +
          '<div class="item-row__info">' +
          '<div class="item-row__top">' +
          kindPill +
          '<strong>' + esc(r.title) + '</strong>' +
          (r.photoCount ? '<span class="pill pill--danger">' + iconPhoto() + '<span>Incluye ' + r.photoCount + ' foto</span></span>' : '') +
          '</div>' +
          '<div class="small muted" style="margin-top:4px">' + esc(r.context) + ' · Eliminado: ' + esc(formatShortDate(r.fecha_baja)) + '</div>' +
          '</div>' +
          '<div class="item-row__controls">' +
          '<button type="button" class="btn btn--emerald btn--sm" data-action="restore-entity" data-kind="' + r.kind + '" data-id="' + r.id + '">Restaurar</button>' +
          '<button type="button" class="btn btn--danger-outline btn--sm" data-action="confirm-purge" data-kind="' + r.kind + '" data-id="' + r.id + '" data-title="' + esc(r.title) + '" data-photos="' + r.photoCount + '">Eliminar definitivo</button>' +
          '</div>' +
          '</div>'
        );
      })
      .join('');

    var totalFilteredPhotos = filtered.reduce(function (acc, r) { return acc + Number(r.photoCount || 0); }, 0);
    var purgeAllBtnHtml = filtered.length
      ? '<button type="button" class="btn btn--danger-outline btn--sm" data-action="confirm-purge-all" data-filter="' +
        esc(ui.trashFilter) +
        '" data-count="' +
        filtered.length +
        '" data-photos="' +
        totalFilteredPhotos +
        '">' +
        iconTrash() +
        '<span>Eliminar todo (' +
        filtered.length +
        ')</span></button>'
      : '';

    return (
      '<div class="trash-toolbar">' +
      '<div class="chip-row">' + filters + '</div>' +
      purgeAllBtnHtml +
      '</div>' +
      (filtered.length
        ? '<div class="item-list">' + rowsHtml + '</div>'
        : '<div class="card"><p class="muted">La papelera está vacía en esta categoría.</p></div>')
    );
  }

  function viewSettings() {
    var st = Data.getState();
    var shareUri = 'boxhome://conectar?folder=' + st.drive.folderId;
    var shareQr = QR.toSvg(shareUri, { margin: 2 });

    return (
      '<div class="settings-grid">' +
      '<section class="card settings-card">' +
      '<div class="share-panel">' +
      '<div style="width:100%;display:flex;justify-content:space-between;align-items:center;gap:8px">' +
      '<h3 style="margin:0">Compartir inventario</h3>' +
      '<span class="pill pill--emerald">Sin crear cuentas</span>' +
      '</div>' +
      '<p class="muted small" style="margin:0">Escaneá este QR desde otro celular o compartí el enlace para que otra persona de la casa vea y actualice el mismo inventario.</p>' +
      '<div class="share-qr-box">' + shareQr + '</div>' +
      '<div class="share-link-pill mono">' + esc(shareUri) + '</div>' +
      '<button type="button" class="btn btn--primary" style="width:100%" data-action="copy-share" data-uri="' + esc(shareUri) + '">Copiar enlace de invitación</button>' +
      '</div>' +
      '</section>' +
      '<section class="card settings-card">' +
      '<div>' +
      '<div style="display:flex;justify-content:space-between;align-items:center;gap:8px;margin-bottom:14px">' +
      '<h3 style="margin:0">Carpeta en Google Drive</h3>' +
      '<span class="pill pill--emerald">' + (st.isOnline ? 'Conectada' : 'Sin red') + '</span>' +
      '</div>' +
      '<div class="settings-kv-list">' +
      '<div class="settings-kv-row"><span class="settings-kv-row__label">Carpeta</span><span class="settings-kv-row__val">' + esc(st.drive.folderName) + '</span></div>' +
      '<div class="settings-kv-row"><span class="settings-kv-row__label">Cuenta Google</span><span class="settings-kv-row__val">' + esc(st.drive.accountEmail) + '</span></div>' +
      '<div class="settings-kv-row"><span class="settings-kv-row__label">Última actualización</span><span class="settings-kv-row__val">' + esc(formatShortDate(st.drive.lastSyncAt)) + '</span></div>' +
      '</div>' +
      '</div>' +
      '<div class="settings-actions">' +
      '<button type="button" class="btn btn--outline" style="width:100%" data-action="open-picker-sim">Cambiar carpeta de Google Drive</button>' +
      '<button type="button" class="btn btn--outline" style="width:100%" data-action="open-oauth-tutorial">' +
      iconBook() +
      '<span>Tutorial: Configurar OAuth Google Drive</span>' +
      '</button>' +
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

  /* ================= MODALES & CARGA DE FOTOS ================= */

  var MAX_ITEM_PHOTOS = 8;

  var SAMPLE_PHOTO_VARIANTS = [
    { scene: 'lights', caption: 'Foto principal de ejemplo' },
    { scene: 'tools', caption: 'Detalle / vista alternativa' },
    { scene: 'christmas_box', caption: 'Etiqueta o accesorios' },
    { scene: 'warehouse', caption: 'Vista general en caja' }
  ];

  function initModalPhotoFromIds(fotos, allowMultiple) {
    ui.modalPhotoMultiple = Boolean(allowMultiple);
    ui.modalPhotos = [];
    var stCatalog = Data.getState().photosCatalog;
    var limit = ui.modalPhotoMultiple ? MAX_ITEM_PHOTOS : 1;
    (fotos || []).forEach(function (fid) {
      if (ui.modalPhotos.length >= limit) return;
      var ph = stCatalog[fid];
      if (ph) {
        ui.modalPhotos.push({ mode: 'existing', fileId: fid, data: ph });
      }
    });
  }

  function renderPhotoPickerHtml(labelText, sampleScene, allowMultiple) {
    var isMulti = allowMultiple !== undefined ? Boolean(allowMultiple) : ui.modalPhotoMultiple;
    ui.modalPhotoMultiple = isMulti;
    var list = ui.modalPhotos || [];
    var atLimit = isMulti && list.length >= MAX_ITEM_PHOTOS;

    var previewsHtml = list.length
      ? '<div class="photo-upload-list">' +
        list
          .map(function (entry, idx) {
            var ph = entry.data || {};
            var thumb = ph.dataUrl
              ? '<img src="' + esc(ph.dataUrl) + '" alt="Vista previa de foto ' + (idx + 1) + '">'
              : '<div class="photo-upload-box__svg">' + buildPhotoSceneSvg(ph.scene || sampleScene, '') + '</div>';
            var primaryBadge =
              isMulti && idx === 0
                ? '<span class="pill pill--id" title="Esta foto se muestra primero en la caja">Portada</span>'
                : '';
            var setPrimaryBtn =
              isMulti && idx > 0
                ? '<button type="button" class="btn btn--outline btn--sm" data-action="modal-primary-photo" data-idx="' +
                  idx +
                  '" title="Mostrar esta foto primero en la caja">Usar portada</button>'
                : '';
            return (
              '<div class="photo-upload-box__preview">' +
              thumb +
              '<div style="min-width:0;flex:1">' +
              '<div class="photo-upload-box__title-row">' +
              primaryBadge +
              '<span class="small" style="font-weight:600;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">' +
              esc(ph.caption || ph.filename || 'Foto adjunta') +
              '</span>' +
              '</div>' +
              '<div class="small muted">Lista para guardar</div>' +
              '</div>' +
              '<div class="photo-upload-box__row-btns">' +
              setPrimaryBtn +
              '<button type="button" class="btn btn--outline btn--sm" data-action="modal-remove-photo" data-idx="' +
              idx +
              '">Quitar</button>' +
              '</div>' +
              '</div>'
            );
          })
          .join('') +
        '</div>'
      : '';

    var labelSuffix = isMulti ? ' · ' + list.length + '/' + MAX_ITEM_PHOTOS : '';
    var multiHint = isMulti
      ? '<div class="small muted">Podés adjuntar varias fotos. En la vista predeterminada de la caja se muestra solo la primera.</div>'
      : '';
    var fileBtnLabel = isMulti ? (list.length ? 'Agregar más fotos' : 'Elegir fotos') : 'Elegir foto';

    return (
      '<div class="field">' +
      '<label>' +
      esc(labelText + labelSuffix) +
      '</label>' +
      '<div class="photo-upload-box" id="modal-photo-box" data-scene="' +
      esc(sampleScene) +
      '" data-multi="' +
      (isMulti ? '1' : '0') +
      '">' +
      previewsHtml +
      '<div class="photo-upload-box__actions">' +
      '<label class="btn btn--outline btn--sm file-input-btn' +
      (atLimit ? ' is-disabled' : '') +
      '">' +
      iconPhoto() +
      '<span>' +
      esc(fileBtnLabel) +
      '</span>' +
      '<input type="file" id="modal-photo-input" accept="image/*"' +
      (isMulti ? ' multiple' : '') +
      (atLimit ? ' disabled' : '') +
      '>' +
      '</label>' +
      '<button type="button" class="btn btn--outline btn--sm" data-action="modal-sample-photo" data-scene="' +
      esc(sampleScene) +
      '"' +
      (atLimit ? ' disabled' : '') +
      '>Usar foto de ejemplo</button>' +
      '</div>' +
      multiHint +
      '</div>' +
      '</div>'
    );
  }

  function refreshModalPhotoBox() {
    var box = document.getElementById('modal-photo-box');
    if (!box) return;
    var scene = box.getAttribute('data-scene') || 'generic';
    var isMulti = box.getAttribute('data-multi') === '1';
    var field = box.parentNode;
    var rawLbl = field.querySelector('label').textContent.replace(/\s*·\s*\d+\/\d+$/, '');
    field.outerHTML = renderPhotoPickerHtml(rawLbl, scene, isMulti);
  }

  function compressImageFile(file, callback) {
    var reader = new FileReader();
    reader.onload = function (ev) {
      var img = new Image();
      img.onload = function () {
        var maxSide = 960;
        var w = img.width;
        var h = img.height;
        if (w > maxSide || h > maxSide) {
          if (w >= h) {
            h = Math.round((h * maxSide) / w);
            w = maxSide;
          } else {
            w = Math.round((w * maxSide) / h);
            h = maxSide;
          }
        }
        var canvas = document.createElement('canvas');
        canvas.width = w;
        canvas.height = h;
        var ctx = canvas.getContext('2d');
        ctx.drawImage(img, 0, 0, w, h);
        var dataUrl = canvas.toDataURL('image/jpeg', 0.8);
        callback({
          dataUrl: dataUrl,
          filename: file.name || 'foto.jpg',
          sizeKb: Math.max(24, Math.round((dataUrl.length * 3) / 4 / 1024)),
          caption: file.name || 'Foto seleccionada'
        });
      };
      img.src = ev.target.result;
    };
    reader.readAsDataURL(file);
  }

  function resolveModalPhotoSubmitArgs() {
    var list = (ui.modalPhotos || []).slice();
    return {
      action: 'sync',
      photos: list,
      firstData: list[0] && list[0].data ? list[0].data : null
    };
  }

  function openModal(html, cardClass) {
    var card = document.getElementById('modal-card');
    card.className = 'modal-card' + (cardClass ? ' ' + cardClass : '');
    card.innerHTML = html;
    document.getElementById('modal-root').classList.remove('hidden');
  }

  function closeModal() {
    document.getElementById('modal-root').classList.add('hidden');
    var card = document.getElementById('modal-card');
    card.className = 'modal-card';
    card.innerHTML = '';
    ui.modalPhotos = [];
    ui.modalPhotoMultiple = false;
    ui.photoGallery = { ids: [], index: 0 };
    ui.itemCatalogBrowse = false;
    ui.moveModal = { itemId: null, filterAlmacen: '', filterQuery: '', selectedCajaId: null };
  }

  function openAlmacenModal(idAlmacen) {
    var alm = idAlmacen ? Data.getAlmacenById(idAlmacen) : null;
    initModalPhotoFromIds(alm ? alm.fotos : []);
    openModal(
      '<div class="modal-head"><h3>' +
        (alm ? 'Editar Almacén #' + alm.id_almacen : 'Nuevo Almacén') +
        '</h3><button type="button" class="icon-btn" data-action="close-modal">✕</button></div>' +
        '<form data-form="save-almacen" data-id="' + (alm ? alm.id_almacen : '') + '">' +
        '<div class="field"><label>Ubicación *</label><input type="text" name="ubicacion" required value="' + esc(alm ? alm.ubicacion : '') + '" placeholder="Ej: Galpón - Piso de arriba"></div>' +
        '<div class="field"><label>Descripción</label><textarea name="descripcion" rows="2" placeholder="Estantería o referencia visual...">' + esc(alm ? alm.descripcion : '') + '</textarea></div>' +
        renderPhotoPickerHtml('Foto del espacio (opcional)', 'warehouse') +
        '<div class="modal-foot">' +
        '<button type="button" class="btn btn--outline" data-action="close-modal">Cancelar</button>' +
        '<button type="submit" class="btn btn--primary">Guardar</button>' +
        '</div></form>'
    );
  }

  function openCajaModal(idCaja, defaultAlmacenId) {
    var box = idCaja ? Data.getCajaById(idCaja) : null;
    initModalPhotoFromIds(box ? box.fotos : []);
    var activeAlms = Data.getActiveAlmacenes();
    var targetAlm = box ? box.id_almacen : defaultAlmacenId || (activeAlms[0] && activeAlms[0].id_almacen);
    var almOpts = activeAlms
      .map(function (a) {
        return '<option value="' + a.id_almacen + '"' + (Number(targetAlm) === a.id_almacen ? ' selected' : '') + '>' + esc(a.ubicacion) + '</option>';
      })
      .join('');

    openModal(
      '<div class="modal-head"><h3>' +
        (box ? 'Editar / Reubicar Caja #' + box.id_caja : 'Nueva Caja') +
        '</h3><button type="button" class="icon-btn" data-action="close-modal">✕</button></div>' +
        '<form data-form="save-caja" data-id="' + (box ? box.id_caja : '') + '">' +
        '<div class="field"><label>Almacén *</label><select name="id_almacen" required>' + almOpts + '</select></div>' +
        '<div class="field"><label>Nombre de la caja *</label><input type="text" name="nombre" required value="' + esc(box ? box.nombre : '') + '" placeholder="Ej: Cosas de Navidad"></div>' +
        '<div class="field"><label>Descripción</label><textarea name="descripcion" rows="2" placeholder="Color, tapa, tamaño...">' + esc(box ? box.descripcion : '') + '</textarea></div>' +
        renderPhotoPickerHtml('Foto de la caja (opcional)', 'christmas_box') +
        '<div class="modal-foot">' +
        '<button type="button" class="btn btn--outline" data-action="close-modal">Cancelar</button>' +
        '<button type="submit" class="btn btn--primary">Guardar</button>' +
        '</div></form>'
    );
  }

  function renderItemCatalogAssistantHtml(catalogId, queryText) {
    var activeCatalog = Data.getActiveCatalogo();
    if (catalogId) {
      var linked = Data.getCatalogoById(catalogId);
      if (linked && linked.fecha_baja === null) {
        var usage = Data.getCatalogoUsage(linked.id_catalogo);
        return (
          '<div class="catalog-linked-box">' +
          '<div class="catalog-linked-box__info">' +
          '<div class="small"><strong>Vinculado al catálogo:</strong> ' + esc(linked.nombre) + '</div>' +
          '<div class="small muted">' + esc(formatCatalogUsageSummary(usage)) + (linked.descripcion ? ' · ' + esc(linked.descripcion) : '') + '</div>' +
          '</div>' +
          '<button type="button" class="btn btn--outline btn--sm" data-action="unlink-catalog">Desvincular</button>' +
          '</div>'
        );
      }
    }

    var q = String(queryText || '').trim();
    if (!ui.itemCatalogBrowse && !q) {
      return '';
    }
    var matches = ui.itemCatalogBrowse && !q ? activeCatalog : Data.searchCatalogo(q);
    if (!matches.length) {
      return ui.itemCatalogBrowse
        ? '<div class="catalog-suggestions"><div class="small muted" style="padding:8px 10px">No hay coincidencias en tu catálogo. Al guardar podés marcar "Guardar en el catálogo".</div></div>'
        : '';
    }

    var rows = matches
      .slice(0, 8)
      .map(function (c) {
        var usage = Data.getCatalogoUsage(c.id_catalogo);
        return (
          '<button type="button" class="catalog-suggestion-btn" data-action="pick-catalog-item" data-catalog-id="' + c.id_catalogo + '">' +
          '<div class="catalog-suggestion-btn__top">' +
          '<strong>' + esc(c.nombre) + '</strong>' +
          '<span class="pill pill--slate">' + esc(formatCatalogUsageSummary(usage)) + '</span>' +
          '</div>' +
          (c.descripcion ? '<div class="small muted">' + esc(c.descripcion) + '</div>' : '') +
          '</button>'
        );
      })
      .join('');

    return (
      '<div class="catalog-suggestions">' +
      '<div class="catalog-suggestions__head">' +
      '<span class="small muted">' + (ui.itemCatalogBrowse ? 'Catálogo reutilizable (tocá para usar):' : 'Coincidencias en tu catálogo:') + '</span>' +
      (ui.itemCatalogBrowse ? '<button type="button" class="catalog-link-toggle" data-action="toggle-catalog-browse">Ocultar</button>' : '') +
      '</div>' +
      rows +
      '</div>'
    );
  }

  function refreshItemCatalogAssistant() {
    var catInput = document.getElementById('item-catalog-id');
    var nameInput = document.getElementById('item-name-input');
    var mount = document.getElementById('item-catalog-assistant');
    var saveWrap = document.getElementById('item-save-catalog-wrap');
    var saveCheck = document.getElementById('item-save-catalog-check');
    var toggleBtn = document.getElementById('item-catalog-browse-btn');
    var catalogId = catInput ? catInput.value : '';

    if (mount) {
      mount.innerHTML = renderItemCatalogAssistantHtml(catalogId, nameInput ? nameInput.value : '');
    }
    if (saveWrap) {
      saveWrap.classList.toggle('hidden', Boolean(catalogId));
      if (catalogId && saveCheck) saveCheck.checked = false;
    }
    if (toggleBtn) {
      toggleBtn.classList.toggle('hidden', Boolean(catalogId));
    }
  }

  function openItemModal(idCaja, idItem) {
    var it = idItem ? Data.getItemById(idItem) : null;
    initModalPhotoFromIds(it ? it.fotos : [], true);
    ui.itemCatalogBrowse = false;

    var activeCatCount = Data.getActiveCatalogo().length;
    var linkedCat = it && it.id_catalogo ? Data.getCatalogoById(it.id_catalogo) : null;
    var initialCatalogId = linkedCat && linkedCat.fecha_baja === null ? String(linkedCat.id_catalogo) : '';
    var initialQtyVal = it && it.mostrar_cantidad ? String(it.cantidad) : '';

    openModal(
      '<div class="modal-head"><h3>' +
        (it ? 'Editar Producto' : 'Agregar Producto a Caja #' + idCaja) +
        '</h3><button type="button" class="icon-btn" data-action="close-modal">✕</button></div>' +
        '<form data-form="save-item" data-caja="' + idCaja + '" data-id="' + (it ? it.id_producto_x_caja : '') + '">' +
        '<input type="hidden" name="id_catalogo" id="item-catalog-id" value="' + esc(initialCatalogId) + '">' +
        '<div class="field">' +
        '<div class="field__label-row">' +
        '<label for="item-name-input">Nombre del producto *</label>' +
        (activeCatCount > 0
          ? '<button type="button" id="item-catalog-browse-btn" class="catalog-link-toggle' + (initialCatalogId ? ' hidden' : '') + '" data-action="toggle-catalog-browse">Elegir del catálogo (' + activeCatCount + ')</button>'
          : '') +
        '</div>' +
        '<input type="text" name="nombre" id="item-name-input" required autocomplete="off" value="' + esc(it ? it.nombre : '') + '" placeholder="Ej: Árbol de Navidad, Cable HDMI, Pilas AA...">' +
        '<div id="item-catalog-assistant">' + renderItemCatalogAssistantHtml(initialCatalogId, it ? it.nombre : '') + '</div>' +
        '</div>' +
        '<div class="field" id="item-qty-field"><label for="item-qty-input">Cantidad</label><input type="number" name="cantidad" id="item-qty-input" min="0" value="' + esc(initialQtyVal) + '" placeholder="Opcional (ej: 3 unidades)"></div>' +
        '<div class="field"><label>Notas o detalles en esta caja</label><textarea name="descripcion" id="item-desc-input" rows="2" placeholder="Medidas, estado, color...">' + esc(it ? it.descripcion : '') + '</textarea></div>' +
        renderPhotoPickerHtml('Fotos del producto (opcional)', 'lights', true) +
        '<label class="checkbox-row checkbox-row--card' + (initialCatalogId ? ' hidden' : '') + '" id="item-save-catalog-wrap">' +
        '<input type="checkbox" name="saveToCatalog" id="item-save-catalog-check">' +
        '<span><strong>Guardar en el catálogo reutilizable</strong><span class="small muted" style="display:block;font-weight:400">Opcional: para cosas que repetís en varias cajas y querés ver su total.</span></span>' +
        '</label>' +
        '<div class="modal-foot">' +
        '<button type="button" class="btn btn--outline" data-action="close-modal">Cancelar</button>' +
        '<button type="submit" class="btn btn--primary">Guardar</button>' +
        '</div></form>'
    );
  }

  function openCatalogModal(idCatalogo) {
    var cat = idCatalogo ? Data.getCatalogoById(idCatalogo) : null;
    openModal(
      '<div class="modal-head"><h3>' +
        (cat ? 'Editar artículo del catálogo' : 'Nuevo artículo reutilizable') +
        '</h3><button type="button" class="icon-btn" data-action="close-modal">✕</button></div>' +
        '<form data-form="save-catalogo" data-id="' + (cat ? cat.id_catalogo : '') + '">' +
        '<div class="field"><label>Nombre base *</label><input type="text" name="nombre" required value="' + esc(cat ? cat.nombre : '') + '" placeholder="Ej: Pilas AA recargables"></div>' +
        '<div class="field"><label>Descripción general (opcional)</label><textarea name="descripcion" rows="2" placeholder="Modelo, voltaje, medida estándar...">' + esc(cat ? cat.descripcion : '') + '</textarea></div>' +
        '<div class="modal-foot">' +
        '<button type="button" class="btn btn--outline" data-action="close-modal">Cancelar</button>' +
        '<button type="submit" class="btn btn--primary">Guardar</button>' +
        '</div></form>'
    );
  }

  function openCatalogDetailModal(idCatalogo) {
    var cat = Data.getCatalogoById(idCatalogo);
    if (!cat) return;
    var usage = Data.getCatalogoUsage(cat.id_catalogo);
    var rowsHtml = usage.boxes
      .map(function (m) {
        var qtyTxt = m.item.mostrar_cantidad ? m.item.cantidad + ' unid.' : 'Registrado';
        return (
          '<div class="search-result-row">' +
          '<div>' +
          '<div><span class="pill pill--id">#' + m.box.id_caja + '</span> <strong>' + esc(m.box.nombre) + '</strong> · <span class="small">' + esc(qtyTxt) + '</span></div>' +
          '<div class="small muted" style="margin-top:3px">' + esc(m.almacen ? m.almacen.ubicacion : '') + (m.item.descripcion ? ' · ' + esc(m.item.descripcion) : '') + '</div>' +
          '</div>' +
          '<button type="button" class="btn btn--dark btn--sm" data-action="open-caja" data-id="' + m.box.id_caja + '">Abrir caja →</button>' +
          '</div>'
        );
      })
      .join('');

    openModal(
      '<div class="modal-head"><h3>' + esc(cat.nombre) + '</h3><button type="button" class="icon-btn" data-action="close-modal">✕</button></div>' +
        '<div style="display:flex;align-items:center;gap:8px;flex-wrap:wrap;margin-bottom:10px">' +
        '<span class="pill pill--sky">Catálogo reutilizable</span>' +
        '<span class="pill pill--id">' + esc(formatCatalogUsageSummary(usage)) + '</span>' +
        '</div>' +
        (cat.descripcion ? '<p class="small muted" style="margin:0 0 14px">' + esc(cat.descripcion) + '</p>' : '') +
        (rowsHtml
          ? '<div class="small" style="font-weight:600;margin-bottom:8px">Ubicaciones en tu inventario:</div><div style="display:flex;flex-direction:column;gap:8px">' + rowsHtml + '</div>'
          : '<p class="muted small">Actualmente no hay cajas activas vinculadas a este artículo.</p>') +
        '<div class="modal-foot">' +
        '<button type="button" class="btn btn--outline" data-action="edit-catalogo" data-id="' + cat.id_catalogo + '">Editar catálogo</button>' +
        '<button type="button" class="btn btn--dark" data-action="close-modal">Cerrar</button>' +
        '</div>'
    );
  }

  function getFilteredMoveBoxes() {
    var it = ui.moveModal.itemId ? Data.getItemById(ui.moveModal.itemId) : null;
    if (!it) return [];
    var candidates = Data.getActiveCajas().filter(function (b) {
      return b.id_caja !== it.id_caja;
    });
    return filterBoxes(candidates, ui.moveModal.filterAlmacen, ui.moveModal.filterQuery);
  }

  function renderMoveBoxListHtml() {
    var filtered = getFilteredMoveBoxes();
    var hasSelected = filtered.some(function (b) {
      return Number(b.id_caja) === Number(ui.moveModal.selectedCajaId);
    });
    if (!hasSelected) {
      ui.moveModal.selectedCajaId = filtered.length ? filtered[0].id_caja : null;
    }

    var targetInput = document.getElementById('move-target-input');
    if (targetInput) {
      targetInput.value = ui.moveModal.selectedCajaId ? String(ui.moveModal.selectedCajaId) : '';
    }
    var submitBtn = document.getElementById('move-submit-btn');
    if (submitBtn) {
      submitBtn.disabled = !ui.moveModal.selectedCajaId;
    }

    if (!filtered.length) {
      return '<div class="small muted move-box-empty">No hay cajas destino que coincidan con ese filtro.</div>';
    }

    return filtered
      .map(function (b) {
        var alm = Data.getAlmacenById(b.id_almacen);
        var selected = Number(b.id_caja) === Number(ui.moveModal.selectedCajaId);
        return (
          '<button type="button" class="move-box-option' +
          (selected ? ' is-selected' : '') +
          '" data-action="select-move-box" data-id="' +
          b.id_caja +
          '">' +
          '<div class="move-box-option__main">' +
          '<span class="pill pill--id">#' +
          b.id_caja +
          '</span>' +
          '<div class="move-box-option__text">' +
          '<strong>' +
          esc(b.nombre) +
          '</strong>' +
          '<span class="small muted">' +
          esc(alm ? alm.ubicacion : '') +
          '</span>' +
          '</div>' +
          '</div>' +
          (selected ? '<span class="move-box-option__check" aria-hidden="true">✓</span>' : '') +
          '</button>'
        );
      })
      .join('');
  }

  function refreshMoveBoxList() {
    var mount = document.getElementById('move-box-list');
    if (mount) {
      mount.innerHTML = renderMoveBoxListHtml();
    }
  }

  function openMoveItemModal(idItem) {
    var it = Data.getItemById(idItem);
    if (!it) return;
    var otherBoxes = Data.getActiveCajas().filter(function (c) { return c.id_caja !== it.id_caja; });
    if (!otherBoxes.length) {
      showToast('Creá otra caja activa primero para poder mover este producto.', 'error');
      return;
    }

    ui.moveModal = {
      itemId: it.id_producto_x_caja,
      filterAlmacen: '',
      filterQuery: '',
      selectedCajaId: otherBoxes[0].id_caja
    };

    var availableAlms = Data.getActiveAlmacenes().filter(function (a) {
      return otherBoxes.some(function (b) { return b.id_almacen === a.id_almacen; });
    });
    var almOpts = buildAlmacenFilterOptionsHtml(availableAlms, '');

    var askQty = Boolean(it.mostrar_cantidad && it.cantidad > 1);
    var productLabel = it.mostrar_cantidad ? it.nombre + ' (actual: ' + it.cantidad + ' unid.)' : it.nombre;
    var qtyControlHtml = askQty
      ? '<div class="field"><label>Cantidad a mover (1–' + it.cantidad + ') *</label><input type="number" name="qty" min="1" max="' + it.cantidad + '" value="' + it.cantidad + '" required></div>'
      : '<input type="hidden" name="qty" value="' + (it.cantidad || 1) + '">';

    openModal(
      '<div class="modal-head"><h3>' + (askQty ? 'Mover unidades a otra caja' : 'Mover producto a otra caja') + '</h3><button type="button" class="icon-btn" data-action="close-modal">✕</button></div>' +
        '<form data-form="move-item" data-id="' + it.id_producto_x_caja + '">' +
        '<input type="hidden" name="target_caja" id="move-target-input" value="' + esc(ui.moveModal.selectedCajaId) + '">' +
        '<div class="field"><label>Producto</label><input type="text" disabled value="' + esc(productLabel) + '"></div>' +
        '<div class="field">' +
        '<label>Filtrar caja destino</label>' +
        '<div class="box-filter-row">' +
        '<select id="move-filter-almacen" aria-label="Filtrar por almacén">' + almOpts + '</select>' +
        '<input type="text" id="move-filter-query" placeholder="Buscar por #ID o nombre..." aria-label="Filtrar caja por ID o nombre" autocomplete="off">' +
        '</div>' +
        '</div>' +
        '<div class="field">' +
        '<label>Caja destino *</label>' +
        '<div id="move-box-list" class="move-box-list">' + renderMoveBoxListHtml() + '</div>' +
        '</div>' +
        qtyControlHtml +
        '<div class="modal-foot">' +
        '<button type="button" class="btn btn--outline" data-action="close-modal">Cancelar</button>' +
        '<button type="submit" id="move-submit-btn" class="btn btn--primary">' + (askQty ? 'Mover unidades' : 'Mover producto') + '</button>' +
        '</div></form>'
    );
  }

  function renderPhotoMediaHtml(ph, fullScreen) {
    if (ph.dataUrl) {
      return '<img src="' + esc(ph.dataUrl) + '" alt="' + esc(ph.caption) + '" class="' + (fullScreen ? 'photo-lightbox__media' : 'photo-modal__media') + '">';
    }
    return buildPhotoSceneSvg(ph.scene, ph.caption);
  }

  function renderPhotoGalleryThumbsHtml(ids, activeIdx) {
    if (!ids || ids.length <= 1) return '';
    var catalog = Data.getState().photosCatalog;
    return (
      '<div class="photo-modal__thumbs" role="list" aria-label="Fotos adjuntas">' +
      ids
        .map(function (fid, idx) {
          var ph = catalog[fid];
          if (!ph) return '';
          var media = ph.dataUrl
            ? '<img src="' + esc(ph.dataUrl) + '" alt="Miniatura ' + (idx + 1) + '">'
            : buildPhotoSceneSvg(ph.scene, '');
          return (
            '<button type="button" class="photo-modal__thumb' +
            (idx === activeIdx ? ' is-active' : '') +
            '" data-action="gallery-select" data-idx="' +
            idx +
            '" title="Ver foto ' +
            (idx + 1) +
            ' de ' +
            ids.length +
            '">' +
            media +
            '</button>'
          );
        })
        .join('') +
      '</div>'
    );
  }

  function renderCurrentPhotoModal() {
    var gallery = ui.photoGallery || { ids: [], index: 0 };
    if (!gallery.ids.length) return;
    var idx = Math.max(0, Math.min(gallery.ids.length - 1, gallery.index || 0));
    gallery.index = idx;
    var fid = gallery.ids[idx];

    var res = Data.downloadPhotoOnDemand(fid);
    if (!res.ok) {
      showToast(res.message, 'error');
      return;
    }
    var ph = res.photo;
    renderChrome();
    renderSyncDrawer();

    var total = gallery.ids.length;
    var titleText = total > 1 ? 'Fotos (' + (idx + 1) + ' de ' + total + ')' : 'Foto';
    var navBtnsHtml =
      total > 1
        ? '<div class="photo-modal__nav">' +
          '<button type="button" class="btn btn--outline btn--sm" data-action="gallery-step" data-delta="-1" aria-label="Foto anterior">← Anterior</button>' +
          '<button type="button" class="btn btn--outline btn--sm" data-action="gallery-step" data-delta="1" aria-label="Siguiente foto">Siguiente →</button>' +
          '</div>'
        : '';

    openModal(
      '<div class="modal-head"><h3>' +
        esc(titleText) +
        '</h3><button type="button" class="icon-btn" data-action="close-modal">✕</button></div>' +
        '<div class="photo-modal__frame">' +
        renderPhotoMediaHtml(ph, false) +
        '</div>' +
        '<div class="photo-modal__meta-row">' +
        '<div class="small muted photo-modal__caption">' +
        esc(ph.caption) +
        '</div>' +
        navBtnsHtml +
        '</div>' +
        renderPhotoGalleryThumbsHtml(gallery.ids, idx) +
        '<div class="modal-foot">' +
        '<button type="button" class="btn btn--outline" data-action="fullscreen-photo" data-fid="' +
        esc(ph.fileId) +
        '">' +
        iconExpand() +
        '<span>Pantalla completa</span></button>' +
        '<button type="button" class="btn btn--dark" data-action="close-modal">Cerrar</button>' +
        '</div>'
    );
  }

  function openPhotoModal(fileId, galleryIds) {
    var catalog = Data.getState().photosCatalog;
    var validList = Array.isArray(galleryIds) && galleryIds.length ? galleryIds.slice() : [fileId];
    validList = validList.filter(function (id) {
      return Boolean(catalog[id]);
    });
    if (!validList.length) {
      showToast('Foto no disponible.', 'error');
      return;
    }
    var startIdx = validList.indexOf(fileId);
    ui.photoGallery = {
      ids: validList,
      index: startIdx !== -1 ? startIdx : 0
    };
    renderCurrentPhotoModal();
  }

  function stepPhotoGallery(delta, updateFullscreen) {
    var gallery = ui.photoGallery;
    if (!gallery || gallery.ids.length <= 1) return;
    var total = gallery.ids.length;
    gallery.index = ((gallery.index + delta) % total + total) % total;
    var nextFid = gallery.ids[gallery.index];
    if (updateFullscreen) {
      var res = Data.downloadPhotoOnDemand(nextFid);
      if (res.ok) {
        renderChrome();
        renderSyncDrawer();
        openPhotoFullscreen(nextFid);
      }
      var mr = document.getElementById('modal-root');
      if (mr && !mr.classList.contains('hidden')) {
        renderCurrentPhotoModal();
      }
    } else {
      renderCurrentPhotoModal();
    }
  }

  function openPhotoFullscreen(fileId) {
    var ph = Data.getState().photosCatalog[fileId];
    if (!ph) return;
    var box = document.getElementById('photo-lightbox');
    if (!box) return;
    var gallery = ui.photoGallery;
    var hasMulti = gallery && gallery.ids.length > 1;
    var idx = hasMulti ? gallery.ids.indexOf(fileId) : -1;
    if (hasMulti && idx !== -1) gallery.index = idx;
    var counter = hasMulti && idx !== -1 ? 'Foto ' + (idx + 1) + ' de ' + gallery.ids.length + ' · ' : '';
    var navHtml = hasMulti
      ? '<button type="button" class="btn btn--outline btn--sm" data-action="fullscreen-step" data-delta="-1" aria-label="Foto anterior">←</button>' +
        '<button type="button" class="btn btn--outline btn--sm" data-action="fullscreen-step" data-delta="1" aria-label="Siguiente foto">→</button>'
      : '';

    box.innerHTML =
      '<div class="photo-lightbox__bar">' +
      '<div class="photo-lightbox__caption">' +
      esc(counter + (ph.caption || ph.filename || 'Foto')) +
      '</div>' +
      '<div class="photo-lightbox__actions">' +
      navHtml +
      '<button type="button" class="btn btn--outline btn--sm" data-action="close-fullscreen-photo">Salir de pantalla completa ✕</button>' +
      '</div>' +
      '</div>' +
      '<div class="photo-lightbox__stage" data-action="close-fullscreen-photo">' +
      '<div class="photo-lightbox__content">' +
      renderPhotoMediaHtml(ph, true) +
      '</div>' +
      '</div>';
    box.classList.remove('hidden');
  }

  function closePhotoFullscreen() {
    var box = document.getElementById('photo-lightbox');
    if (!box) return;
    box.classList.add('hidden');
    box.innerHTML = '';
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
      (title
        ? '<text x="320" y="308" text-anchor="middle" font-family="Fira Sans, sans-serif" font-size="18" font-weight="700" fill="#334155">' +
          esc(title) +
          '</text>'
        : '') +
      '</svg>'
    );
  }

  function openPurgeConfirmModal(kind, id, title, photoCount) {
    openModal(
      '<div class="modal-head"><h3>Eliminar definitivamente</h3><button type="button" class="icon-btn" data-action="close-modal">✕</button></div>' +
        '<p style="margin-top:0">¿Confirmás eliminar definitivamente <strong>' + esc(title) + '</strong>?</p>' +
        '<div class="archived-banner" style="margin-bottom:0">' +
        '<div class="small">Esta acción no se puede deshacer: eliminará el elemento' +
        (Number(photoCount) > 0 ? ' y sus <strong>' + photoCount + ' foto(s) asociadas</strong>.' : '.') +
        '</div></div>' +
        '<div class="modal-foot">' +
        '<button type="button" class="btn btn--outline" data-action="close-modal">Cancelar</button>' +
        '<button type="button" class="btn btn--danger" data-action="execute-purge" data-kind="' + esc(kind) + '" data-id="' + esc(id) + '">Sí, eliminar definitivamente</button>' +
        '</div>'
    );
  }

  function openPurgeAllConfirmModal(filterKind, itemCount, photoCount) {
    var scopeLabels = {
      all: 'toda la papelera',
      almacen: 'todos los almacenes en papelera',
      caja: 'todas las cajas en papelera',
      producto: 'todos los productos en papelera',
      catalogo: 'todos los artículos del catálogo en papelera'
    };
    var scopeTxt = scopeLabels[filterKind] || 'los elementos visibles';
    openModal(
      '<div class="modal-head"><h3>Eliminar todo definitivamente</h3><button type="button" class="icon-btn" data-action="close-modal">✕</button></div>' +
        '<p style="margin-top:0">¿Confirmás vaciar <strong>' + esc(scopeTxt) + '</strong> (' + Number(itemCount) + (Number(itemCount) === 1 ? ' elemento' : ' elementos') + ')?</p>' +
        '<div class="archived-banner" style="margin-bottom:0">' +
        '<div class="small">Esta acción no se puede deshacer: eliminará permanentemente los registros seleccionados' +
        (Number(photoCount) > 0 ? ' y sus <strong>' + photoCount + ' foto(s) asociadas</strong> en Google Drive.' : '.') +
        '</div></div>' +
        '<div class="modal-foot">' +
        '<button type="button" class="btn btn--outline" data-action="close-modal">Cancelar</button>' +
        '<button type="button" class="btn btn--danger" data-action="execute-purge-all" data-filter="' + esc(filterKind) + '">Sí, eliminar todo</button>' +
        '</div>'
    );
  }

  var OAUTH_GUIDE_GITHUB_URL = 'https://github.com/Tiago-Pujia/BoxHome/blob/develop/docs/google_drive_oauth.md';

  function oauthConsoleLink(url, label) {
    return (
      '<a class="oauth-inline-link" href="' +
      esc(url) +
      '" target="_blank" rel="noopener noreferrer">' +
      esc(label) +
      ' ↗</a>'
    );
  }

  var OAUTH_TUTORIAL_STEPS = [
    {
      tab: '1. Proyecto y APIs',
      title: 'Crear proyecto y habilitar Drive + Picker',
      route: 'Menú (☰) → Productos → APIs y servicios → Biblioteca',
      urlPath: '/apis/library',
      consoleUrl: 'https://console.cloud.google.com/apis/library',
      consoleLabel: 'Abrir Biblioteca de APIs ↗',
      bullets: [
        'Ingresá a ' + oauthConsoleLink('https://console.cloud.google.com/', 'Google Cloud Console') + ' y creá o elegí un proyecto (ej. <code>BoxHome</code>).',
        'Buscá ' + oauthConsoleLink('https://console.cloud.google.com/apis/library/drive.googleapis.com', 'Google Drive API') + ' y presioná <strong>Habilitar</strong>.',
        'Buscá ' + oauthConsoleLink('https://console.cloud.google.com/apis/library/picker.googleapis.com', 'Google Picker API') + ' y presioná <strong>Habilitar</strong> (permite autorizar carpetas compartidas entre cuentas Google distintas).'
      ],
      tip: 'Si una API ya estaba activa, vas a ver el estado "API habilitada" en lugar del botón Habilitar.'
    },
    {
      tab: '2. Marca',
      title: 'Configurar Información de la marca',
      route: 'APIs y servicios → Pantalla de consentimiento de OAuth → Información de la marca',
      urlPath: '/auth/branding',
      consoleUrl: 'https://console.cloud.google.com/auth/branding',
      consoleLabel: 'Abrir Información de la marca ↗',
      bullets: [
        'Completá <strong>Nombre de la aplicación</strong> (<code>BoxHome</code>), <strong>Correo electrónico de asistencia al usuario</strong> y subí el <strong>Logotipo de la app</strong>.',
        'En <strong>Dominio de la app</strong>, cargá la página principal, <strong>Política de Privacidad</strong>, <strong>Condiciones del Servicio</strong> y los <strong>Dominios autorizados</strong>.',
        'Agregá tu correo en <strong>Información de contacto del desarrollador</strong> y tocá <strong>Guardar</strong>.'
      ],
      tip: 'La entrada clásica "Pantalla de consentimiento de OAuth" redirige directo a ' + oauthConsoleLink('https://console.cloud.google.com/auth/overview', 'Google Auth Platform') + '.'
    },
    {
      tab: '3. Permisos',
      title: 'Elegir el permiso no sensible drive.file',
      route: 'Google Auth Platform → Acceso a los datos → Agregar o quitar permisos',
      urlPath: '/auth/scopes',
      consoleUrl: 'https://console.cloud.google.com/auth/scopes',
      consoleLabel: 'Abrir Acceso a los datos ↗',
      bullets: [
        'Tocá <strong>Agregar o quitar permisos</strong> y filtrá la tabla por ' + oauthConsoleLink('https://console.cloud.google.com/apis/library/drive.googleapis.com', 'Google Drive API') + '.',
        'Marcá únicamente <code>.../auth/drive.file</code> (aparece sin ícono de candado, bajo <strong>Tus permisos no sensibles</strong>).',
        'Si querés mostrar el correo conectado, sumá <code>openid</code> / <code>email</code> y guardá con <strong>Actualizar</strong> → <strong>Save</strong>.'
      ],
      tip: 'Nunca marques .../auth/drive (con candado): es un alcance restringido que exige auditoría paga de seguridad.'
    },
    {
      tab: '4. Público',
      title: 'Elegir modo Prueba o En producción',
      route: 'Google Auth Platform → Público y Centro de verificación',
      urlPath: '/auth/audience',
      consoleUrl: 'https://console.cloud.google.com/auth/audience',
      consoleLabel: 'Abrir Público ↗',
      bullets: [
        'Dejá <strong>Tipo de usuario</strong> configurado en <strong>Usuarios externos</strong>.',
        'En modo <strong>Prueba</strong> (uso personal/familiar), agregá los correos en <em>Usuarios de prueba</em> (límite 100; los tokens caducan cada <strong>7 días</strong>).',
        'Para uso general en GitHub Releases, pasá a <strong>En producción</strong> y completá el ' + oauthConsoleLink('https://console.cloud.google.com/auth/verification', 'Centro de verificación') + ' (<em>Branding</em> + <em>Data access</em>).'
      ],
      tip: 'Como drive.file es no sensible, pasar a producción es gratuito y no requiere auditoría CASA.'
    },
    {
      tab: '5. Clientes',
      title: 'Crear IDs de cliente OAuth por plataforma',
      route: 'Google Auth Platform → Clientes → + Crear cliente',
      urlPath: '/auth/clients/create',
      consoleUrl: 'https://console.cloud.google.com/auth/clients/create',
      consoleLabel: 'Abrir Crear cliente ↗',
      bullets: [
        '<strong>Android:</strong> elegí tipo <strong>Android</strong>, cargá tu <em>Nombre del paquete</em> (<code>applicationId</code>) y la huella <strong>SHA-1</strong> (<code>keytool -list -v</code>).',
        '<strong>Windows / Linux:</strong> elegí <strong>App de escritorio</strong> (flujo OAuth 2.0 + PKCE con loopback <code>127.0.0.1</code>).',
        '<strong>Google Picker web:</strong> creá un cliente <strong>Aplicación web</strong> y una <strong>Clave de API</strong> en ' + oauthConsoleLink('https://console.cloud.google.com/apis/credentials', 'Credenciales') + ' restringida a <em>Google Picker API</em>.'
      ],
      tip: 'No subas client_secret, API keys ni archivos .jks/.keystore al repositorio Git.'
    }
  ];

  function renderOauthTutorialModalHtml() {
    var total = OAUTH_TUTORIAL_STEPS.length;
    var stepIdx = Math.max(0, Math.min(total - 1, Number(ui.oauthTutorialStep) || 0));
    ui.oauthTutorialStep = stepIdx;
    var step = OAUTH_TUTORIAL_STEPS[stepIdx];

    var tabsHtml = OAUTH_TUTORIAL_STEPS
      .map(function (s, idx) {
        var active = idx === stepIdx;
        return (
          '<button type="button" role="tab" aria-selected="' +
          (active ? 'true' : 'false') +
          '" class="oauth-tab' +
          (active ? ' is-active' : '') +
          '" data-action="oauth-tutorial-tab" data-step="' +
          idx +
          '">' +
          esc(s.tab) +
          '</button>'
        );
      })
      .join('');

    var bulletsHtml = step.bullets
      .map(function (item) {
        return '<li>' + item + '</li>';
      })
      .join('');

    var navNextBtn =
      stepIdx < total - 1
        ? '<button type="button" class="btn btn--primary btn--sm" data-action="oauth-tutorial-next">Siguiente →</button>'
        : '<button type="button" class="btn btn--dark btn--sm" data-action="close-modal">Finalizar</button>';

    return (
      '<div class="modal-head">' +
      '<div>' +
      '<h3>Configurar OAuth en Google Drive</h3>' +
      '<div class="small muted" style="margin-top:2px">Tutorial rápido en ' + total + ' pasos para conectar tu nube</div>' +
      '</div>' +
      '<button type="button" class="icon-btn" data-action="close-modal" aria-label="Cerrar">✕</button>' +
      '</div>' +
      '<div class="oauth-tabs" role="tablist" aria-label="Pasos de configuración OAuth">' +
      tabsHtml +
      '</div>' +
      '<div class="oauth-step-panel" role="tabpanel">' +
      '<div class="oauth-step-panel__head">' +
      '<span class="pill pill--id">Paso ' + (stepIdx + 1) + ' de ' + total + '</span>' +
      '<a class="btn btn--outline btn--sm" href="' + esc(step.consoleUrl) + '" target="_blank" rel="noopener noreferrer">' +
      esc(step.consoleLabel) +
      '</a>' +
      '</div>' +
      '<h4 class="oauth-step-panel__title">' + esc(step.title) + '</h4>' +
      '<div class="oauth-route-box">' +
      '<span class="small muted">Ruta:</span> <strong>' + esc(step.route) + '</strong> ' +
      '<code class="mono">' + esc(step.urlPath) + '</code>' +
      '</div>' +
      '<ol class="oauth-step-list">' +
      bulletsHtml +
      '</ol>' +
      '<div class="oauth-step-tip small">' + step.tip + '</div>' +
      '</div>' +
      '<div class="oauth-modal__foot">' +
      '<a class="btn btn--outline btn--sm" href="' + esc(OAUTH_GUIDE_GITHUB_URL) + '" target="_blank" rel="noopener noreferrer">Ver guía detallada en GitHub ↗</a>' +
      '<div class="oauth-modal__nav">' +
      '<button type="button" class="btn btn--outline btn--sm" data-action="oauth-tutorial-prev"' +
      (stepIdx === 0 ? ' disabled' : '') +
      '>← Anterior</button>' +
      navNextBtn +
      '</div>' +
      '</div>'
    );
  }

  function openOauthTutorialModal(stepIdx) {
    if (typeof stepIdx === 'number') {
      ui.oauthTutorialStep = stepIdx;
    }
    var card = document.getElementById('modal-card');
    openModal(renderOauthTutorialModalHtml(), 'modal-card--wide');
    if (card) card.scrollTop = 0;
  }

  function openDeepLinkConnectModal(folderId) {
    openModal(
      '<div class="modal-head"><h3>Vincular inventario compartido</h3><button type="button" class="icon-btn" data-action="close-modal">✕</button></div>' +
        '<p class="muted small" style="margin-top:0">Se detectó una invitación para conectarte a la carpeta compartida del hogar.</p>' +
        '<p class="small">Al aceptar, este dispositivo podrá ver y actualizar el inventario con tu cuenta de Google Drive.</p>' +
        '<div class="modal-foot">' +
        '<button type="button" class="btn btn--outline" data-action="close-modal">Cancelar</button>' +
        '<button type="button" class="btn btn--primary" data-action="confirm-link-folder" data-folder="' + esc(folderId) + '">Conectar dispositivo</button>' +
        '</div>'
    );
  }

  function handleDeepLink(uri) {
    var parsed = Data.resolveDeepLink(uri);
    if (!parsed) {
      showToast('Enlace no reconocido. Probá con un número de caja como #14.', 'error');
      return;
    }
    if (parsed.type === 'caja') {
      var box = Data.getCajaById(parsed.id_caja);
      if (!box) {
        showToast('No existe la Caja #' + parsed.id_caja + '.', 'error');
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
    if (act === 'modal-remove-photo') {
      var rmIdx = Number(actionBtn.getAttribute('data-idx'));
      if (Number.isFinite(rmIdx) && rmIdx >= 0 && rmIdx < ui.modalPhotos.length) {
        ui.modalPhotos.splice(rmIdx, 1);
      } else {
        ui.modalPhotos = [];
      }
      refreshModalPhotoBox();
      return;
    }
    if (act === 'modal-primary-photo') {
      var pIdx = Number(actionBtn.getAttribute('data-idx'));
      if (Number.isFinite(pIdx) && pIdx > 0 && pIdx < ui.modalPhotos.length) {
        var picked = ui.modalPhotos.splice(pIdx, 1)[0];
        ui.modalPhotos.unshift(picked);
        refreshModalPhotoBox();
      }
      return;
    }
    if (act === 'modal-sample-photo') {
      var scene = actionBtn.getAttribute('data-scene') || 'generic';
      if (ui.modalPhotoMultiple) {
        if (ui.modalPhotos.length >= MAX_ITEM_PHOTOS) {
          showToast('Máximo ' + MAX_ITEM_PHOTOS + ' fotos por producto.', 'error');
          return;
        }
        var variant = SAMPLE_PHOTO_VARIANTS[ui.modalPhotos.length % SAMPLE_PHOTO_VARIANTS.length];
        ui.modalPhotos.push({
          mode: 'sample',
          fileId: null,
          data: {
            scene: variant.scene,
            caption: variant.caption + ' (#' + (ui.modalPhotos.length + 1) + ')'
          }
        });
      } else {
        ui.modalPhotos = [
          {
            mode: 'sample',
            fileId: null,
            data: { scene: scene, caption: 'Foto de ejemplo adjunta' }
          }
        ];
      }
      refreshModalPhotoBox();
      return;
    }

    if (act === 'switch-home-tab') {
      ui.homeTab = actionBtn.getAttribute('data-tab') || 'almacenes';
      renderMain();
      return;
    }

    if (act === 'open-almacen') {
      closeModal();
      return navigate('almacen_detail', { id_almacen: actionBtn.getAttribute('data-id') });
    }
    if (act === 'open-caja') {
      closeModal();
      return navigate('caja_detail', { id_caja: actionBtn.getAttribute('data-id') });
    }

    if (act === 'new-catalogo') return openCatalogModal(null);
    if (act === 'edit-catalogo') return openCatalogModal(actionBtn.getAttribute('data-id'));
    if (act === 'open-catalog-detail') return openCatalogDetailModal(actionBtn.getAttribute('data-id'));
    if (act === 'archive-catalogo') {
      if (archiveEntityWithUndo('catalogo', actionBtn.getAttribute('data-id'))) render();
      return;
    }

    if (act === 'toggle-catalog-browse') {
      ui.itemCatalogBrowse = !ui.itemCatalogBrowse;
      refreshItemCatalogAssistant();
      return;
    }
    if (act === 'pick-catalog-item') {
      var pickedId = actionBtn.getAttribute('data-catalog-id');
      var pickedCat = Data.getCatalogoById(pickedId);
      var catInput = document.getElementById('item-catalog-id');
      var nameInput = document.getElementById('item-name-input');
      var descInput = document.getElementById('item-desc-input');
      if (pickedCat && catInput) {
        catInput.value = String(pickedCat.id_catalogo);
        ui.itemCatalogBrowse = false;
        if (nameInput) {
          nameInput.value = pickedCat.nombre;
          nameInput.dataset.autofilled = '1';
        }
        if (descInput && !descInput.value.trim() && pickedCat.descripcion) {
          descInput.value = pickedCat.descripcion;
          descInput.dataset.autofilled = '1';
        }
        refreshItemCatalogAssistant();
      }
      return;
    }
    if (act === 'unlink-catalog') {
      var unlinkInput = document.getElementById('item-catalog-id');
      if (unlinkInput) unlinkInput.value = '';
      ui.itemCatalogBrowse = false;
      refreshItemCatalogAssistant();
      return;
    }
    if (act === 'select-move-box') {
      ui.moveModal.selectedCajaId = Number(actionBtn.getAttribute('data-id'));
      refreshMoveBoxList();
      return;
    }

    if (act === 'new-almacen') return openAlmacenModal(null);
    if (act === 'edit-almacen') return openAlmacenModal(actionBtn.getAttribute('data-id'));
    if (act === 'archive-almacen') {
      if (archiveEntityWithUndo('almacen', actionBtn.getAttribute('data-id'))) {
        navigate('almacenes');
      }
      return;
    }

    if (act === 'new-caja') return openCajaModal(null, actionBtn.getAttribute('data-almacen'));
    if (act === 'edit-caja') return openCajaModal(actionBtn.getAttribute('data-id'));
    if (act === 'archive-caja') {
      var boxToArchive = Data.getCajaById(actionBtn.getAttribute('data-id'));
      var returnAlmId = boxToArchive ? boxToArchive.id_almacen : ui.selectedAlmacenId;
      if (archiveEntityWithUndo('caja', actionBtn.getAttribute('data-id'))) {
        navigate('almacen_detail', { id_almacen: returnAlmId });
      }
      return;
    }
    if (act === 'restore-caja') {
      if (handleWriteResult(Data.restoreCaja(actionBtn.getAttribute('data-id')), 'Caja restaurada al inventario.')) {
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
      if (handleWriteResult(Data.adjustItemQty(actionBtn.getAttribute('data-id'), 1), 'Cantidad actualizada.')) render();
      return;
    }
    if (act === 'qty-dec') {
      if (handleWriteResult(Data.adjustItemQty(actionBtn.getAttribute('data-id'), -1), 'Cantidad actualizada.')) render();
      return;
    }
    if (act === 'archive-item') {
      if (archiveEntityWithUndo('item', actionBtn.getAttribute('data-id'))) render();
      return;
    }

    if (act === 'view-photo') {
      var fid = actionBtn.getAttribute('data-fid');
      var fidsAttr = actionBtn.getAttribute('data-fids');
      var fids = fidsAttr ? fidsAttr.split(',').filter(Boolean) : [fid];
      return openPhotoModal(fid, fids);
    }
    if (act === 'gallery-step') {
      return stepPhotoGallery(Number(actionBtn.getAttribute('data-delta')) || 1, false);
    }
    if (act === 'gallery-select') {
      var selIdx = Number(actionBtn.getAttribute('data-idx'));
      if (Number.isFinite(selIdx) && ui.photoGallery.ids[selIdx]) {
        ui.photoGallery.index = selIdx;
        renderCurrentPhotoModal();
      }
      return;
    }
    if (act === 'fullscreen-step') {
      return stepPhotoGallery(Number(actionBtn.getAttribute('data-delta')) || 1, true);
    }
    if (act === 'fullscreen-photo') return openPhotoFullscreen(actionBtn.getAttribute('data-fid'));
    if (act === 'close-fullscreen-photo') return closePhotoFullscreen();

    if (act === 'clear-search') {
      ui.searchQuery = '';
      var input = document.getElementById('home-quick-search');
      if (input) {
        input.value = '';
        input.focus();
      }
      var clearBtn = document.getElementById('home-search-clear');
      if (clearBtn) clearBtn.classList.add('hidden');
      var mount = document.getElementById('almacenes-body-mount');
      if (mount) {
        mount.innerHTML = renderAlmacenesDefaultBody();
      } else {
        renderMain();
      }
      return;
    }

    if (act === 'sim-deeplink') return handleDeepLink(actionBtn.getAttribute('data-uri'));

    if (act === 'print-single-pdf') {
      var singleBoxId = Number(actionBtn.getAttribute('data-id'));
      ui.pdf.selectedBoxIds = [singleBoxId];
      ui.pdf.filterAlmacen = '';
      ui.pdf.filterQuery = '';
      setPdfCopies(singleBoxId, 1);
      if (ui.pdf.paper !== 'thermal57') ui.pdf.template = '1x1';
      navigate('pdf_labels');
      return;
    }
    if (act === 'pdf-select-all') {
      getFilteredPdfBoxes().forEach(function (c) {
        if (ui.pdf.selectedBoxIds.indexOf(c.id_caja) === -1) {
          ui.pdf.selectedBoxIds.push(c.id_caja);
        }
        if (!ui.pdf.boxCopies || !ui.pdf.boxCopies[c.id_caja]) setPdfCopies(c.id_caja, 1);
      });
      refreshPdfBoxList();
      refreshPdfPreview();
      return;
    }
    if (act === 'pdf-select-none') {
      if (hasPdfBoxFilter()) {
        var visibleSet = getFilteredPdfBoxes().map(function (c) { return c.id_caja; });
        ui.pdf.selectedBoxIds = ui.pdf.selectedBoxIds.filter(function (id) {
          return visibleSet.indexOf(id) === -1;
        });
      } else {
        ui.pdf.selectedBoxIds = [];
      }
      refreshPdfBoxList();
      refreshPdfPreview();
      return;
    }
    if (act === 'pdf-qty-inc' || act === 'pdf-qty-dec') {
      var qtyBoxId = Number(actionBtn.getAttribute('data-id'));
      var delta = act === 'pdf-qty-inc' ? 1 : -1;
      setPdfCopies(qtyBoxId, getPdfCopies(qtyBoxId) + delta);
      refreshPdfBoxList();
      refreshPdfPreview();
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
      var res =
        kind === 'almacen'
          ? Data.restoreAlmacen(id)
          : kind === 'caja'
            ? Data.restoreCaja(id)
            : kind === 'catalogo'
              ? Data.restoreCatalogo(id)
              : Data.restoreItem(id);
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
      if (handleWriteResult(pRes, 'Elemento eliminado definitivamente.')) {
        render();
      }
      return;
    }
    if (act === 'confirm-purge-all') {
      openPurgeAllConfirmModal(
        actionBtn.getAttribute('data-filter'),
        actionBtn.getAttribute('data-count'),
        actionBtn.getAttribute('data-photos')
      );
      return;
    }
    if (act === 'execute-purge-all') {
      var paRes = Data.purgeAllArchived(actionBtn.getAttribute('data-filter'));
      closeModal();
      if (handleWriteResult(paRes, 'Papelera vaciada definitivamente.')) {
        render();
      }
      return;
    }

    if (act === 'copy-share') {
      var uri = actionBtn.getAttribute('data-uri');
      if (navigator.clipboard && navigator.clipboard.writeText) {
        navigator.clipboard.writeText(uri).catch(function () {});
      }
      showToast('Enlace de invitación copiado.', 'ok');
      return;
    }
    if (act === 'confirm-link-folder') {
      var cRes = Data.connectDriveFolder(actionBtn.getAttribute('data-folder'), 'Inventario Familiar Vinculado');
      closeModal();
      if (cRes.ok) {
        showToast('Dispositivo conectado al inventario compartido.', 'ok');
        render();
      }
      return;
    }
    if (act === 'open-picker-sim') {
      Data.connectDriveFolder('1PickerNuevaCarpeta2026', 'Inventario Casa (Google Drive)');
      showToast('Carpeta de Google Drive actualizada.', 'ok');
      render();
      return;
    }
    if (act === 'open-oauth-tutorial') {
      openOauthTutorialModal(0);
      return;
    }
    if (act === 'oauth-tutorial-tab') {
      openOauthTutorialModal(Number(actionBtn.getAttribute('data-step')));
      return;
    }
    if (act === 'oauth-tutorial-prev') {
      openOauthTutorialModal((Number(ui.oauthTutorialStep) || 0) - 1);
      return;
    }
    if (act === 'oauth-tutorial-next') {
      openOauthTutorialModal((Number(ui.oauthTutorialStep) || 0) + 1);
    }
  });

  document.addEventListener('submit', function (ev) {
    var form = ev.target;
    var fType = form.getAttribute('data-form');
    if (!fType) return;
    ev.preventDefault();

    var photoArgs = resolveModalPhotoSubmitArgs();

    if (fType === 'quick-search') {
      return;
    }

    if (fType === 'manual-qr') {
      var raw = (document.getElementById('manual-qr-input') || {}).value || '';
      var trimmed = raw.trim();
      if (/^boxhome:\/\//i.test(trimmed)) return handleDeepLink(trimmed);
      var num = trimmed.replace(/^#/, '');
      if (/^\d+$/.test(num)) return handleDeepLink('boxhome://caja/' + num);
      navigate('almacenes', { searchQuery: trimmed });
      return;
    }

    if (fType === 'save-almacen') {
      var idAlm = form.getAttribute('data-id');
      var ubic = form.ubicacion.value;
      var desc = form.descripcion.value;
      var resAlm = idAlm
        ? Data.updateAlmacen(idAlm, ubic, desc, photoArgs.action, photoArgs.photos)
        : Data.createAlmacen(ubic, desc, photoArgs.firstData);
      closeModal();
      if (handleWriteResult(resAlm, idAlm ? 'Almacén actualizado.' : 'Almacén guardado.')) render();
      return;
    }

    if (fType === 'save-caja') {
      var idCaja = form.getAttribute('data-id');
      var almId = form.id_almacen.value;
      var nombre = form.nombre.value;
      var descCaja = form.descripcion.value;
      var resCaja = idCaja
        ? Data.updateCaja(idCaja, nombre, descCaja, almId, photoArgs.action, photoArgs.photos)
        : Data.createCaja(almId, nombre, descCaja, photoArgs.firstData);
      closeModal();
      if (handleWriteResult(resCaja, idCaja ? 'Caja actualizada.' : 'Caja #' + resCaja.data.id_caja + ' creada.')) {
        render();
      }
      return;
    }

    if (fType === 'save-catalogo') {
      var idCat = form.getAttribute('data-id');
      var catName = form.nombre.value;
      var catDesc = form.descripcion.value;
      var resCat = idCat
        ? Data.updateCatalogo(idCat, catName, catDesc)
        : Data.createCatalogo(catName, catDesc);
      closeModal();
      if (handleWriteResult(resCat, idCat ? 'Catálogo actualizado.' : 'Agregado al catálogo reutilizable.')) render();
      return;
    }

    if (fType === 'save-item') {
      var idItem = form.getAttribute('data-id');
      var cajaId = form.getAttribute('data-caja');
      var idCatalogo = form.id_catalogo.value || null;
      var itemName = form.nombre.value;
      var rawQty = form.cantidad ? String(form.cantidad.value || '').trim() : '';
      var showQtyChecked = rawQty !== '';
      var qty = showQtyChecked ? Math.max(0, Number(rawQty)) : 1;
      var itemDesc = form.descripcion.value;
      var saveToCatalog = form.saveToCatalog ? form.saveToCatalog.checked : false;
      var resIt = idItem
        ? Data.updateItem(idItem, itemName, itemDesc, qty, idCatalogo, photoArgs.action, photoArgs.photos, showQtyChecked, saveToCatalog)
        : Data.addItemToCaja({
            id_caja: cajaId,
            id_catalogo: idCatalogo,
            nombre: itemName,
            cantidad: qty,
            mostrar_cantidad: showQtyChecked,
            descripcion: itemDesc,
            saveToCatalog: saveToCatalog,
            photos: photoArgs.photos
          });
      closeModal();
      if (handleWriteResult(resIt, idItem ? 'Producto actualizado.' : 'Producto guardado en la caja.')) render();
      return;
    }

    if (fType === 'move-item') {
      var mId = form.getAttribute('data-id');
      var movedSrc = Data.getItemById(mId);
      var target = form.target_caja ? form.target_caja.value : '';
      if (!target) {
        showToast('Elegí una caja destino válida.', 'error');
        return;
      }
      var moveQty = form.qty.value;
      var mRes = Data.moveItemUnits(mId, target, moveQty);
      closeModal();
      var moveToast = movedSrc && movedSrc.mostrar_cantidad
        ? 'Movidas ' + moveQty + ' unidad(es) a la Caja #' + target + '.'
        : 'Producto movido a la Caja #' + target + '.';
      if (handleWriteResult(mRes, moveToast)) render();
    }
  });

  document.addEventListener('input', function (ev) {
    if (ev.target.id === 'item-name-input') {
      delete ev.target.dataset.autofilled;
      var linkedInput = document.getElementById('item-catalog-id');
      if (linkedInput && !linkedInput.value) {
        refreshItemCatalogAssistant();
      }
      return;
    }
    if (ev.target.id === 'item-desc-input') {
      delete ev.target.dataset.autofilled;
      return;
    }
    if (ev.target.id === 'move-filter-query') {
      ui.moveModal.filterQuery = ev.target.value;
      refreshMoveBoxList();
      return;
    }
    if (ev.target.id === 'pdf-filter-query') {
      ui.pdf.filterQuery = ev.target.value;
      refreshPdfBoxList();
      return;
    }
    var pdfQtyAttr = ev.target.getAttribute('data-pdf-qty');
    if (pdfQtyAttr) {
      var parsedQty = parseInt(ev.target.value, 10);
      if (Number.isFinite(parsedQty) && parsedQty >= 1) {
        var clamped = setPdfCopies(Number(pdfQtyAttr), parsedQty);
        var stepper = ev.target.parentNode;
        if (stepper) {
          var decBtn = stepper.querySelector('[data-action="pdf-qty-dec"]');
          var incBtn = stepper.querySelector('[data-action="pdf-qty-inc"]');
          if (decBtn) decBtn.disabled = clamped <= 1;
          if (incBtn) incBtn.disabled = clamped >= 50;
        }
        refreshPdfPreview();
      }
      return;
    }
    if (ev.target.id === 'home-quick-search') {
      ui.searchQuery = ev.target.value;
      var hasQuery = ui.searchQuery.trim().length > 0;
      var clearBtn = document.getElementById('home-search-clear');
      if (clearBtn) clearBtn.classList.toggle('hidden', !hasQuery);
      var mount = document.getElementById('almacenes-body-mount');
      if (mount) {
        mount.innerHTML = hasQuery ? renderSearchResultsHtml(ui.searchQuery) : renderAlmacenesDefaultBody();
      }
    }
  });

  document.addEventListener('change', function (ev) {
    var t = ev.target;
    if (t.id === 'move-filter-almacen') {
      ui.moveModal.filterAlmacen = t.value;
      refreshMoveBoxList();
      return;
    }
    if (t.id === 'pdf-filter-almacen') {
      ui.pdf.filterAlmacen = t.value;
      refreshPdfBoxList();
      return;
    }
    if (t.id === 'modal-photo-input' && t.files && t.files.length) {
      var pickedFiles = Array.prototype.slice.call(t.files);
      if (ui.modalPhotoMultiple) {
        var remaining = MAX_ITEM_PHOTOS - ui.modalPhotos.length;
        if (remaining <= 0) {
          showToast('Máximo ' + MAX_ITEM_PHOTOS + ' fotos por producto.', 'error');
          t.value = '';
          return;
        }
        if (pickedFiles.length > remaining) {
          showToast('Solo se agregaron las primeras ' + remaining + ' fotos (máx. ' + MAX_ITEM_PHOTOS + ').', 'error');
          pickedFiles = pickedFiles.slice(0, remaining);
        }
      } else {
        pickedFiles = [pickedFiles[0]];
      }
      pickedFiles.forEach(function (file) {
        compressImageFile(file, function (compressed) {
          if (ui.modalPhotoMultiple) {
            if (ui.modalPhotos.length < MAX_ITEM_PHOTOS) {
              ui.modalPhotos.push({ mode: 'custom', fileId: null, data: compressed });
            }
          } else {
            ui.modalPhotos = [{ mode: 'custom', fileId: null, data: compressed }];
          }
          refreshModalPhotoBox();
        });
      });
      t.value = '';
      return;
    }
    if (t.id === 'pdf-paper-select') { ui.pdf.paper = t.value; renderMain(); syncPrintSheet(); }
    if (t.id === 'pdf-tpl-select') { ui.pdf.template = t.value; renderMain(); syncPrintSheet(); }
    var boxAttr = t.getAttribute('data-pdf-box');
    if (boxAttr) {
      var bid = Number(boxAttr);
      var idx = ui.pdf.selectedBoxIds.indexOf(bid);
      if (t.checked && idx === -1) {
        ui.pdf.selectedBoxIds.push(bid);
        if (!ui.pdf.boxCopies || !ui.pdf.boxCopies[bid]) setPdfCopies(bid, 1);
      }
      if (!t.checked && idx !== -1) ui.pdf.selectedBoxIds.splice(idx, 1);
      refreshPdfBoxList();
      refreshPdfPreview();
      return;
    }
    var pdfQtyChangeAttr = t.getAttribute('data-pdf-qty');
    if (pdfQtyChangeAttr) {
      setPdfCopies(Number(pdfQtyChangeAttr), t.value);
      refreshPdfBoxList();
      refreshPdfPreview();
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
      showToast('Conexión restablecida.', 'ok');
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
    document.getElementById('modal-backdrop').addEventListener('click', closeModal);
    document.addEventListener('keydown', function (ev) {
      var lb = document.getElementById('photo-lightbox');
      var lbOpen = Boolean(lb && !lb.classList.contains('hidden'));
      var mr = document.getElementById('modal-root');
      var modalOpen = Boolean(mr && !mr.classList.contains('hidden'));

      if (ev.key === 'ArrowLeft' || ev.key === 'ArrowRight') {
        var delta = ev.key === 'ArrowRight' ? 1 : -1;
        if (lbOpen && ui.photoGallery.ids.length > 1) {
          stepPhotoGallery(delta, true);
          return;
        }
        if (modalOpen && document.querySelector('.photo-modal__thumbs') && ui.photoGallery.ids.length > 1) {
          stepPhotoGallery(delta, false);
          return;
        }
      }

      if (ev.key !== 'Escape') return;
      if (lbOpen) {
        closePhotoFullscreen();
        return;
      }
      if (modalOpen) {
        closeModal();
      }
    });
    document.getElementById('reset-demo-btn').addEventListener('click', function () {
      Data.resetAll();
      ui.selectedAlmacenId = 1;
      ui.selectedCajaId = 14;
      ui.searchQuery = '';
      navigate('almacenes');
      showToast('Datos de ejemplo restaurados.', 'ok');
    });
  }

  /* ================= ICONOS SVG INLINE ================= */

  function iconHome() {
    return '<svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 9l9-7 9 7v11a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"></path><polyline points="9 22 9 12 15 12 15 22"></polyline></svg>';
  }
  function iconBox() {
    return '<svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M21 16V8a2 2 0 0 0-1-1.73l-7-4a2 2 0 0 0-2 0l-7 4A2 2 0 0 0 3 8v8a2 2 0 0 0 1 1.73l7 4a2 2 0 0 0 2 0l7-4A2 2 0 0 0 21 16z"></path><polyline points="3.27 6.96 12 12.01 20.73 6.96"></polyline><line x1="12" y1="22.08" x2="12" y2="12"></line></svg>';
  }
  function iconLayers() {
    return '<svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polygon points="12 2 2 7 12 12 22 7 12 2"></polygon><polyline points="2 17 12 22 22 17"></polyline><polyline points="2 12 12 17 22 12"></polyline></svg>';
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
  function iconPhoto() {
    return '<svg viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="3" width="18" height="18" rx="3" ry="3"></rect><circle cx="8.5" cy="8.5" r="1.5"></circle><polyline points="21 15 16 10 5 21"></polyline></svg>';
  }
  function iconExpand() {
    return '<svg viewBox="0 0 24 24" width="15" height="15" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="15 3 21 3 21 9"></polyline><polyline points="9 21 3 21 3 15"></polyline><line x1="21" y1="3" x2="14" y2="10"></line><line x1="3" y1="21" x2="10" y2="14"></line></svg>';
  }
  function iconBook() {
    return '<svg viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 19.5A2.5 2.5 0 0 1 6.5 17H20"></path><path d="M6.5 2H20v20H6.5A2.5 2.5 0 0 1 4 19.5v-15A2.5 2.5 0 0 1 6.5 2z"></path></svg>';
  }
  function iconSettings() {
    return '<svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="3"></circle><path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 1 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 0 1-4 0v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 1 1-2.83-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 0 1 0-4h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 1 1 2.83-2.83l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 0 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 1 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9a1.65 1.65 0 0 0 1.51 1H21a2 2 0 0 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1z"></path></svg>';
  }

  document.addEventListener('DOMContentLoaded', function () {
    bindShellControls();
    render();
  });
})(typeof window !== 'undefined' ? window : globalThis);
