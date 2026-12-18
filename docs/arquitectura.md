# Arquitectura Técnica y Stack Tecnológico

## 1. Arquitectura General del Sistema

**BoxHome** utiliza una arquitectura de **copia de trabajo SQLite local sincronizada con bloqueo remoto** sobre una carpeta compartida en Google Drive, eliminando por completo la necesidad de servidores propios o bases de datos centralizadas mantenidas por terceros.

* **Conexión activa obligatoria:** Para evitar operar con información desactualizada o producir conflictos de edición, **no se permite interactuar con la aplicación sin conexión a Internet**. Si el dispositivo pierde conectividad, BoxHome bloquea la interacción mostrando un aviso hasta restablecer la red.
* **Velocidad en sesión:** Una vez sincronizado el archivo `inventario.db` al abrir o refrescar la app, las lecturas y búsquedas en sesión se resuelven al instante sobre la copia local SQLite (`FTS5`), descargando las imágenes JPEG únicamente bajo demanda y coordinando toda escritura mediante el protocolo de bloqueo remoto.

![Arquitectura General del Sistema](imgs/arquitectura_sistema.png)

---

## 2. Modelo de Colaboración sin Cuentas

* **Sin registro ni login interno:** La aplicación está pensada para **cualquier usuario general** y no implementa un sistema propio de usuarios, contraseñas ni roles.
* **Carpeta compartida en Google Drive:** Al crear un inventario, BoxHome genera una carpeta raíz en Google Drive que agrupa:
  * `inventario.db` (base de datos SQLite compartida)
  * `inventario.db.lock` (archivo de bloqueo único y persistente)
  * `/fotos/` (subcarpeta con imágenes JPEG)
  Todos los dispositivos vinculados trabajan contra esa misma carpeta.
* **Autenticación OAuth apta para público general:** Para evitar solicitar permisos invasivos sobre todo el Drive del usuario (y no depender de auditorías de seguridad pagas frente a Google), la app se apoya en el permiso no restringido `drive.file` (el procedimiento completo paso a paso en Google Cloud Console está documentado en [google_drive_oauth.md](google_drive_oauth.md)):
  * Si los dispositivos del hogar utilizan la misma cuenta de Google, acceden automáticamente a todos los archivos creados por BoxHome.
  * Si se vinculan cuentas de Google distintas sobre la carpeta compartida, el usuario autoriza el acceso inicial a los recursos compartidos mediante el selector oficial (*Google Picker*) y las fotos se referencian de forma directa por su `fileId`.
* **Vinculación rápida por QR o enlace:** Para sumar a otra persona o dispositivo al inventario, se genera desde la app un **código QR** o **enlace compartible** (`boxhome://conectar?folder=<ID_CARPETA_DRIVE>&db=<ID_INVENTARIO_DB>`). El parámetro `db` (`fileId` de `inventario.db`) permite la **lectura sin cuenta**: quien escanea sin iniciar sesión baja la base y las fotos por la URL pública de descarga de Drive (`drive.usercontent.google.com/download?id=<fileId>`), gracias al permiso `anyone: reader` de la carpeta, sin sesión ni Clave de API. Los enlaces viejos sin `db` siguen aceptándose (caen al camino anterior con Clave de API).
* **Permisos simétricos:** Cualquier persona con acceso de edición a la carpeta compartida cuenta con las mismas capacidades para **consultar, insertar, modificar, enviar a papelera o restaurar** almacenes, cajas y productos.

---

## 3. Protocolo de Sincronización, Bloqueo y Versionado

Dado que el inventario reside en una carpeta compartida de Google Drive y múltiples personas pueden editarlo desde distintos dispositivos, se aplica un **protocolo de bloqueo exclusivo con validación optimista (`ETag`)**, evitando el problema clásico de Drive donde crear archivos por nombre puede producir duplicados con distinto `fileId`.

![Protocolo de Sincronización y Bloqueo](imgs/protocolo_bloqueo.png)

### Reglas del Mecanismo de Bloqueo y Sincronización

