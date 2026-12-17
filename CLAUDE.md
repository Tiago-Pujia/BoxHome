# CLAUDE.md — Instrucciones para Claude en BoxHome

> Contexto que Claude carga al trabajar en este repo. Es el equivalente a `GEMINI.md`
> (mantener ambos alineados). La guía completa de invariantes está en
> [docs/agents.md](docs/agents.md): **leela antes de cambios grandes**. Este archivo es el
> resumen operativo.

## Proyecto

**BoxHome**: inventario doméstico jerárquico (**Almacenes → Cajas → Productos**) sin servidores
propios ni cuentas internas. Los datos viven en una carpeta de **Google Drive** del usuario
(`inventario.db`, `inventario.db.lock`, `/fotos/`). Licencia GPL v3. Distribución gratuita en
GitHub Releases.

Stack: Flutter (Dart), SQLite (`sqlite3` con FTS5 y JSON1), Google Drive REST API v3,
`app_links`, `flutter_secure_storage`.

```text
app/         App Flutter (Android, Linux, Windows) — código principal
branding/    Logos, paleta y tokens.json (fuente de verdad de colores/tipografía)
docs/        Arquitectura, BD, OAuth, status, roadmap, git_workflow, agents.md
prototipo/   Prototipo HTML/CSS/JS de referencia visual (index.html, css/styles.css, js/app.js)
```

Código clave en `app/lib/`:

- `state/boxhome_controller.dart` — `BoxHomeController` (ChangeNotifier): estado global, sync, sesión, compartir.
- `data/drive/` — OAuth + PKCE (`drive.file`), cliente Drive v3, motor de bloqueo `.lock`, credenciales.
- `data/local/` — SQLite, esquema, FTS5, seed de demo.
- `data/models/`, `data/photos/` — modelos y manejo de fotos.
- `core/` — `connectivity/`, `deeplinks/`, `navigation/`, `pdf/`, `qr/`, `theme/`.
- `core/theme/boxhome_tokens.dart` — tokens de diseño. **No hardcodear colores.**
- `ui/boxhome_shell.dart` — shell responsivo (escritorio `> 860 px` / móvil `<= 860 px`).
- `ui/views/` — vistas (`almacenes_views.dart`, `secondary_views.dart`: escáner, PDF, papelera, **Compartir y Ajustes**).
- `ui/modals/inventory_modals.dart` — modales (incluye tutorial OAuth in-app).
- `ui/widgets/boxhome_primitives.dart` — `BoxHomeButton`, `BoxHomePill`, `BoxHomeCard`, etc. **Reutilizarlos.**

Tests en `app/test/` (lock/sync, SQLite, fotos/CRUD/papelera, QR/deep links/PDF, navegación, widgets).

## Comandos

Flutter no está en el `PATH` por defecto:

```bash
export PATH="$HOME/development/flutter/bin:$PATH"
cd app
flutter analyze          # debe quedar en "No issues found!"
flutter test             # toda la suite debe pasar
flutter run -d linux
python3 tool/seed_test_data.py --reset   # datos de prueba locales
```

- Antes de dar una tarea por terminada: `flutter analyze` limpio y `flutter test` en verde.
- **No correr `dart format` sobre archivos enteros**: el código no está 100% formateado y genera
  diffs ruidosos. Formateá solo lo que tocás (o nada).

## Git

- Base de trabajo: **`develop`** ("rama DEV"). **Nunca** comitear en `main` (producción).
- Cada tarea en su rama desde `develop`: `feat/<nombre>`, `fix/<nombre>`, `docs/<nombre>`.
  Separar código (`app/`, `branding/`, `prototipo/`) de documentación (`README.md`, `docs/`).
- Integrar con `git merge --no-ff <rama>` en `develop`.
- Commits en español, *Conventional Commits* con scope, sin tildes en el mensaje:
  `feat(share): ...`, `fix(ui): ...`, `docs(oauth): ...`, `test(...)`, `refactor(...)`, `chore(...)`.
- No hacer `push`, ni merge a `main`, ni crear tags salvo que el usuario lo pida.
- No tocar ni versionar `especificacion_base/` ni `idea.md` (referencia local, ignorados).
- Detalle en [docs/git_workflow.md](docs/git_workflow.md).

## Invariantes que no se rompen

- **Sin modo offline interactivo** (RNF-04): sin red, se bloquea la interacción.
- **Un solo `inventario.db.lock`**: operar siempre sobre el mismo `fileId` con `If-Match: <etag>`,
  TTL 60 s, liberar a `"free"`. Nunca recrearlo por nombre (Drive admite duplicados).
- **`PRAGMA user_version`**: si el remoto es más nuevo que el binario, frenar y pedir actualizar.
- **SQLite**: `foreign_keys = ON` en cada conexión, `snake_case`, fechas ISO-8601 UTC,
  `json_valid(fotos)`, FTS5 (`fts_inventario`) solo sobre activos (`fecha_baja IS NULL`).
- **Catálogo opcional**: se puede cargar un ítem directo en `tbl_producto_x_caja` con `id_catalogo = NULL`.
- **OAuth solo `drive.file` + Google Picker.** Nada de alcances amplios.
- **Lectura sin cuenta siempre habilitada**: el permiso `anyone: reader` de la carpeta se crea
  automáticamente (`_ensurePublicReadOnlyAccess` en el controller). No hay toggle en la UI.
- **Fotos**: JPEG 80 %, máx. 1600 px, solo `fileId` en SQLite, descarga bajo demanda, purgar `.jpg` al vaciar papelera.
- **Navegación tipo navegador**: Back/Forward restauran vista y `scrollOffset` desde estado local,
  sin descargas ni tomar el lock; solo `F5`/`Ctrl+R` o una acción explícita resincroniza.
- **Deep links**: `boxhome://caja/<id_caja>` y `boxhome://conectar?folder=<id_carpeta_drive>`.
- **Cero secretos** en el repo (API keys, tokens, `client_secret*.json`, `.db` personales).
- **IA BYOK**: la clave de Gemini solo en `flutter_secure_storage`; nunca en la BD, Drive ni el código.

## UI

- Seguir **fielmente** `prototipo/` y `branding/tokens.json` (márgenes, paddings, radios, sombras,
  tipografía, disposición de botones en escritorio y móvil). No rediseñar ni improvisar estilos.
- Usar `BoxHomeTokens` y las primitivas existentes.
- Textos de la UI en **español rioplatense** (voseo: "Escaneá", "Tocá", "Iniciá sesión").
- Si cambiás textos visibles, revisá los tests de widgets (`app/test/`) que buscan por texto.

## Documentación

Si cambia esquema, bloqueo, OAuth, deep links, compartir o estado del proyecto, actualizar
`docs/` (`base_de_datos.md`, `arquitectura.md`, `google_drive_oauth.md`, `status.md`) y el
`README.md` raíz en una rama `docs/*`. Si cambian estas instrucciones, actualizar también `GEMINI.md`.

## Forma de trabajo

- Responder al usuario en español (Argentina), de forma concisa.
- Leer el código existente antes de proponer cambios; preferir cambios chicos y acotados.
- Preguntar antes de acciones irreversibles o que salen del repo local (push, borrar ramas, releases).
