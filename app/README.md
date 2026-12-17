# BoxHome — Aplicación Flutter (`app/`)

Código fuente multiplataforma (**Android**, **Windows** y **Linux**) de **BoxHome**, desarrollado en las **Fases 2 a 5** siguiendo estrictamente los tokens de [`../branding/tokens.json`](../branding/tokens.json) y las invariantes de [`../docs/arquitectura.md`](../docs/arquitectura.md).

---

## Arquitectura Implementada (Fases 2 a 6)

* **`lib/core/theme/`**: Tokens cromáticos, tipografías empaquetadas (`Fira Sans` y `DejaVu Sans Mono`), radios, sombras y `ThemeData`.
* **`lib/core/connectivity/`**: Monitor reactivo de conectividad obligatoria (`RNF-04`) con validación DNS y bloqueo modal de interfaz ante pérdida de red.
* **`lib/core/navigation/`**:
  * Controlador lineal unificado `NavigationHistoryController` (`máx. 80` entradas deduplicadas con preservación de `scrollOffset`) para navegación instantánea **Back / Forward** sin tráfico de red redundante ni adquisición de `inventario.db.lock`, limpiando la pila al cambiar o desvincular la carpeta de Google Drive (`RNF-06`).
  * Registro `DraftDirtyRegistry` para interceptar cierres, retrocesos o recargas cuando existen formularios abiertos con cambios pendientes sin guardar.
* **`lib/core/qr/`**:
  * Generador QR propio en Dart (`ISO/IEC 18004`, modo Byte, `ECC M`) y renderizador a PNG nítido (`BoxHomeQr.renderPngBytes`) para compartir invitaciones (`RF-08`).
  * Decodificador de códigos QR desde archivos de imagen (`QrImageDecoder` con `zxing2` + `image`) disponible en Android, Windows y Linux (`RF-06`).
* **`lib/core/deeplinks/`**: Coordinador de enlaces profundos (`app_links` + argumentos CLI de escritorio + registro `AndroidManifest.xml` y `linux/boxhome.desktop`) para `boxhome://caja/<id_caja>` (con sincronización previa en Drive y detección de papelera) y `boxhome://conectar?folder=<id_carpeta_drive>` (`RF-06`, `RF-08`).
* **`lib/core/updates/`**: Versión instalada (`kBoxHomeVersion`, igual a `pubspec.yaml`), comparación SemVer (`AppVersion`) y consulta anónima de la última release en GitHub (`GitHubReleasesUpdateChecker`) para el aviso de nuevas versiones.
* **`packaging/`**: Recetas de empaquetado que usa el workflow de GitHub Releases (Inno Setup, `.deb`, `.rpm`, `PKGBUILD`). Ver [`packaging/README.md`](packaging/README.md).
* **`lib/core/pdf/`**: Motor vectorial de generación y exportación de etiquetas PDF (`package:pdf` con fuentes TTF embebidas) para hojas **A4 (`210 × 297 mm`)** y **Carta (`215.9 × 279.4 mm`)** en plantillas `2 × 4`, `3 × 7` y `1 × 1`, además de rollo continuo para **mini impresora térmica portátil (`57 mm`)** (`RF-05`).
* **`lib/data/local/`**: Motor SQLite (`package:sqlite3` con *Native Assets*) implementando las 4 tablas en `snake_case`, fechas **ISO-8601 UTC**, `PRAGMA foreign_keys = ON`, `CHECK (json_valid(fotos))`, índice virtual `FTS5` (`fts_inventario`) mantenido por triggers automáticos, conteo de referencias de fotos y protección hacia adelante vía `PRAGMA user_version`.
* **`lib/data/drive/`**:
  * Almacenamiento seguro de tokens, credenciales OAuth y preferencias de zoom/barra en `flutter_secure_storage`.
  * Flujo **OAuth 2.0 + PKCE (`S256`)** restringido exclusivamente al alcance no sensible `drive.file` + puente local para **Google Picker**.
  * Cliente **Google Drive REST API v3** y motor de bloqueo exclusivo sobre `inventario.db.lock` (`If-Match: <etag>`, `TTL = 60s`, `PRAGMA integrity_check` y respaldo rotativo `inventario.db.bak`).
* **`lib/data/photos/`**:
  * Compresión automática de fotografías en *Isolate* (`máx. 1600 px` en su lado mayor respetando EXIF, formato JPEG al `80%`).
  * Subida directa por `fileId` a `/fotos/` en Google Drive, descarga estrictamente bajo demanda, caché local en disco y eliminación física coordinada de archivos `.jpg` al quitar fotos o vaciar la papelera.
* **`lib/ui/`**:
  * Shell responsivo escritorio (`> 860 px`) / móvil (`<= 860 px`) en ventana única con `BrowserZoomViewport` (`80%`–`150%`), `BrowserInputInterceptor` (`Mouse 4/5`, `PopScope`, `F5` / `Ctrl+R` / `Ctrl+Shift+R`, `Alt+←/→`, `Alt+Home`, `Ctrl+K`, `Ctrl+F`, `Esc`, `Home`/`End`/`PageUp`/`PageDown` protegiendo `EditableText`), `BrowserFindBar`, menús contextuales en tarjetas y controles opcionales (`← → ↻`) ocultos por defecto.

---

## Comandos Útiles

```bash
# Instalar dependencias
flutter pub get

# Análisis estático
flutter analyze

# Suite completa de pruebas (Fases 2 a 6)
flutter test

# Ejecutar en Linux Desktop (o abrir directamente un enlace profundo)
flutter run -d linux
./build/linux/x64/release/bundle/boxhome "boxhome://caja/14"

# Insertar datos de prueba en inventario.db local para testing
python3 tool/seed_test_data.py --reset
```

### Variables opcionales de compilación (`--dart-define`)

```bash
flutter run -d linux \
  --dart-define=BOXHOME_DESKTOP_CLIENT_ID="tu-client-id.apps.googleusercontent.com" \
  --dart-define=BOXHOME_WEB_CLIENT_ID="tu-web-client-id.apps.googleusercontent.com" \
  --dart-define=BOXHOME_PICKER_API_KEY="AIza..."
```
*(También pueden configurarse desde la propia app en **Compartir y Ajustes → Configurar credenciales OAuth / Picker**, quedando cifradas en `flutter_secure_storage`).*
