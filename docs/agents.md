# Guía para Agentes de IA y Colaboradores (`agents.md`)

Este archivo resume las invariantes técnicas, límites de arquitectura y reglas del repositorio que todo agente de IA o desarrollador debe respetar al trabajar en **BoxHome** (`Tiago-Pujia/BoxHome`).

---

## 1. Contexto Rápido del Proyecto

* **Nombre:** **BoxHome**
* **Propósito:** Inventario doméstico jerárquico (**Almacenes → Cajas → Productos**) sin servidores propios ni cuentas internas, respaldado en una carpeta compartida de Google Drive.
* **Stack principal:** Flutter (Dart), SQLite (`sqlite3` / `sqlite3_flutter_libs` / `drift` con `FTS5` y `JSON1`), Google Drive REST API v3, `app_links`, `flutter_secure_storage`.
* **Licencia:** GNU GPL v3.0 (`LICENSE`). Distribución gratuita en GitHub Releases (sin tiendas comerciales pagas).

---

## 2. Estructura Oficial del Repositorio

```text
BoxHome/
├── app/                # Código fuente principal de la aplicación en Flutter
├── branding/           # Identidad visual, logotipos, paleta e iconos de la app
├── docs/               # Documentación técnica, imgs/, status, roadmap, git_workflow, agents.md
├── prototipo/          # Prototipo desechado: no tocar ni usar como referencia
├── site/               # Sitio informativo y de descarga (GitHub Pages, no es cliente web)
├── .github/workflows/  # CI, Release (por tag vX.Y.Z) y Pages — ver releases.md
├── LICENSE             # Licencia pública general (GPL-3.0)
└── README.md           # Presentación general, captura e instrucciones de descarga
```

---

## 3. Reglas de Trabajo en el Repositorio

1. **No comitear en `main`:** `main` representa producción. Todo desarrollo se realiza en `develop` o en ramas derivadas (`feat/*`, `fix/*`, `docs/*`). Ver [git_workflow.md](git_workflow.md).
2. **No modificar ni versionar `especificacion_base/`:** Si existe localmente en el entorno de trabajo, es únicamente referencia de origen y debe permanecer intacta e ignorada por `.gitignore`.
3. **Mantener sincronizada la documentación:** Cualquier cambio en esquema SQLite, flujo de bloqueo, configuración de Google Drive OAuth, deep links o estado de avance debe reflejarse en [base_de_datos.md](base_de_datos.md), [arquitectura.md](arquitectura.md), [google_drive_oauth.md](google_drive_oauth.md) y [status.md](status.md).
4. **Cero secretos en el código:** Nunca incluir API keys, tokens OAuth ni archivos `.db` personales en commits.

---

## 4. Invariantes Arquitectónicas (No Romper)

* **Sin modo offline interactivo (RNF-04):** La aplicación **debe bloquear la interacción** cuando no exista conectividad a Internet. No habilitar ediciones offline que diverjan de Google Drive.
* **Archivo de bloqueo único (`inventario.db.lock`):**
  * Nunca crear o recrear el archivo `.lock` por nombre en cada escritura (Google Drive permite duplicados con distinto `fileId`).
  * Operar siempre sobre el mismo `lock_file_id` con lectura de `etag` y actualización atómica usando la cabecera **`If-Match: <etag>`**, respetando el TTL (`60 segundos`) y liberando a `"free"`.
* **Protección hacia adelante de esquema (`PRAGMA user_version`):**
  * Si el `inventario.db` remoto tiene un `user_version` superior al soportado por el binario instalado, **detener la carga** y pedir actualizar desde GitHub Releases. Nunca permitir escrituras desde una app desactualizada.
* **Integridad SQLite estricta:**
  * Ejecutar `PRAGMA foreign_keys = ON;` en cada conexión.
  * Respetar `snake_case` en tablas y columnas, fechas `TEXT` en **ISO-8601 UTC**, y `CHECK (fotos IS NULL OR json_valid(fotos))`.
  * Mantener actualizado el índice virtual `FTS5` (`fts_inventario`) mediante triggers solo sobre registros activos (`fecha_baja IS NULL`).
* **Catálogo `tbl_catalogo` siempre opcional:** El usuario debe poder cargar cualquier ítem directo en `tbl_producto_x_caja` (`id_catalogo = NULL`) con `nombre` y `descripcion`.
* **Gestión de fotos y papelera:**
  * Redimensionar a máximo `1600 px` (lado mayor) y comprimir a JPEG `80%` antes de subir a `/fotos/`.
  * Almacenar únicamente `fileId` en JSON dentro de SQLite; descargar fotos solo bajo demanda y guardarlas en caché local.
  * Al purgar definitivamente desde **Archivados / Papelera**, eliminar también los `.jpg` correspondientes en Google Drive.
* **OAuth restringido a `drive.file` + Google Picker:** No solicitar alcances amplios sobre todo el Drive del usuario.
* **IA estrictamente BYOK (última fase):** La clave de Gemini API se solicita al usuario, se almacena en `flutter_secure_storage` y jamás se guarda en `inventario.db`, en Drive ni en el código fuente.
* **Consistencia visual con la app existente:**
  * `prototipo/` está desechado y ya no es referencia de diseño. La referencia es la propia app Flutter (`app/`) junto con los tokens de [branding/tokens.json](../branding/tokens.json) (`BoxHomeTokens` y primitivas de `ui/widgets/boxhome_primitives.dart`).
  * Mantener coherentes márgenes, rellenos (*padding*), bordes, radios, sombras, jerarquía tipográfica, colores y disposición de botones (escritorio y móvil) con las pantallas existentes. No rediseñar ni improvisar estilos alternativos.
* **Navegación tipo navegador web en ventana única:**
  * Retroceder o avanzar en el historial (`Mouse 4`/`Mouse 5`, `Alt+←/→`, `Cmd+[/]`, Android `PopScope`) debe restaurar la vista y su `scrollOffset` desde el estado en sesión/SQLite local sin disparar descargas redundantes ni adquirir `inventario.db.lock`; únicamente `F5` / `Ctrl+R` / `Ctrl+Shift+R` o una acción explícita resincroniza contra Google Drive (siempre bajo `RNF-04`).
  * Respetar estrictamente el foco en `EditableText`/`TextField`, cerrar capas por prioridad en `Esc`/`PopScope` (visor fullscreen → modal → buscador inline → historial), pedir confirmación ante cambios sin guardar en formularios abiertos, limpiar la pila de historial al cambiar o desvincular la carpeta de Google Drive y mantener ocultos por defecto los botones `←`, `→`, `↻` en la barra superior (activables desde Ajustes) para no alterar la estética de la interfaz.
* **Deep Links oficiales:**
  * `boxhome://caja/<id_caja>[?folder=<id_carpeta_drive>&db=<id_inventario_db>]` (las etiquetas y la ficha de caja incluyen `folder` y `db`; sin ellos, abre la caja del inventario actual)
  * `boxhome://conectar?folder=<id_carpeta_drive>&db=<id_inventario_db>`
