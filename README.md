![BoxHome](branding/logo/boxhome-logo-horizontal.png)

> **Tu inventario del hogar organizado por espacios, cajas y objetos — sin cuentas propias, sin servidores externos y compartido en tu Google Drive.**

[![Licencia: GPL v3](https://img.shields.io/badge/Licencia-GPLv3-blue.svg)](LICENSE)
[![Estado: Fase 6 Completada](https://img.shields.io/badge/Estado-Fase%206%20(Releases%20%2B%20Pages)-success)](docs/status.md)

![Vista principal de BoxHome — Almacenes del Hogar](docs/imgs/app_almacenes.png)

---

## ¿Qué problema resuelve BoxHome?

En cualquier casa es común guardar herramientas, cables, adornos o artículos de temporada en cajas cerradas distribuidas entre armarios, garaje o altillo. Sin un registro claro y accesible para todos, encontrar algo implica abrir varias cajas o depender de la memoria de una sola persona.

**BoxHome** permite saber exactamente **qué hay dentro de cada caja, cuántas unidades quedan y en qué espacio del hogar está guardada**, con acceso directo desde el celular o la computadora.

---

## ¿Cómo funciona?

BoxHome organiza tus cosas en una jerarquía simple de tres niveles:

**Almacenes (espacios del hogar) → Cajas físicas → Productos / Objetos**

### Colaboración familiar sin cuentas ni servidores propios

* **Sin registro ni contraseñas internas:** No tenés que crear cuentas nuevas ni depender de servidores de terceros.
* **Tus datos en tu propio Google Drive:** Toda la información del inventario (`inventario.db`, `inventario.db.lock` y `/fotos/`) vive dentro de una **carpeta compartida en Google Drive** bajo el permiso acotado y no sensible `drive.file`.
* **Empezar en un toque:** tocás **Conectar con Google Drive**, iniciás sesión y BoxHome crea tu inventario (o reconecta el que ya tenías en esa cuenta). Sin configurar carpetas ni credenciales.
* **Invitar en segundos (Editores o Solo lectura):**
  * **Editores por correo:** desde **Compartir y Ajustes → Agregar persona**, ingresás el Gmail del familiar para darle acceso de edición (le llega un correo con el enlace de invitación) y gestionar/revocar permisos desde la app. Al escanear el QR e iniciar sesión con su Google, **Google Picker** se abre automáticamente mostrando la carpeta de la invitación: se toca y listo, una sola vez.
  * **Acceso anónimo en modo solo lectura (siempre habilitado):** cualquier persona que escanee tu QR puede consultar almacenes, cajas, búsqueda y fotos al instante sin iniciar sesión ni configurar nada en Google (y loguearse después si desea editar).
* **Rápido y sincronizado:** Cada cambio se refleja primero en local al instante y se sube a Google Drive en segundo plano mostrando el **porcentaje de progreso** en la barra superior, respetando el protocolo optimista `.lock` para que nunca se pisen cambios entre dispositivos.

---

## Características Principales

* **Carga rápida y flexible:** Guardá cualquier objeto directo en una caja con su nombre, descripción, fotos y cantidad opcional (si no necesitás llevar conteo exacto, no se muestra ni molesta; podés reutilizar un catálogo opcional para artículos repetidos).
* **Búsqueda instantánea (`FTS5`):** Encontrá cualquier artículo, caja (`Caja #ID`) o ubicación al instante mientras escribís, sin distinguir tildes ni mayúsculas.
* **Etiquetas PDF listas para imprimir:** Generá planchas en grilla (`3×7`) o etiquetas grandes individuales (`1×1`, hasta 4 por hoja) en **A4 / Carta** —y etiquetas continuas para **mini impresora térmica portátil (`57 mm`)**— con código **QR**, número **`#ID` visible**, nombre de la caja y ubicación con ícono vectorial.
* **Escáner QR y acceso manual:** Apuntá la cámara a la etiqueta de la caja (o importá una imagen QR) para abrir su contenido al instante mediante enlaces `boxhome://caja/<id>`, o buscala manualmente por su `#ID` o nombre.
* **Movimiento ágil entre cajas:** Transferí unidades de un artículo de una caja a otra en una sola operación atómica.
* **Fotos optimizadas bajo demanda:** Las imágenes se comprimen automáticamente (`JPEG`, máx. `1600 px`) antes de subirse y solo se descargan cuando decidís abrir la galería, cuidando tus datos y almacenamiento.
* **Papelera con restauración y purga física:** Si enviás un espacio, caja o producto a *Papelera*, podés restaurarlo en un toque o eliminarlo definitivamente borrando también sus fotos huérfanas en Drive.
* **Introducción para el primer uso:** Al abrir la app por primera vez, 6 pantallas cortas explican qué es BoxHome, cómo se organiza, dónde se guardan tus datos y cómo compartir (con opción de **Omitir** y de volver a verla desde **Ajustes**).
* **Experiencia ergonómica de escritorio y móvil:** Historial Back/Forward (`Alt + ←/→` y botones laterales `Mouse 4/5`), **deslizar hacia abajo para recargar** en el celular, búsqueda en página (`Ctrl + F`), zoom persistente (`80%–150%`), **modo oscuro** (*Sistema / Claro / Oscuro*, con etiquetas PDF y QR siempre sobre blanco), bóveda local cifrada en Linux sin depender de KWallet/`gnome-keyring`, y reconexión automática a tu inventario en Drive. Para quien compile BoxHome con sus propias credenciales de Google Cloud, la app incluye importación desde `.json` y un tutorial interactivo en 6 pasos.
* **Asistencia con Inteligencia Artificial *(etapa final)*:** Consultas en lenguaje natural (por ejemplo, *"¿Dónde están las luces de navidad?"*) usando tu propia clave gratuita de Gemini API, almacenada de forma segura en tu dispositivo.

---

## Capturas de la Aplicación

### Detalle de Caja con código QR, acciones rápidas y control de stock
![Detalle de Caja #2 en BoxHome con código QR y artículos](docs/imgs/app_caja_detalle.png)

---

## Ejemplo Práctico de Uso

### 1. Guardar, etiquetar y registrar contenido

![Registro de almacén, caja y etiqueta PDF en BoxHome](docs/imgs/ejemplo_1_registro.png)

### 2. Buscar desde otro dispositivo, abrir por QR y actualizar stock

![Búsqueda, apertura por QR y actualización compartida en BoxHome](docs/imgs/ejemplo_2_uso.png)

---

## Plataformas e Instalación

> **Estado actual del proyecto:** BoxHome completó las **Fases 1 a 6** ([identidad visual](branding/README.md), [prototipo interactivo](prototipo/README.md) y [aplicación Flutter en `app/`](app/README.md)) con sincronización real sobre Google Drive REST API v3, autenticación OAuth 2.0 + PKCE en Linux y Android, Google Picker automático, acceso anónimo de solo lectura, publicación automatizada en GitHub Releases para Android, Windows y Linux, aviso de nuevas versiones dentro de la app y un sitio informativo en GitHub Pages.

### Plataformas y Distribución Gratuita

BoxHome se distribuye de forma **100% gratuita y directa** a través de **GitHub Releases** (y un sitio web informativo en **GitHub Pages**), sin intermediación de tiendas comerciales pagas:

| Plataforma | Formato de Distribución | Estado |
| :--- | :--- | :--- |
| **Linux (Arch / general)** | Paquetes nativos: **Arch** (`.pkg.tar.zst`), `.deb` (Debian/Ubuntu), `.rpm` (Fedora) y `.tar.gz` portable, en x86_64 y ARM64 | Funcional (GitHub Releases) |
| **Android** | Instalador directo `.apk` universal o por procesador (con cámara QR, deep links `boxhome://` y OAuth) | Funcional (GitHub Releases) |
| **Windows** | Instalador nativo `.exe` x64 y ARM64 (por usuario, registra `boxhome://`) | Empaquetado listo (GitHub Releases) |
| **iOS (iPhone) y macOS** | Documentado para evaluación futura *(sin suscripciones pagas de Apple Store)* | Futuro |

Descargá la última versión desde [GitHub Releases](https://github.com/Tiago-Pujia/control-almacen/releases/latest) o el [sitio de BoxHome](https://tiago-pujia.github.io/control-almacen/). Cada versión incluye `SHA256SUMS.txt` para verificar la descarga, y la app te avisa cuando sale una nueva (*Ajustes → Versión y actualizaciones*).

Para compilar desde el código fuente o poblar una base de prueba local, consultá [app/README.md](app/README.md) y [docs/google_drive_oauth.md](docs/google_drive_oauth.md). Para publicar una versión, [docs/releases.md](docs/releases.md).

---

## Privacidad y Licencia

* **Tus datos son tuyos:** Ni el proyecto ni terceros almacenan tu inventario. Toda la información reside en tu propia carpeta de Google Drive, solicitando acceso acotado mediante el permiso no sensible `drive.file`.
* **Política de privacidad:** [site/privacidad.html](site/privacidad.html) (publicada en el sitio de GitHub Pages).
* **Software Libre:** Publicado bajo licencia **GNU General Public License v3.0 (GPL-3.0)**. Podés consultar los términos completos en [LICENSE](LICENSE).

---

## Documentación del Proyecto

Para conocer el detalle técnico completo, diagramas, modelo de datos y planificación:

* [Índice de Documentación](docs/README.md)
* [Requerimientos y Ejemplo Completo](docs/requerimientos.md)
* [Arquitectura y Protocolo de Sincronización](docs/arquitectura.md)
* [Guía OAuth y Configuración de Google Drive](docs/google_drive_oauth.md)
* [Esquema y Diccionario de Base de Datos](docs/base_de_datos.md)
* [Estado Actual del Proyecto](docs/status.md)
* [Roadmap](docs/roadmap.md)
* [Publicar una Versión (Releases y Pages)](docs/releases.md)
* [Flujo de Trabajo Git](docs/git_workflow.md)
* [Guía para Agentes y Colaboradores](docs/agents.md)
