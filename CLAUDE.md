# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

> Contexto que Claude carga al trabajar en este repo. La guía completa de invariantes está en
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
prototipo/   Prototipo HTML/CSS/JS DESECHADO: no tocarlo ni usarlo como referencia
site/        Sitio informativo y de descarga (GitHub Pages); `site/build.sh` lo arma
.github/     Workflows: ci.yml, release.yml (por tag vX.Y.Z), pages.yml
```

Código clave en `app/lib/`:

- `state/boxhome_controller.dart` — `BoxHomeController` (ChangeNotifier): estado global, sync, sesión, compartir.
- `data/drive/` — OAuth + PKCE (`drive.file`), cliente Drive v3, motor de bloqueo `.lock`, credenciales.
- `data/local/` — SQLite, esquema, FTS5, seed de demo.
- `data/models/`, `data/photos/` — modelos y manejo de fotos.
- `core/` — `connectivity/`, `deeplinks/`, `navigation/`, `pdf/`, `qr/`, `theme/`, `updates/`.
- `core/updates/` — `kBoxHomeVersion` y aviso de nuevas versiones (GitHub Releases). Los tests
  arman el controller sin `updateChecker`: nunca salen a la red.
- `core/theme/boxhome_tokens.dart` — tokens de diseño. **No hardcodear colores.** Ver "Tema y modo oscuro".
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
flutter test test/dark_mode_test.dart                 # un archivo
flutter test test/widget_test.dart --plain-name "..."  # un test por nombre
flutter run -d linux
python3 tool/seed_test_data.py --reset   # datos de prueba locales
```

- Fixtures de tests reutilizables: `FakeGoogleDriveRemote` e `InMemorySecureKeyValueStore` en
  `test/drive_lock_sync_test.dart`; `ControllableConnectivityService` en `core/connectivity/`.
  Los widget tests arman un `BoxHomeController` sobre `DriveSyncEngine` + `seedDemoInventory`
  dentro de `tester.runAsync` (ver `test/dark_mode_test.dart`).
- Antes de dar una tarea por terminada: `flutter analyze` limpio y `flutter test` en verde.
- **No correr `dart format` sobre archivos enteros**: el código no está 100% formateado y genera
  diffs ruidosos. Formateá solo lo que tocás (o nada).

### Compilar e instalar (Linux / Arch)

```bash
flutter build linux --release --dart-define-from-file="$HOME/.config/boxhome/oauth_defines.json"
cd build/arch && makepkg -f --noconfirm    # antes, subir pkgrel en PKGBUILD (+1)
sudo pacman -U boxhome-<ver>-<rel>-x86_64.pkg.tar.zst   # lo corre el usuario
```

`app/build/arch/PKGBUILD` empaqueta el bundle ya compilado (está ignorado por git). Las
credenciales OAuth van solo por `--dart-define-from-file`; no leer ni copiar ese JSON. APK:
`flutter build apk --release --dart-define-from-file=...`. Nunca pedir la contraseña de `sudo`:
sugerir `! sudo pacman -U ...` o que lo corra en su terminal.

### Releases

- `app/packaging/` tiene las recetas que usa `release.yml` (Inno Setup, `.deb`, `.rpm`,
  `linux/arch/PKGBUILD` versionado por `BOXHOME_PKGVER`/`BOXHOME_PKGREL`/`BOXHOME_BUNDLE_DIR`).
- Al subir de versión, cambiar **juntos** `version:` de `pubspec.yaml` y `kBoxHomeVersion`
  (`lib/core/updates/app_version.dart`); un test y el workflow verifican que coincidan con el tag.
- Detalle (secretos, firma Android, Pages) en [docs/releases.md](docs/releases.md).

## Git