1. **Archivo `.lock` único y persistente:**
   Al crear la carpeta del inventario en Google Drive se inicializa **una sola vez** el archivo `inventario.db.lock` (cuyo `lock_file_id` permanece fijo). Nunca se borra ni recrea desde cero; su contenido JSON indica el estado actual:
   ```json
   {
     "status": "locked",
     "device_id": "uuid-dispositivo",
     "expires_at": "2026-12-02T03:51:00Z"
   }
   ```
2. **Adquisición atómica mediante `If-Match` (`ETag`):**
   * Para escribir, el cliente lee `inventario.db.lock` junto con su `etag` actual en Google Drive API v3.
   * Si `status == "free"` o `expires_at` ya venció, envía una actualización sobre ese mismo `lock_file_id` incluyendo la cabecera HTTP condicional **`If-Match: <etag>`**. Si otro dispositivo tomó el bloqueo milisegundos antes, Google Drive rechaza la petición (`412 Precondition Failed`), impidiendo condiciones de carrera.
3. **Lectura conectada sin bloqueo:**
   Consultar cajas o buscar productos utiliza la copia local sincronizada al abrir/refrescar la app (requiriendo conexión activa), sin bloquear a otros usuarios.
4. **Escritura verificada y liberación:**
   Una vez adquirido el bloqueo, la app obtiene la última revisión de `inventario.db`, verifica integridad (`PRAGMA integrity_check`), ejecuta la transacción SQLite, sube `inventario.db` validando su `etag` / `headRevisionId` y finalmente actualiza `inventario.db.lock` a `status: "free"`.
   * **Instantánea local del remoto:** cada dispositivo guarda una copia byte a byte del último `inventario.db` que bajó o subió (`inventario.remote.db` en su espacio de trabajo). A diferencia de la copia de trabajo, nunca contiene cambios optimistas pendientes. Antes de descargar, la app pide solo los metadatos del archivo: si el `md5Checksum` remoto coincide con el de la instantánea, reutiliza esa copia y omite la descarga del contenido. Aplica tanto a las escrituras como al refresco (`F5` / `Ctrl+R`). Si Drive no informa `md5Checksum`, se descarga siempre.
   * **Reintento seguro ante `412`:** si la subida es rechazada con `412` después de reutilizar la instantánea, la app repite una sola vez la operación con descarga completa sin soltar el `.lock`, y deja de reutilizar la instantánea en las escrituras del resto de la sesión.
5. **Expiración por TTL (*Time-To-Live*):**
   El bloqueo expira automáticamente tras un tiempo acotado (por ejemplo, `60 segundos`), permitiendo recuperar el inventario si un dispositivo pierde red o se cierra a mitad de una operación.
6. **Respaldo previo automático:**
   Se conserva el historial de revisiones de Google Drive (o un archivo `inventario.db.bak` rotativo en la carpeta) ante cortes imprevistos.
7. **Versionado de esquema (`PRAGMA user_version`):**
   * El archivo SQLite almacena la versión entera de su estructura en `PRAGMA user_version`.
   * **Protección hacia adelante:** Si un dispositivo abre un `inventario.db` con un `user_version` **superior** al soportado por la versión instalada de BoxHome, la app detiene la carga y solicita al usuario actualizar BoxHome desde GitHub Releases antes de continuar, garantizando que una versión antigua jamás corrompa migraciones nuevas.
   * **Migración automática:** Si `user_version` es **inferior**, la app adquiere el `.lock`, ejecuta las migraciones SQL incrementales dentro de una transacción y actualiza `user_version`.

---

## 4. Gestión y Optimización de Fotos

