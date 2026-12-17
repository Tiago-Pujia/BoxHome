# Roadmap del Proyecto BoxHome

Este documento resume la hoja de ruta técnica de **BoxHome** por etapas, manteniendo el alcance definido en la especificación base.

---

## Fase 0 — Inicialización y Documentación Base *(Completada)*

* Creación del repositorio Git con separación entre `main` (producción) y `develop` (desarrollo).
* Incorporación de licencia libre **GNU GPL v3.0** (`LICENSE`).
* Redacción del `README.md` orientado a cliente y de la documentación técnica estructurada en `docs/` junto con sus diagramas en `docs/imgs/`.

---

## Fase 1 — Identidad Visual y Prototipo de Interfaz *(Completada)*

* Creación de identidad visual de **BoxHome** en `branding/` (logotipo, ícono de app y paleta).
* Desarrollo del prototipo temporal en `prototipo/` para validar pantallas clave *(hoy desechado: la referencia visual pasó a ser la app Flutter)*:
  * Navegación **Almacenes → Cajas → Productos**.
  * Buscador global, ficha de caja y pantalla de **Archivados / Papelera**.
  * Flujo de generación de etiquetas PDF y vinculación por QR.

---

## Fase 2 — Núcleo Flutter, SQLite y Sincronización Google Drive *(Completada)*

* Inicialización de la aplicación **Flutter** en `app/`, partiendo de los estilos, márgenes, botones, tokens (`branding/tokens.json`) y layouts escritorio/móvil validados en `prototipo/` durante la Fase 1.
* Implementación de base de datos local SQLite (`sqlite3` con *Native Assets*) con:
  * Esquema de 4 tablas (`tbl_almacen`, `tbl_caja`, `tbl_catalogo`, `tbl_producto_x_caja`), `snake_case`, fechas **ISO-8601 UTC** y `PRAGMA foreign_keys = ON`.
  * Índice virtual `FTS5` (`fts_inventario`) con triggers automáticos.
  * Control de migraciones y protección hacia adelante mediante `PRAGMA user_version`.
* Integración con **Google Drive REST API v3** (`drive.file` + *Google Picker*) y credenciales cifradas en `flutter_secure_storage`.
* Implementación del protocolo de bloqueo exclusivo sobre `inventario.db.lock` (`If-Match` / `ETag`, TTL de `60 segundos`, `PRAGMA integrity_check` y respaldo rotativo `inventario.db.bak`).
* Guardia de **conectividad obligatoria** (bloqueo de interacción ante pérdida de red).

---

## Fase 3 — Funcionalidades Core de Inventario, Fotos y Papelera *(Completada)*

* CRUD completo de **Almacenes**, **Cajas** (incluyendo reubicación) y **Contenido** (carga directa sin catálogo o vínculo opcional a `tbl_catalogo`).
* Movimiento atómico rápido de unidades entre cajas (**RF-04**).
* Compresión automática de fotografías (`máx. 1600 px`, JPEG `80%`), subida a `/fotos/` por `fileId`, descarga bajo demanda y caché local.
* Pantalla de **Archivados / Papelera**: restauración (`fecha_baja = NULL`) y purga física definitiva eliminando también los `.jpg` asociados en Google Drive.

---

## Fase 4 — Códigos QR, Deep Links y Etiquetas PDF *(Completada)*

* Implementación de Deep Links (`app_links` + argumentos CLI y manifiestos nativos):
  * `boxhome://caja/<id_caja>` (sincronización previa con Drive y apertura inmediata con detección de papelera).
  * `boxhome://conectar?folder=<id_carpeta_drive>&db=<id_inventario_db>` (modal de vinculación de carpeta compartida).
* Compartición de la carpeta del inventario mediante QR exportable en PNG o enlace compartible (**RF-08**).
* Escáner QR con cámara nativa (`mobile_scanner`), decodificación desde archivo de imagen (`zxing2`) y búsqueda manual por `#ID` o nombre (**RF-06**).
* Generación y exportación vectorial de etiquetas **PDF** en hojas **A4 / Carta** (plancha en grilla `2 × 4`, `3 × 7` y etiqueta grande individual `1 × 1`) y formato continuo para **mini impresora térmica portátil (`57 mm`)** (**RF-05**).

---

## Fase 5 — Navegación y Experiencia tipo Navegador Web *(Completada)*

**Objetivo:** Dotar al cliente final en Flutter (`app/`) de la ergonomía, atajos y flujo de navegación propios de un navegador web moderno manteniendo arquitectura de **ventana única**, la estética existente de la app (`branding/tokens.json`) y respeto total por la conectividad obligatoria (`RNF-04`) y el protocolo de bloqueo en Google Drive:

