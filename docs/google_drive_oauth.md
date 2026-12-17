# Guía de Configuración de Google Drive y OAuth 2.0

Este documento detalla el procedimiento completo para habilitar e integrar **Google Drive API v3** y **Google Picker** en **BoxHome** (`app/`), verificado directamente sobre la interfaz vigente de la **Consola de Google Cloud** (`https://console.cloud.google.com`) bajo las invariantes de [arquitectura.md](arquitectura.md) y [agents.md](agents.md).

---

## 1. Estrategia de Alcances (`drive.file` vs `drive`)

**BoxHome** utiliza el alcance **no sensible** **`https://www.googleapis.com/auth/drive.file`** en lugar de `https://www.googleapis.com/auth/drive`:

* **`.../auth/drive.file`** (*"Ver, editar, crear y borrar solo los archivos específicos de Google Drive que usas con esta app"*): figura dentro de **`Tus permisos no sensibles`** (sin ícono de candado). Permite publicar la aplicación en producción para cualquier usuario general sin exigir la auditoría paga de seguridad (*CASA*) que Google impone a los alcances restringidos.
* **`.../auth/drive`**: figura con candado como permiso restringido de acceso total a todo el Drive del usuario. **No debe habilitarse en BoxHome.**

---

## 2. Mapa de Rutas Verificadas en Google Cloud Console

Todas las rutas a continuación corresponden a la consola oficial (`https://console.cloud.google.com`):

| Sección / Pantalla | Ruta de navegación en menú | Path relativo de URL |
| :--- | :--- | :--- |
| **Biblioteca de APIs** | `Menú de navegación (☰) → Productos → APIs y servicios → Biblioteca` | `/apis/library` |
| **Google Drive API** | `Biblioteca → buscar "Google Drive API"` | `/apis/library/drive.googleapis.com` |
| **Google Picker API** | `Biblioteca → buscar "Google Picker API"` | `/apis/library/picker.googleapis.com` |
| **Credenciales (Claves / OAuth / Servicios)** | `APIs y servicios → Credenciales` | `/apis/credentials` |
| **Entrada OAuth (redirige a Google Auth Platform)** | `APIs y servicios → Pantalla de consentimiento de OAuth` | `/apis/credentials/consent` → `/auth/overview` |
| **Información de la marca (Branding)** | `Google Auth Platform → Información de la marca` | `/auth/branding` |
| **Público (Testing / Producción)** | `Google Auth Platform → Público` | `/auth/audience` |
| **Clientes OAuth 2.0** | `Google Auth Platform → Clientes` | `/auth/clients` |
| **Crear cliente OAuth** | `Google Auth Platform → Clientes → + Crear cliente` | `/auth/clients/create` |
| **Acceso a los datos (Scopes)** | `Google Auth Platform → Acceso a los datos` | `/auth/scopes` |
| **Centro de verificación** | `Google Auth Platform → Centro de verificación` | `/auth/verification` |

*(Nota: la antigua ruta `/apis/consent` ya no es válida; desde `APIs y servicios → Pantalla de consentimiento de OAuth` la consola redirige automáticamente a **Google Auth Platform** en `/auth/overview`.)*

---

## 3. Paso a Paso en Google Cloud Console

### Paso 1: Crear el proyecto y habilitar las APIs necesarias

