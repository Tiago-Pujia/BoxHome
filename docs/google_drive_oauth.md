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
   * **`Logotipo de la app`** (`Archivo de logotipo que debe subirse` → `Explorar`): subir el isotipo cuadrado de `branding/`.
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
  * Podés mantener la aplicación en estado **Prueba** y listar los correos de prueba en `Usuarios de prueba` (máximo 100 usuarios).
  * **Limitación clave:** mientras permanezca en *Prueba*, Google hace caducar los *refresh tokens* cada **7 días**, obligando a volver a iniciar sesión semanalmente.
* **Para lanzamiento público en GitHub Releases (`En producción`):**
  * Pulsá publicar para pasar a **`En producción`** y completá las comprobaciones en **`Centro de verificación`** (`/auth/verification`): **`Branding status`** (`Ver información de la marca`) y **`Data access status`** (`Ver acceso a los datos`).
  * Como se utiliza exclusivamente `.../auth/drive.file` (no sensible), **no hay auditoría CASA paga** ni límite operativo de usuarios una vez aprobada la marca/alcance.

![Google Auth Platform — Público y límite de usuarios de OAuth](imgs/gcp_3_oauth_publico.png)

---

### Paso 5: Crear los Clientes OAuth 2.0 (`/auth/clients/create`) y Clave de API

Google exige crear **un ID de cliente distinto por plataforma**. Abrí **`Google Auth Platform → Clientes`** (`/auth/clients`) y tocá **`+ Crear cliente`** (`/auth/clients/create`). En **`Tipo de aplicación *`** la consola ofrece: `Aplicación web`, `Android`, `Extensión de Chrome`, `iOS`, `TVs y dispositivos de entrada limitada` y `App de escritorio`.

#### 5.1 Cliente para Android (`.apk`)
1. Seleccioná **`Tipo de aplicación *`: `Android`**.
2. Completá:
   * **`Nombre *`**: por ejemplo `BoxHome Android Release` *(opcionalmente creá otro `BoxHome Android Debug` con la huella de debug)*.
   * **`Nombre del paquete *`**: el `applicationId` definido en `app/android/` (por ejemplo `io.github.tiago_pujia.boxhome`).
   * **`Huella digital del certificado SHA-1 *`**: obtenida desde la terminal sobre tu keystore de firma con:
     ```bash
     keytool -keystore ruta/a/tu-keystore.jks -list -v
     ```
3. *(Opcional)* Podés vincular `Verifica la propiedad de la app` cuando tengas listo el hosting / Asset Links.
4. Pulsá **Crear** y conservá el `Client ID` generado (los clientes Android no llevan `client_secret`).

![Crear ID de cliente de OAuth para Android](imgs/gcp_4_oauth_cliente_android.png)

#### 5.2 Cliente para Escritorio (Windows y Linux)
1. Creá un segundo cliente seleccionando **`Tipo de aplicación *`: `App de escritorio`**.
2. Asigná **`Nombre *`**: `BoxHome Desktop (Windows/Linux)` y pulsá **Crear**.
3. Al finalizar, tocá **Descargar JSON** para bajar el archivo `client_secret_*.json` (bloque `"installed"`).
4. En **BoxHome → Compartir y Ajustes → Configurar credenciales OAuth / Picker**, tocá **Cargar archivo JSON** y seleccioná ese archivo para autocompletar **Client ID Escritorio**, **Client Secret Escritorio** y el **Número de Proyecto GCP (App ID)** sin copiarlos a mano.
5. En `app/` (Windows/Linux) BoxHome ejecuta el flujo **OAuth 2.0 + PKCE** abriendo el navegador del sistema y recibiendo el código de autorización en un servidor *loopback* local (`http://127.0.0.1:<puerto>/oauth2callback`).

#### 5.3 Cliente Web + Clave de API para Google Picker *(cuando se comparta entre cuentas distintas)*
1. En **`+ Crear cliente`**, seleccioná **`Aplicación web`**, definí **`Orígenes autorizados de JavaScript`** y **`URIs de redireccionamiento autorizados`** apuntando a la página de enlace/selector en GitHub Pages o al callback autorizado, y descargá su JSON (`"web"`) para importarlo desde **Cargar archivo JSON** (sin pisar las credenciales de Escritorio ya cargadas).
2. En **`APIs y servicios → Credenciales`** (`/apis/credentials`) → **`+ Crear credenciales → Clave de API`**, generá una clave restringida únicamente por origen HTTP y limitada a la API **`Google Picker API`**.

---

## 4. Flujo Técnico en la App (`app/`) y Seguridad

### Apertura de inventario propio vs carpeta compartida
1. **Dispositivo creador o misma cuenta Google:**
   * BoxHome crea la carpeta raíz en Drive y genera allí una única vez `inventario.db`, `inventario.db.lock` (`status: "free"`) y la subcarpeta `/fotos/`. Como los creó la propia app, `drive.file` autoriza todas las lecturas y escrituras por `fileId` sin pasos extra.
2. **Otro integrante con cuenta Google distinta (`boxhome://conectar?folder=<ID_CARPETA>`):**
   * Tras iniciar sesión OAuth en el nuevo dispositivo, si la carpeta compartida todavía no es accesible bajo el scope `drive.file` de esa cuenta, la app lanza el flujo de autorización con **Google Picker** sobre la carpeta compartida para obtener permiso de la app sobre la carpeta y los archivos del inventario.
   * Todas las escrituras continúan regidas estrictamente por el protocolo optimista descrito en [arquitectura.md](arquitectura.md#3-protocolo-de-sincronización-bloqueo-y-versionado) (`If-Match: <etag>` sobre `lock_file_id`, TTL `60s`, verificación `PRAGMA integrity_check` y control hacia adelante con `PRAGMA user_version`).

### Reglas de seguridad para credenciales y secretos (Regla 4 de `agents.md`)
* **Nunca commitear** archivos `client_secret_*.json`, `.jks` / `.keystore`, contraseñas ni tokens en el repositorio Git.
* Pasar identificadores de compilación para los binarios de release mediante variables de entorno / `--dart-define` en el pipeline de CI o archivos locales ignorados por `.gitignore`.
* Almacenar tokens OAuth de sesión en el dispositivo **exclusivamente** en **`flutter_secure_storage`** (nunca dentro de `inventario.db` ni en texto plano).
* Al cerrar sesión o desconectar el inventario desde **Compartir y Ajustes**, revocar/limpiar los tokens locales y vaciar la pila de historial de navegación (ver Fase 5 en [roadmap.md](roadmap.md)).