* **Historial unificado Back / Forward y *bfcache* de sesión:**
  * Controlador lineal único de historial en memoria (`NavigationHistoryController`, deduplicación consecutiva y límite acotado de ~80 entradas) unificando la ubicación interna: vista activa (`almacenes`, `qr_scanner`, `pdf_labels`, `trash`, `settings`), pestaña en inicio (`almacenes` / `catalogo`), filtros/búsqueda activos, `id_almacen`, `id_caja` y desplazamiento vertical (`scrollOffset`).
  * **Restauración instantánea:** Al retroceder o avanzar dentro de la sesión, restaurar vista y posición de scroll desde el estado ya cargado en memoria/SQLite local (y caché local de miniaturas/fotos ya descargadas) sin disparar descargas redundantes ni adquirir `inventario.db.lock`.
  * **Limpieza de sesión:** Vaciar inmediatamente la pila Back/Forward al cambiar o desvincular la carpeta compartida de Google Drive.
* **Entradas de ratón, teclado y gestos móviles:**
  * **Botones laterales del ratón (`Mouse 4` y `Mouse 5`):** Captura global mediante `Listener` (`kBackMouseButton` / `kForwardMouseButton`) con bitmask y control anti-rebote (*debounce*) para evitar dobles saltos entre *pointer down* y *pointer up* en escritorio (Windows y Linux).
  * **Botón / gesto Atrás en Android (`PopScope`):** En lugar de salir de la app de inmediato, consumir el retroceso por orden de prioridad (cerrar visor fullscreen → modal abierto → barra inline de búsqueda → verificación de formulario con cambios sin guardar → paso anterior del historial), delegando al sistema operativo únicamente en la raíz sin historial previo.
  * **Deslizar para recargar en móvil (*pull-to-refresh*):** Tirar la vista hacia abajo desde arriba hace lo mismo que `F5` y el botón `↻` (`reloadCurrentView`, conservando el `scrollOffset`). Se desactiva sin conexión (`RNF-04`), con bloqueo de `PRAGMA user_version` o con una sincronización en curso; en escritorio no aplica.
  * **Recarga de vista activa (`F5`, `Ctrl + R` / `Cmd + R`, `Ctrl + Shift + R` / `Ctrl + F5`):** Respetando `RNF-04`, sincroniza y refresca la copia SQLite desde Google Drive verificando `PRAGMA user_version` y recarga la vista actual; la variante forzada (`Ctrl + Shift + R` / `Ctrl + F5`) fuerza descarga fresca desde Drive evitando caché de sesión y muestra una barra de progreso sutil.
  * **Atajos de navegación, búsqueda, zoom y lectura:**
    * Navegación por teclado: `Alt + ←` / `Alt + →` (Windows/Linux), `Cmd + [` / `Cmd + ]` o `Cmd + ←` / `Cmd + →` (macOS futuro) y `Alt + Home` para volver a la raíz **Almacenes**.
    * Búsqueda rápida y en página: `Ctrl + K` para abrir/enfocar búsqueda global `FTS5`, y `Ctrl + F` / `Cmd + F` para enfocar el buscador/filtro nativo de la pantalla activa (`#home-quick-search` en Almacenes, filtro de cajas en **Etiquetas PDF**) o abrir una barra rápida de filtrado inline (`BrowserFindBar`) en detalle de almacén, caja o papelera.
    * Zoom de interfaz y lectura (`Ctrl + +`, `Ctrl + -`, `Ctrl + 0`, `Ctrl + Rueda del ratón`): escala persistida en ajustes (`80%`–`150%`, `0.8x`–`1.5x`) adaptando `MediaQuery` / viewport (`BrowserZoomViewport`) para mantener *hit-testing* preciso y breakpoints responsivos sin desbordes.
    * Desplazamiento y cierre: `Home`, `End`, `PageUp`, `PageDown` para recorrer listados extensos cuando no haya un campo enfocado; `Esc` para cerrar por prioridad lightbox fullscreen, diálogos modales y barra de búsqueda inline.
    * Menú contextual en tarjetas y enlaces (`Clic derecho` y `Middle Click`): en tarjetas de almacenes y cajas, opciones como *Abrir*, *Copiar enlace `boxhome://caja/<id>`* / *Copiar `#ID`*, *Ver foto* y *Generar etiqueta PDF*, manteniendo siempre ventana única.