1. Ingresá a [Google Cloud Console](https://console.cloud.google.com/) y creá o seleccioná el proyecto dedicado (por ejemplo, `BoxHome`).
2. Abrí **`Menú de navegación (☰) → Productos → APIs y servicios → Biblioteca`** (`/apis/library`).
3. En el buscador de **`Biblioteca de APIs`**, buscá **`Google Drive API`**, abrí su ficha (`/apis/library/drive.googleapis.com`) y presioná **Habilitar** *(si ya está habilitada mostrará `API habilitada` y los botones `Administrar` / `Probar esta API`)*.

![Biblioteca de APIs en Google Cloud Console — Google Drive API](imgs/gcp_1_biblioteca_drive.png)

4. Volvé a **`Biblioteca de APIs`**, buscá **`Google Picker API`** (`/apis/library/picker.googleapis.com`) y presioná **Habilitar**.
   * *Por qué se habilita:* cuando un segundo integrante del hogar usa otra cuenta de Google sobre la carpeta compartida, necesita autorizar la carpeta/recursos mediante **Google Picker** para que el alcance `drive.file` le otorgue visibilidad a la app.

---

### Paso 2: Configurar la marca en Google Auth Platform (`/auth/branding`)

1. Abrí **`APIs y servicios → Pantalla de consentimiento de OAuth`** (redirige a **Google Auth Platform**) y entrá en **`Información de la marca`** (`/auth/branding`).
2. Completá los campos mostrados por la consola:
   * **`Nombre de la aplicación`**: `BoxHome`
   * **`Correo electrónico de asistencia al usuario`**: correo de soporte del proyecto.
   * **`Logotipo de la app`** (`Archivo de logotipo que debe subirse` → `Explorar`): opcional. Subir el isotipo cuadrado de `branding/` obliga a verificar la marca antes de publicar (ver [Paso 6](#paso-6-última-etapa-publicar-la-app-en-producción-authaudience)); si no querés esperar esa verificación, dejalo vacío.
   * **`Dominio de la app`**:
     * **`Página principal de la aplicación`**: URL del sitio informativo (GitHub Pages / repositorio).
     * **`Vínculo a la Política de Privacidad de la aplicación`**: enlace público a la política de privacidad explicando el uso acotado a la carpeta del inventario en Drive.
     * **`Vínculo a las Condiciones del Servicio de la aplicación`**: enlace público a los términos/licencia GPL-3.0.
     * **`Dominios autorizados`** (`Agregar un dominio`): dominio de tu GitHub Pages o dominio donde se sirva el selector web.
   * **`Información de contacto del desarrollador`**: correo de contacto administrativo.
3. Guardá los cambios con **Guardar**.

---

### Paso 3: Seleccionar alcances en *Acceso a los datos* (`/auth/scopes`)

1. En el menú lateral de **Google Auth Platform**, entrá a **`Acceso a los datos`** (`/auth/scopes`).
2. Hacé clic en **`Agregar o quitar permisos`** para abrir el panel **`Actualiza los permisos seleccionados`**.
3. En el filtro de tabla (`Filtro`), filtrá por **`Google Drive API`** y marcá **únicamente**:
   * **`.../auth/drive.file`** — *"Ver, editar, crear y borrar solo los archivos específicos de Google Drive que usas con esta app"* (aparece sin ícono de candado).
4. Opcionalmente podés sumar `openid` / `email` / `profile` (también no sensibles) si deseás mostrar la cuenta conectada en **Compartir y Ajustes**.
5. Confirmá con **Actualizar** en el panel lateral y verificá que el permiso aparezca bajo la sección **`Tus permisos no sensibles`** (con **`Tus permisos sensibles`** y **`Tus permisos restringidos`** vacíos). Guardá abajo con **Save**.

![Google Auth Platform — Selección de alcances en Acceso a los datos](imgs/gcp_2_oauth_alcances.png)

> ⚠️ **Advertencia:** No selecciones `.../auth/drive`, `.../auth/docs` ni `.../auth/drive.metadata*` (tienen candado en `Actualiza los permisos seleccionados`), ya que convierten la app en sensible/restringida y bloquean la publicación gratuita sin auditoría.

---

### Paso 4: Configurar Público y Publicación (`/auth/audience` y `/auth/verification`)

En el menú lateral, abrí **`Público`** (`/auth/audience`):

* **`Tipo de usuario`**: **`Usuarios externos`** (`Marcar como interno` permanece deshabilitado fuera de organizaciones de Google Workspace).
* **Durante desarrollo / pruebas privadas (`Prueba`):**
  * Podés mantener la aplicación en estado **Prueba** y listar los correos autorizados en `Usuarios de prueba` (máximo 100 usuarios).
  * **Limitación clave:** mientras permanezca en *Prueba*, Google hace caducar los *refresh tokens* cada **7 días** (no se pierde ningún dato; simplemente pide volver a tocar *"Iniciar sesión con Google Drive"*).
* **Para uso continuo o lanzamiento público (`En producción`):** se hace como **última etapa**, una vez que todo funciona en *Prueba*. Ver [Paso 6](#paso-6-última-etapa-publicar-la-app-en-producción-authaudience).

> ⚠️ Si al iniciar sesión Google muestra *"BoxHome no completó el proceso de verificación de Google… Error 403: access_denied"*, la app sigue en **Prueba** y esa cuenta no figura en `Usuarios de prueba`: agregala ahí (`+ Add users`) o publicá la app (Paso 6).

![Google Auth Platform — Público y límite de usuarios de OAuth](imgs/gcp_3_oauth_publico.png)

---

### Paso 5: Crear Cliente OAuth 2.0 (`/auth/clients/create`) y Clave de API

Abrí **`Google Auth Platform → Clientes`** (`/auth/clients`) y tocá **`+ Crear cliente`** (`/auth/clients/create`).

#### 5.1 Cliente OAuth principal (`App de escritorio`, bloque `"installed"`) — Windows, Linux y Android
1. Seleccioná **`Tipo de aplicación *`: `App de escritorio`**.
2. Asigná **`Nombre *`**: `BoxHome` y pulsá **Crear**.
3. Al finalizar, tocá **Descargar JSON** para bajar el archivo `client_secret_*.json` (bloque `"installed"`).
4. En **BoxHome → Compartir y Ajustes → Configurar credenciales OAuth / Picker**, tocá **Cargar archivo JSON** y seleccioná ese archivo para autocompletar **Client ID Escritorio**, **Client Secret Escritorio** y el **Número de Proyecto GCP (App ID)** sin copiarlos a mano.
5. En `app/` (Windows, Linux y Android), BoxHome ejecuta el flujo **OAuth 2.0 + PKCE (`S256`)** abriendo el navegador del sistema y recibiendo el código en un servidor *loopback* local (`http://127.0.0.1:<puerto>/oauth2callback`). En Android, tras completar la autorización la página redirige automáticamente a `boxhome://oauth-return` para devolver BoxHome al primer plano antes de canjear el token (evitando bloqueos DNS en segundo plano de Android/Samsung).

*(Opcional: si deseás crear también un cliente nativo de tipo `Android`, cargá el `applicationId` `io.github.tiago_pujia.boxhome` y la huella SHA-1 obtenida con `keytool -keystore ruta/a/tu-keystore.jks -list -v`.)*

![Crear ID de cliente de OAuth para Android](imgs/gcp_4_oauth_cliente_android.png)

#### 5.2 Clave de API para Google Picker y Modo Solo Lectura sin cuenta
*(No hace falta crear un cliente OAuth Web adicional: Google Picker reutiliza directamente el `access_token` activo de la sesión).*

1. Abrí **`APIs y servicios → Credenciales`** (`/apis/credentials`) → **`+ Crear credenciales → Clave de API`**.
2. Editá la clave recién creada (`AIza...`):
   * **Nombre:** `BoxHome Google Picker`
   * **Restricciones de aplicación:** **Ninguna** o **Sitios web** agregando `http://127.0.0.1/*` (el puente local de Picker se sirve en `127.0.0.1`).
   * **Restricciones de API:** elegí **Restringir clave** y marcá únicamente:
     * **`Google Picker API`** *(para autorizar carpetas compartidas entre distintas cuentas Google bajo `drive.file`)*.
     * **`Google Drive API`** *(solo para QR viejos sin el parámetro `db`; la lectura sin cuenta con el QR actual **no usa la Clave de API**)*.
3. Guardá los cambios y cargá esa clave en **Clave de API de Google Picker** (o en el archivo `--dart-define-from-file` de compilación).

#### 5.3 Preconfiguración en compilaciones oficiales (`--dart-define-from-file`)
Para distribuir binarios (`.apk`, paquete de Arch, etc.) listos para usar por cualquier persona sin tener que importar un `.json` ni claves manualmente, creá un archivo local **fuera del repositorio** (por ejemplo `~/.config/boxhome/oauth_defines.json` con `chmod 600`):

```json
{
  "BOXHOME_DESKTOP_CLIENT_ID": "<tu-client-id>",
  "BOXHOME_DESKTOP_CLIENT_SECRET": "<tu-client-secret>",
  "BOXHOME_PICKER_APP_ID": "<numero-de-proyecto-gcp>",
  "BOXHOME_PICKER_API_KEY": "<tu-api-key>"
}
```

Y compilá pasando `--dart-define-from-file="$HOME/.config/boxhome/oauth_defines.json"`:
```bash
flutter build linux --release --dart-define-from-file="$HOME/.config/boxhome/oauth_defines.json"
flutter build apk --release --dart-define-from-file="$HOME/.config/boxhome/oauth_defines.json"
```

---

### Paso 6 (última etapa): Publicar la app en producción (`/auth/audience`)

Hacelo recién cuando el inicio de sesión, la carpeta compartida, Google Picker y el modo solo lectura ya funcionen con los `Usuarios de prueba`.

1. Abrí **`Google Auth Platform → Público`** ([`/auth/audience`](https://console.cloud.google.com/auth/audience)) con el proyecto de BoxHome seleccionado.
2. En **`Estado de publicación`**, pulsá **Publicar aplicación** y confirmá para pasar de **`Prueba`** a **`En producción`**.
3. Resultado:
   * Cualquier cuenta de Google puede iniciar sesión, sin cargarla en `Usuarios de prueba` (desaparece el `Error 403: access_denied`).
   * Los *refresh tokens* dejan de vencer a los 7 días.
4. **Verificación:** como BoxHome solo pide `.../auth/drive.file` (no sensible), **no hace falta la verificación de alcances** ni la auditoría CASA.
   * Si subiste un **logotipo** en [`Información de la marca`](https://console.cloud.google.com/auth/branding), Google exige **verificar la marca** en **`Centro de verificación`** ([`/auth/verification`](https://console.cloud.google.com/auth/verification)): hasta que se apruebe puede mostrarse la pantalla de *"app no verificada"*. Para evitarlo, dejá el logo vacío.
   * Revisá antes que **`Nombre de la aplicación`** diga exactamente `BoxHome`: es lo que ve el usuario en la pantalla de consentimiento.
5. Probá iniciar sesión con una cuenta que **no** estaba en `Usuarios de prueba` para confirmar que el acceso quedó abierto.

---

## 4. Flujo Técnico en la App (`app/`), Compartición y Seguridad

### Apertura de inventario propio vs carpeta compartida
1. **Dispositivo creador o misma cuenta Google:**
   * BoxHome crea la carpeta raíz en Drive y genera allí una única vez `inventario.db`, `inventario.db.lock` (`status: "free"`), `inventario.db.bak` y la subcarpeta `/fotos/`. Como los creó la propia app, `drive.file` autoriza todas las lecturas y escrituras por `fileId` sin pasos extra.
   * Si volvés a instalar BoxHome o iniciás sesión en otro dispositivo con tu misma cuenta, el asistente **Crear o vincular carpeta en Google Drive** descubre automáticamente tus carpetas existentes (`name = 'inventario.db' and trashed = false`) para reconectarlas en 1 clic, o acepta pegar un enlace `https://drive.google.com/drive/folders/...` o `boxhome://conectar?folder=...`.
2. **Invitar a otro integrante como Editor (**Agregar persona**):**
   * En **Compartir y Ajustes**, tocá **Agregar persona** e ingresá el correo de Google del familiar. BoxHome otorga permiso de **Editor** (`role: writer`) sobre la carpeta mediante `POST /drive/v3/files/{folderId}/permissions`, muestra la lista de **Personas con acceso** y permite revocar permisos con `×`.
   * El invitado escanea el QR (`boxhome://conectar?folder=<ID>&db=<ID>`), toca **Conectar dispositivo** e inicia sesión con su Google. Si es la primera vez desde esa cuenta, BoxHome abre **Google Picker automáticamente** en la pestaña **Invitación**, que muestra solo la carpeta del QR: se toca la carpeta y **Seleccionar**, una sola vez. Con `drive.file`, elegir la carpeta da acceso a su contenido (`inventario.db`, `.lock`, `.bak` y `/fotos/`), así que no hace falta elegir los archivos de a uno. Después vuelve solo a la app (`boxhome://oauth-return`).
3. **Acceso anónimo en modo Solo lectura sin cuenta:**
   * Está **siempre habilitado**: al vincular la carpeta (y en cada arranque con sesión) la app crea automáticamente el permiso `type: anyone, role: reader` si falta. No hay casilla para desactivarlo.
   * El QR lleva el `fileId` de `inventario.db` (`boxhome://conectar?folder=<ID>&db=<ID>`). Sin sesión, la app baja la base y las fotos por la URL pública de descarga de Drive (`drive.usercontent.google.com/download?id=<fileId>&export=download`), sin Clave de API ni configuración en Google Cloud: alcanza con el permiso `anyone: reader`. Si la carpeta no es pública, Google responde con una página HTML y la app muestra el aviso con **Iniciar sesión**.
   * Limitaciones: sin metadatos, el lector anónimo ve la carpeta como *Inventario Compartido* y baja la base completa en cada actualización (`F5`). Los QR viejos sin `db` usan la Clave de API como antes.
   * Quien escanee el QR desde una app recién instalada puede elegir **Ver sin cuenta (solo lectura)** para explorar almacenes, cajas, búsqueda FTS5 y fotos sin iniciar sesión. Todas las escrituras permanecen bloqueadas y se muestra una barra superior con el botón **Iniciar sesión para editar** para promover el acceso cuando quiera.
4. **Sincronización optimista en segundo plano y protocolo `.lock`:**
   * Las escrituras actualizan SQLite local al instante y se encolan de forma serializada hacia Google Drive mostrando el avance porcentual (`Subiendo cambios · XX%`) en la barra superior.
   * Cada escritura en Drive continúa regida estrictamente por el protocolo optimista de [arquitectura.md](arquitectura.md#3-protocolo-de-sincronización-bloqueo-y-versionado) (`If-Match: <etag>` sobre `lock_file_id`, TTL `60s`, verificación `PRAGMA integrity_check` y control hacia adelante con `PRAGMA user_version`).

### Reglas de seguridad para credenciales y secretos (Regla 4 de `agents.md`)
* **Nunca commitear** archivos `client_secret_*.json`, `oauth_defines.json`, `.jks` / `.keystore`, contraseñas ni tokens en el repositorio Git.
* Pasar identificadores de compilación para los binarios de release mediante `--dart-define-from-file` o secretos de CI fuera del repositorio.
* Almacenar tokens OAuth de sesión en el dispositivo **exclusivamente** en **`flutter_secure_storage`** (o en la **bóveda local cifrada** `0600` con SHA-256 CTR + HMAC-SHA256 cuando un escritorio Linux no dispone de KWallet ni `gnome-keyring`), nunca dentro de `inventario.db` ni en texto plano.
* Al cerrar sesión o desvincular el inventario desde **Compartir y Ajustes**, revocar/limpiar los tokens locales, limpiar caché de fotos y vaciar la pila de historial de navegación (ver Fase 5 en [roadmap.md](roadmap.md)).