* **Compresión antes de subir:** Antes de subirse a la subcarpeta `/fotos/` de Google Drive, cada imagen se redimensiona automáticamente a un máximo de **`1600 px` en su lado mayor** y se comprime en formato **JPEG al `80%` de calidad** (~150–300 KB por foto).
* **Referencia directa por `fileId`:** Las columnas `fotos` en SQLite almacenan un JSON array con los `fileId` de Google Drive (ej. `["1aBcDeFgHiJkLmNoPqRs"]`), manteniendo el `.db` liviano y permitiendo descargar cada foto en una única petición HTTP directa sin búsquedas por nombre.
* **Descarga bajo demanda y caché local:** Las fotos **solo se descargan cuando el usuario las solicita** (al abrir el detalle y ver la galería), con una única petición de contenido (`alt=media`, sin pedir metadatos, ya que son inmutables), almacenándose en caché local del dispositivo para evitar descargas repetidas.
* **Purga sincronizada:** Al eliminar definitivamente un elemento desde **Archivados / Papelera**, además de borrar el registro en SQLite, la aplicación elimina de Google Drive los archivos `.jpg` asociados en `/fotos/` para no acumular espacio innecesario.
* **Barrido de fotos huérfanas:** Si una foto se sube a `/fotos/` pero la transacción SQLite falla después, el `.jpg` queda sin referencia. Tras un refresco exitoso, con sesión de Google iniciada, sin cambios pendientes y como máximo **una vez cada 7 días por dispositivo**, la app lista `/fotos/` (paginando) y borra los archivos que no figuran en ninguna fila de `inventario.db`, incluidas las de la papelera. Solo se borran fotos con **más de 24 h** de antigüedad, para no tocar subidas de otro dispositivo cuya transacción todavía no se confirmó. Los archivos que la cuenta no puede borrar (por ejemplo, de otra cuenta) se registran en la consola de sincronización y se omiten.

---

## 5. Stack Tecnológico y Soporte Multiplataforma

| Capa / Responsabilidad | Tecnología / Estrategia | Detalle |
| :--- | :--- | :--- |
| **Framework UI & App** | **Flutter (Dart)** | Base de código única para móvil y escritorio, con estilos, márgenes, botones y componentes definidos por [branding/tokens.json](../branding/tokens.json) (`BoxHomeTokens`) y las primitivas de `app/lib/ui/widgets/`. |
| **Base de Datos** | **SQLite** (`sqlite3` + `sqlite3_flutter_libs` / `drift`) | Empaqueta la misma versión compilada de SQLite con `FTS5`, `JSON1` y `PRAGMA user_version` en todo sistema. |
| **Sincronización Nube** | **Google Drive REST API v3** (`drive.file` + Google Picker) | Carpeta compartida con `.db`, `.lock` persistente (`If-Match` / `etag`) y fotos JPEG (`1600 px`, `80%`). |
| **QR, PDF & Deep Links** | Generación QR + PDF A4/Carta (grilla e individual) + Escáner + `app_links` | Etiquetas listas para imprimir y apertura directa por URI. |
| **Almacenamiento Seguro** | **`flutter_secure_storage`** | Resguardo local cifrado de credenciales y de la API Key propia de Gemini (BYOK). |
| **Android** | `.apk` (descarga directa en GitHub Releases) | Cámara nativa para QR y deep links, sin depender de tienda paga. |
| **Windows** | Instalador nativo `.exe` | Gestión de inventario e impresión de etiquetas PDF desde escritorio. |
| **Linux** | Paquetes nativos: **Arch** (`.pkg.tar.zst` / `PKGBUILD`), `.deb` (Debian/Ubuntu) y `.rpm` (Fedora) | Empaquetado nativo para las principales distribuciones (sin modo portable). |
| **iOS (iPhone) y macOS** | **Documentado — Implementación a futuro** | Sujeto a restricciones de Apple para instalación sin tienda oficial paga. |

### Consistencia Visual y de Interacción

La referencia visual es la **propia app Flutter (`app/`)** junto con `branding/tokens.json`. El prototipo web de la Fase 1 (`prototipo/`) sirvió para validar las pantallas iniciales, pero está **desechado**: no se mantiene ni se usa como referencia.
* Conservar la paleta, tipografías (`Fira Sans` / `DejaVu Sans Mono`), radios, elevaciones, márgenes, paddings, grillas y disposición de botones tanto en escritorio como en móvil, usando `BoxHomeTokens` y las primitivas existentes (`BoxHomeButton`, `BoxHomeCard`, `BoxHomePill`, etc.) en lugar de estilos improvisados.
* Mantener la ubicación de controles en filas/tarjetas, los marcos de miniatura (incluido el estado vacío *"No hay ninguna foto"*), los modales y el comportamiento responsivo (escritorio `> 860 px` / móvil `<= 860 px`).

### Modo Oscuro y Paleta Dinámica

