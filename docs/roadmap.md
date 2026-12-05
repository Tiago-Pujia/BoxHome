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
* Desarrollo del prototipo temporal en `prototipo/` para validar pantallas clave:
  * Navegación **Almacenes → Cajas → Productos**.
  * Buscador global, ficha de caja y pantalla de **Archivados / Papelera**.
  * Flujo de generación de etiquetas PDF y vinculación por QR.

---

## Fase 2 — Núcleo Flutter, SQLite y Sincronización Google Drive *(Siguiente)*

* Inicialización de la aplicación **Flutter** en `app/`, trasladando con fidelidad estricta los estilos, márgenes, botones, tokens (`branding/tokens.json`) y layouts escritorio/móvil validados en `prototipo/`.
* Implementación de base de datos local SQLite (`sqlite3` + `sqlite3_flutter_libs` / `drift`) con:
  * Esquema de 4 tablas (`tbl_almacen`, `tbl_caja`, `tbl_catalogo`, `tbl_producto_x_caja`), `snake_case`, fechas **ISO-8601 UTC** y `PRAGMA foreign_keys = ON`.
  * Índice virtual `FTS5` (`fts_inventario`) con triggers automáticos.
  * Control de migraciones y protección hacia adelante mediante `PRAGMA user_version`.
* Integración con **Google Drive REST API v3** (`drive.file` + *Google Picker*).
* Implementación del protocolo de bloqueo exclusivo sobre `inventario.db.lock` (`If-Match` / `ETag`, TTL de `60 segundos`, `PRAGMA integrity_check` y respaldo rotativo).
* Guardia de **conectividad obligatoria** (bloqueo de interacción ante pérdida de red).

---

## Fase 3 — Funcionalidades Core de Inventario, Fotos y Papelera

* CRUD completo de **Almacenes**, **Cajas** (incluyendo reubicación) y **Contenido** (carga directa sin catálogo o vínculo opcional a `tbl_catalogo`).
* Movimiento atómico rápido de unidades entre cajas (**RF-04**).
* Compresión automática de fotografías (`máx. 1600 px`, JPEG `80%`), subida a `/fotos/` por `fileId`, descarga bajo demanda y caché local.
* Pantalla de **Archivados / Papelera**: restauración (`fecha_baja = NULL`) y purga física definitiva eliminando también los `.jpg` asociados en Google Drive.

---

## Fase 4 — Códigos QR, Deep Links y Etiquetas PDF

* Implementación de Deep Links (`app_links`):
  * `boxhome://caja/<id_caja>`
  * `boxhome://conectar?folder=<id_carpeta_drive>`
* Compartición de la carpeta del inventario mediante QR o enlace compartible (**RF-08**).
* Escáner QR con cámara y búsqueda manual por `#ID` o nombre (**RF-06**).
* Generación y exportación de etiquetas **PDF** en hojas **A4 / Carta** (plancha en grilla `2 × 4`, `3 × 7` y etiqueta grande individual) y formato continuo para **mini impresora térmica portátil (`57 mm`)** (**RF-05**).

---

## Fase 5 — Empaquetado Multiplataforma, Releases y Sitio Informativo

* Automatización de compilación y publicación gratuita en **GitHub Releases** para:
  * **Android** (`.apk`)
  * **Windows** (instalador / portable `.exe`)
  * **Linux** (`AppImage`, `.deb`, paquetes Arch y Fedora `.rpm` / `PKGBUILD`)
* Notificación in-app de nuevas versiones disponibles en GitHub Releases (integrada también con la alerta por `PRAGMA user_version` superior).
* Sitio web estático en **GitHub Pages** (exclusivamente informativo y de descarga; no actúa como cliente web).

---

## Fase 6 — Integración de Inteligencia Artificial (Última Fase)

* Asistente de **búsqueda en lenguaje natural** usando **Gemini API** sobre el esquema SQLite (**RF-10**).
* Modelo **BYOK (*Bring Your Own Key*)**: clave propia ingresada por el usuario y almacenada exclusivamente en `flutter_secure_storage` (nunca dentro de `inventario.db` ni embebida en el binario).
* Envío mínimo de esquema y metadatos textuales necesarios (sin fotografías ni binarios).
* Evolución opcional posterior: sugerencia automática de nombre/descripción analizando una fotografía bajo pedido explícito del usuario.

---

## Alcance Documentado a Futuro — Ecosistema Apple

* Soporte para **iOS (iPhone)** y **macOS** documentado en arquitectura para evaluación futura mediante compilación propia o *sideloading*, sin asumir costos de suscripciones pagas de tiendas oficiales.