* **Ergonomía visual opcional y guardas de seguridad:**
  * **Controles opcionales en barra superior (`.app-header`):** Para mantener limpia por defecto la barra superior, los botones discretos de navegador (`←`, `→`, `↻`) e indicador lineal de recarga permanecen ocultos por defecto y se habilitan mediante un interruptor en **Compartir y Ajustes**.
  * **Protección de foco en inputs (`EditableText` / `TextField`):** Ningún atajo sin modificador (`Home`, `End`, `PageUp`, `PageDown`, `Backspace`, `Space`) intercepta texto mientras el usuario escribe en un campo o buscador.
  * **Protección de formularios/cambios sin guardar:** Interceptar navegación atrás/adelante, `F5` o `PopScope` con confirmación explícita si hay un formulario de alta/edición o movimiento con cambios pendientes sin guardar.
  * **Alcance de ventana única:** Evita múltiples ventanas/pestañas concurrentes para impedir estados divergentes o carreras sobre `inventario.db.lock`.

---

## Fase 6 — Empaquetado Multiplataforma, Releases y Sitio Informativo *(Completada)*

* Automatización de compilación y publicación gratuita en **GitHub Releases** para:
  * **Android** (`.apk`)
  * **Windows** (instalador `.exe`)
  * **Linux** (paquetes nativos: **Arch** `.pkg.tar.zst` / `PKGBUILD`, **Debian/Ubuntu** `.deb` y **Fedora** `.rpm`)
* Notificación in-app de nuevas versiones disponibles en GitHub Releases (integrada también con la alerta por `PRAGMA user_version` superior).
* Sitio web estático en **GitHub Pages** (exclusivamente informativo y de descarga; no actúa como cliente web).

> **Implementado en `develop`:** workflows `release.yml` (por tag `vX.Y.Z`, con `SHA256SUMS.txt`), `ci.yml` y `pages.yml`; recetas en `app/packaging/` (Inno Setup, `.deb`, `.rpm`, `PKGBUILD`); aviso in-app con `GitHubReleasesUpdateChecker` (barra superior descartable, *Ajustes → Versión y actualizaciones* y botón de descarga directa en la guardia de `PRAGMA user_version`); sitio en `site/` con política de privacidad. Detalle en [releases.md](releases.md).

---

## Fase 7 — Integración de Inteligencia Artificial (Última Fase)

* Asistente de **búsqueda en lenguaje natural** usando **Gemini API** sobre el esquema SQLite (**RF-10**).
* Modelo **BYOK (*Bring Your Own Key*)**: clave propia ingresada por el usuario y almacenada exclusivamente en `flutter_secure_storage` (nunca dentro de `inventario.db` ni embebida en el binario).
* Envío mínimo de esquema y metadatos textuales necesarios (sin fotografías ni binarios).
* Evolución opcional posterior: sugerencia automática de nombre/descripción analizando una fotografía bajo pedido explícito del usuario.

---

## Mejoras y Alcance a Futuro

### Introducción de primer uso (*Onboarding*) *(Implementado en `develop`)*
* Seis pantallas para quien abre BoxHome por primera vez: qué es, cómo se organiza (lugares → cajas → cosas), buscar o escanear el QR, dónde se guardan los datos (Google Drive propio con `drive.file`), compartir con la familia y una pantalla final con **Iniciar sesión con Google**, **Me invitaron (escanear QR)** y **Explorar primero**.
* Se muestra solo sin sesión, sin carpeta vinculada ni datos locales, y nunca si se entra por una invitación `boxhome://conectar` (va directo al aviso de invitación).
* **Omitir** en cualquier pantalla; se recuerda en `BrowserUxPreferences` (`onboardingSeen`, almacenamiento local seguro, nunca en la BD ni Drive) y se puede volver a ver desde **Ajustes → Ver introducción**.

### Modo Oscuro (*Dark Mode*) *(Implementado en `develop`)*
* Incorporación de tema oscuro coherente con `branding/tokens.json` (superficies en escala Slate oscura y acentos Kraft Ámbar con contraste accesible), respetando la identidad visual de BoxHome.
* Selector de apariencia en **Compartir y Ajustes** (*Seguir al sistema / Claro / Oscuro*) con persistencia local de preferencia.
* Preservación obligatoria de alto contraste sobre fondo blanco en la vista previa/exportación de etiquetas **PDF** y en los **códigos QR** para garantizar lectura en cualquier escáner e impresora.

### Ecosistema Apple
* Soporte para **iOS (iPhone)** y **macOS** documentado en arquitectura para evaluación futura mediante compilación propia o *sideloading*, sin asumir costos de suscripciones pagas de tiendas oficiales.
