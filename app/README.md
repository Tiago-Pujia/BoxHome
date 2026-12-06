# BoxHome — Aplicación Flutter (`app/`)

Código fuente multiplataforma (**Android**, **Windows** y **Linux**) de **BoxHome**, inicializado en la **Fase 2** siguiendo estrictamente los tokens de [`../branding/tokens.json`](../branding/tokens.json), los estilos de [`../prototipo/`](../prototipo/) y las invariantes de [`../docs/arquitectura.md`](../docs/arquitectura.md).

---

## Arquitectura Implementada (Fase 2)

* **`lib/core/theme/`**: Tokens cromáticos, tipografías empaquetadas (`Fira Sans` y `DejaVu Sans Mono`), radios, sombras y `ThemeData`.
* **`lib/core/connectivity/`**: Monitor reactivo de conectividad obligatoria (`RNF-04`) con validación DNS y bloqueo modal de interfaz ante pérdida de red.
* **`lib/core/qr/`**: Generador QR propio en Dart (`ISO/IEC 18004`, modo Byte, `ECC M`) sin dependencias externas.
* **`lib/data/local/`**: Motor SQLite (`package:sqlite3` con *Native Assets*) implementando las 4 tablas en `snake_case`, fechas **ISO-8601 UTC**, `PRAGMA foreign_keys = ON`, `CHECK (json_valid(fotos))`, índice virtual `FTS5` (`fts_inventario`) mantenido por triggers automáticos y protección hacia adelante vía `PRAGMA user_version`.
* **`lib/data/drive/`**:
  * Almacenamiento seguro de tokens y credenciales OAuth en `flutter_secure_storage`.
  * Flujo **OAuth 2.0 + PKCE (`S256`)** restringido exclusivamente al alcance no sensible `drive.file` + puente local para **Google Picker**.
  * Cliente **Google Drive REST API v3** y motor de bloqueo exclusivo sobre `inventario.db.lock` (`If-Match: <etag>`, `TTL = 60s`, `PRAGMA integrity_check` y respaldo rotativo `inventario.db.bak`).
* **`lib/ui/`**: Shell responsivo escritorio (`> 860 px`) / móvil (`<= 860 px`), vistas base, modales, monitor técnico de sincronización y tutorial interactivo OAuth en 5 pasos.

---

## Comandos Útiles

```bash
# Instalar dependencias
flutter pub get

# Análisis estático
flutter analyze

# Suite de pruebas (SQLite + FTS5 + protocolo .lock + widgets/RNF-04)
flutter test

# Ejecutar en Linux Desktop
flutter run -d linux
```

### Variables opcionales de compilación (`--dart-define`)

```bash
flutter run -d linux \
  --dart-define=BOXHOME_DESKTOP_CLIENT_ID="tu-client-id.apps.googleusercontent.com" \
  --dart-define=BOXHOME_WEB_CLIENT_ID="tu-web-client-id.apps.googleusercontent.com" \
  --dart-define=BOXHOME_PICKER_API_KEY="AIza..."
```
*(También pueden configurarse desde la propia app en **Compartir y Ajustes → Configurar credenciales OAuth / Picker**, quedando cifradas en `flutter_secure_storage`).*