* **Selector de apariencia:** En **Compartir y Ajustes → Navegación y Apariencia** el usuario elige *Sistema / Claro / Oscuro*. La preferencia (`appearance`) se guarda localmente junto a `uiScale` y `showBrowserToolbar` en `BrowserUxPreferences` (`flutter_secure_storage`); nunca se escribe en `inventario.db` ni en Drive y no toma el `.lock`. Por defecto sigue al sistema operativo.
* **Paleta dinámica:** `BoxHomeTokens` expone los colores como *getters* sobre la paleta activa (`BoxHomePalette.light` / `BoxHomePalette.dark`). La paleta oscura parte de `colors.dark` de `branding/tokens.json`: la escala de grises se invierte con tonos neutros sin tinte azul (lienzo `#121214`, superficie `#1C1C1F`, bordes `#3F3F46`, textos `#FAFAFA` / `#D4D4D8` / `#A1A1AA`) y los acentos Kraft Ámbar y semánticos se aclaran para mantener contraste. `BoxHomeRoot` aplica la paleta y reconstruye el árbol completo conservando vista, historial, scroll y formularios abiertos.
* **Contraste fijo:** `BoxHomeFixedColors` (paleta clara constante) se usa donde el color no debe cambiar: vista previa de etiquetas **PDF** y códigos **QR** (siempre oscuro sobre blanco para escáneres e impresoras), visor del escáner, consola de sincronización y toasts. El PDF exportado no depende del tema.

### Navegación y Experiencia tipo Navegador Web (Ventana Única)

El shell en Flutter incorpora navegación ergonómica de navegador web en **ventana única** (implementada en la **Fase 5** de [roadmap.md](roadmap.md)):
* **Historial unificado en memoria (`NavigationHistoryController`) y restauración sin red redundante:** Cada entrada encapsula la vista activa, pestaña de inicio, filtros/búsquedas y posición vertical (`scrollOffset`) en un historial lineal acotado (~80 entradas deduplicadas). Navegar atrás/adelante restaura desde la sesión/SQLite local sin disparar descargas ocultas ni tomar `inventario.db.lock`, y la pila se limpia al cambiar o desvincular la carpeta de Google Drive.
* **Ratón, teclado y Android `PopScope`:** Soporte global en escritorio para `Mouse 4` / `Mouse 5` (con detección por bitmask y anti-rebote), `Alt + ←/→`, `Alt + Home`, `F5` / `Ctrl + R` (recarga/resincronización contextual desde Google Drive bajo `RNF-04`), `Ctrl + Shift + R` / `Ctrl + F5` (recarga forzada), `Ctrl + K` / `Ctrl + F` (búsqueda global y en página), zoom persistente (`80%`–`150%` con `Ctrl + +/-/0` o `Ctrl + Rueda` mediante `BrowserZoomViewport`), desplazamiento (`Home`/`End`/`PageUp`/`PageDown` solo fuera de inputs enfocados), menús contextuales (`Clic derecho` / copia de enlace `boxhome://caja/<id>`) y orden estricto de retroceso en `PopScope`/`Esc` (visor fullscreen → modal → barra de búsqueda inline → historial → salida).
* **Controles visuales opcionales y guardas:** Para mantener limpia la barra superior, los botones (`←`, `→`, `↻`) y la barra lineal de progreso durante recargas están **ocultos por defecto** y se activan desde **Compartir y Ajustes**. En móvil también se puede recargar deslizando hacia abajo. Además, cualquier navegación destructiva o recarga interceptará formularios abiertos con cambios sin guardar (`DraftDirtyRegistry`) y protegerá el foco en `EditableText`/`TextField`.

### Aclaración sobre Distribución sin Tiendas Pagas e iOS / macOS

BoxHome es un proyecto libre y gratuito por el cual **no se abonarán membresías de publicación en tiendas comerciales** (como los USD 99/año del *Apple Developer Program* para App Store / TestFlight ni cargos de tiendas equivalentes).

Mientras que en **Android, Windows y Linux** cualquier usuario general puede descargar e instalar libremente los paquetes publicados en GitHub Releases, en **iOS (iPhone)** el sistema operativo bloquea la instalación directa de archivos `.ipa` sueltos no firmados por tienda oficial (requiriendo compilación propia desde código fuente con Xcode o herramientas de *sideloading* como AltStore / SideStore con renovación periódica). Por este motivo, el soporte para **iOS** queda documentado en la arquitectura y marcado para implementarse a futuro.

