# BoxHome — Aplicación Flutter (`app/`)

Código fuente multiplataforma (**Android**, **Windows** y **Linux**) de **BoxHome**, desarrollado en las **Fases 2, 3 y 4** siguiendo estrictamente los tokens de [`../branding/tokens.json`](../branding/tokens.json), los estilos de [`../prototipo/`](../prototipo/) y las invariantes de [`../docs/arquitectura.md`](../docs/arquitectura.md).

---

## Arquitectura Implementada (Fases 2 a 4)

* **`lib/core/theme/`**: Tokens cromáticos, tipografías empaquetadas (`Fira Sans` y `DejaVu Sans Mono`), radios, sombras y `ThemeData`.
* **`lib/core/connectivity/`**: Monitor reactivo de conectividad obligatoria (`RNF-04`) con validación DNS y bloqueo modal de interfaz ante pérdida de red.
* **`lib/core/qr/`**:
  * Generador QR propio en Dart (`ISO/IEC 18004`, modo Byte, `ECC M`) y renderizador a PNG nítido (`BoxHomeQr.renderPngBytes`) para compartir invitaciones (`RF-08`).
  * Decodificador de códigos QR desde archivos de imagen (`QrImageDecoder` con `zxing2` + `image`) disponible en Android, Windows y Linux (`RF-06`).
* **`lib/core/deeplinks/`**: Coordinador de enlaces profundos (`app_links` + argumentos CLI de escritorio + registro `AndroidManifest.xml` y `linux/boxhome.desktop`) para `boxhome://caja/<id_caja>` (con sincronización previa en Drive y detección de papelera) y `boxhome://conectar?folder=<id_carpeta_drive>` (`RF-06`, `RF-08`).
* **`lib/core/pdf/`**: Motor vectorial de generación y exportación de etiquetas PDF (`package:pdf` con fuentes TTF embebidas) para hojas **A4 (`210 × 297 mm`)** y **Carta (`215.9 × 279.4 mm`)** en plantillas `2 × 4` (8/hoja), `3 × 7` (21/hoja) y `1 × 1` (individual grande), además de formato continuo de alto contraste para **mini impresora térmica portátil (`57 mm`)** (`RF-05`).
* **`lib/data/local/`**: Motor SQLite (`package:sqlite3` con *Native Assets*) implementando las 4 tablas en `snake_case`, fechas **ISO-8601 UTC**, `PRAGMA foreign_keys = ON`, `CHECK (json_valid(fotos))`, índice virtual `FTS5` (`fts_inventario`) mantenido por triggers automáticos, conteo de referencias de fotos y protección hacia adelante vía `PRAGMA user_version`.
* **`lib/data/drive/`**:
  * Almacenamiento seguro de tokens y credenciales OAuth en `flutter_secure_storage`.
  * Flujo **OAuth 2.0 + PKCE (`S256`)** restringido exclusivamente al alcance no sensible `drive.file` + puente local para **Google Picker**.
  * Cliente **Google Drive REST API v3** y motor de bloqueo exclusivo sobre `inventario.db.lock` (`If-Match: <etag>`, `TTL = 60s`, `PRAGMA integrity_check` y respaldo rotativo `inventario.db.bak`).
* **`lib/data/photos/`**:
  * Compresión automática de fotografías en *Isolate* (`máx. 1600 px` en su lado mayor respetando EXIF, formato JPEG al `80%`).
  * Subida directa por `fileId` a `/fotos/` en Google Drive, descarga estrictamente bajo demanda, caché local en disco y eliminación física coordinada de archivos `.jpg` al quitar fotos o vaciar la papelera.
* **`lib/ui/`**: Shell responsivo escritorio (`> 860 px`) / móvil (`<= 860 px`), CRUD completo de almacenes, cajas (con reubicación), productos y catálogo opcional, movimiento atómico rápido entre cajas (`RF-04`), escáner QR con cámara en vivo (`mobile_scanner`) + lectura desde imagen + ingreso manual `#ID`, exportación/impresión de etiquetas PDF, compartición de carpeta por enlace/QR y papelera con purga física (`RF-09`).

---

## Comandos Útiles

```bash
# Instalar dependencias
flutter pub get

# Análisis estático
flutter analyze

# Suite de pruebas (SQLite + FTS5 + protocolo .lock + fotos/papelera + QR/DeepLinks/PDF + widgets)
flutter test

# Ejecutar en Linux Desktop (o abrir directamente un enlace profundo)
flutter run -d linux
./build/linux/x64/release/bundle/boxhome "boxhome://caja/14"
```

### Variables opcionales de compilación (`--dart-define`)

```bash
flutter run -d linux \
  --dart-define=BOXHOME_DESKTOP_CLIENT_ID="tu-client-id.apps.googleusercontent.com" \
  --dart-define=BOXHOME_WEB_CLIENT_ID="tu-web-client-id.apps.googleusercontent.com" \
  --dart-define=BOXHOME_PICKER_API_KEY="AIza..."
```
*(También pueden configurarse desde la propia app en **Compartir y Ajustes → Configurar credenciales OAuth / Picker**, quedando cifradas en `flutter_secure_storage`).*