- Base de trabajo: **`develop`** ("rama DEV"). **Nunca** comitear en `main` (producción).
- Cada tarea en su rama desde `develop`: `feat/<nombre>`, `fix/<nombre>`, `docs/<nombre>`.
  Separar código (`app/`, `branding/`) de documentación (`README.md`, `docs/`).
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
  El lector anónimo baja `inventario.db` y fotos con el `db` del QR, sin sesión
  (`downloadPublicFileContent`): primero por la Drive API con la Clave de API, si el build la trae
  (siempre da la última versión), y si no por la URL pública de Drive, que puede estar cacheada.
- **Google Picker**: con `drive.file`, elegir la carpeta **no** da acceso a su contenido; el invitado
  elige `inventario.db`, `.lock`, `fotos` y `.bak` de a uno.
- **Cerrar sesión no revoca** el token en Google (revocar tira la sesión en todos los dispositivos).
- **Fotos**: JPEG 80 %, máx. 1600 px, solo `fileId` en SQLite, descarga bajo demanda, purgar `.jpg` al vaciar papelera.
- **Navegación tipo navegador**: Back/Forward restauran vista y `scrollOffset` desde estado local,
  sin descargas ni tomar el lock; solo `F5`/`Ctrl+R` o una acción explícita resincroniza.
- **Deep links**: `boxhome://caja/<id_caja>[?folder=<id_carpeta_drive>&db=<id_inventario_db>]` y
  `boxhome://conectar?folder=<id_carpeta_drive>&db=<id_inventario_db>`. El QR de etiquetas y ficha de caja
  lleva `folder`/`db` (`cajaDeepLinkUri`); el texto impreso es el enlace corto. Aceptar siempre el corto.
- **Cero secretos** en el repo (API keys, tokens, `client_secret*.json`, `.db` personales).
- **IA BYOK**: la clave de Gemini solo en `flutter_secure_storage`; nunca en la BD, Drive ni el código.

## UI

- `prototipo/` está desechado: la referencia visual es la app actual + `branding/tokens.json`.
- Mantener la estética existente y `branding/tokens.json` (márgenes, paddings, radios, sombras,
  tipografía, disposición de botones en escritorio y móvil). No rediseñar ni improvisar estilos.
- Usar `BoxHomeTokens` y las primitivas existentes.
- Textos de la UI en **español rioplatense** (voseo: "Escaneá", "Tocá", "Iniciá sesión").
- Si cambiás textos visibles, revisá los tests de widgets (`app/test/`) que buscan por texto.

### Tema y modo oscuro

- Apariencia *Sistema / Claro / Oscuro* en Ajustes → `BoxHomeController.appearance`, persistida en
  `BrowserUxPreferences` (`flutter_secure_storage`, nunca en la BD ni Drive).
- Los colores de `BoxHomeTokens` son **getters** sobre la paleta activa (`BoxHomePalette.light/dark`),
  así que **no pueden ir en expresiones `const`**. `BoxHomeRoot` (`main.dart`) aplica la paleta y
  fuerza el rebuild de todo el árbol al cambiar el brillo.
- `BoxHomeTokens.inkSurface` para fondos "oscuros" (botón `dark`, chips activos) que deben
  distinguirse en ambos temas.
- `BoxHomeFixedColors` (const, paleta clara) solo donde el color no cambia: vista previa PDF y QR
  (siempre oscuro sobre blanco), visor del escáner, consola de sync y toasts.
- La paleta es global: en tests que cambian el tema, resetear con
  `BoxHomeTokens.applyBrightness(Brightness.light)` en `setUp`/`tearDown`.

## Documentación

Si cambia esquema, bloqueo, OAuth, deep links, compartir o estado del proyecto, actualizar
`docs/` (`base_de_datos.md`, `arquitectura.md`, `google_drive_oauth.md`, `status.md`) y el
`README.md` raíz en una rama `docs/*`.

## Forma de trabajo

- Responder al usuario en español (Argentina), de forma concisa.
- Leer el código existente antes de proponer cambios; preferir cambios chicos y acotados.
- Preguntar antes de acciones irreversibles o que salen del repo local (push, borrar ramas, releases).