---

## 6. Integración de Inteligencia Artificial (Última Fase)

La integración con IA se planifica como la **última etapa del roadmap**, utilizando **Gemini API** una vez consolidado todo el núcleo del inventario:

1. **Objetivo prioritario — Búsqueda en lenguaje natural:**
   * El usuario podrá escribir o dictar consultas cotidianas como:
     * *"¿Dónde están las luces de navidad?"*
     * *"¿Qué cables tengo en el galpón?"*
     * *"¿En qué caja guardé herramientas que necesiten revisión?"*
   * El módulo de IA traducirá la intención del usuario a consultas estructuradas/semánticas sobre el esquema SQLite (`tbl_almacen`, `tbl_caja`, `tbl_catalogo`, `tbl_producto_x_caja`) devolviendo las cajas exactas, su ubicación y los artículos activos coincidentes.
2. **Modelo de clave propia (BYOK — *Bring Your Own Key*) y Privacidad:**
   * Al ser una aplicación de código abierto (GPL-3.0) sin servidores intermedios propios, no se embeben claves privadas en el binario distribuido.
   * Cada usuario u hogar que desee activar el asistente ingresa en los ajustes su propia **API Key de Gemini** (obtenible sin costo en *Google AI Studio*), la cual se guarda exclusivamente en el almacenamiento seguro del dispositivo (`flutter_secure_storage`) y **nunca** se incluye dentro de `inventario.db` ni se sube a Drive.
   * **Privacidad y bajo consumo:** Hacia Gemini únicamente se envía la definición del esquema SQLite y los metadatos textuales indispensables para resolver la consulta, sin enviar fotografías ni archivos binarios salvo que en una evolución posterior el usuario solicite explícitamente analizar una imagen puntual.
3. **Evolución opcional posterior:**
   * Sugerencia automática de nombres/descripciones o categorización al agregar nuevos objetos analizando una fotografía bajo pedido explícito del usuario.

---

## 7. Distribución, Deep Links y Actualizaciones

* **Distribución directa vía GitHub Releases:** Publicación automatizada y gratuita de instaladores y paquetes nativos listos para usar en **Android (`.apk`), Windows (`.exe`) y Linux** (`.pkg.tar.zst` Arch, `.deb`, `.rpm` Fedora).
* **GitHub Pages:** Sitio web estático con fines exclusivamente informativos y de descarga de instaladores hacia la última release; **no actúa como cliente web** ni sustituye la apertura de la aplicación.
* **Aviso de actualizaciones in-app:** Al iniciar (con conexión activa y si el usuario no lo desactivó en Ajustes), la aplicación consulta de forma anónima la última release publicada en GitHub (`releases/latest`, sin datos del inventario) y muestra un aviso descartable si existe una versión más reciente. Cuando `PRAGMA user_version` detecta que el esquema del inventario fue actualizado por otro dispositivo del hogar, la guardia bloqueante consulta la release aunque los avisos estén apagados y ofrece la descarga directa (`.apk` en Android, instalador en Windows, página de la release en Linux). Ver [releases.md](releases.md).
* **Esquemas de Deep Link:**
  * Apertura directa de caja: `boxhome://caja/<id_caja>?folder=<id_carpeta_drive>&db=<id_inventario_db>` (ej. `boxhome://caja/14?folder=…&db=…`). Es lo que llevan el QR de las etiquetas PDF y de la ficha de caja: si el dispositivo está en ese inventario abre la caja; si no está conectado entra en solo lectura con el `db`; si está en otro inventario avisa y ofrece **Abrir ese inventario** (no abre la caja con el mismo número de otro inventario). El texto impreso debajo del QR es el enlace corto `boxhome://caja/<id_caja>`, que sigue siendo válido (etiquetas viejas) y abre la caja del inventario actual.
  * Vinculación de carpeta de inventario: `boxhome://conectar?folder=<id_carpeta_drive>&db=<id_inventario_db>` (`db` habilita la lectura sin cuenta por URL pública)
