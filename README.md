![BoxHome](branding/logo/boxhome-logo-horizontal.png)

> **Tu inventario del hogar organizado por espacios, cajas y objetos — sin cuentas propias, sin servidores externos y compartido en tu Google Drive.**

[![Licencia: GPL v3](https://img.shields.io/badge/Licencia-GPLv3-blue.svg)](LICENSE)
[![Estado: Fase 5 Completada](https://img.shields.io/badge/Estado-Fase%205%20(Navegaci%C3%B3n%20y%20UX%20Browser)-success)](docs/status.md)

---

## ¿Qué problema resuelve BoxHome?

En cualquier casa es común guardar herramientas, cables, adornos o artículos de temporada en cajas cerradas distribuidas entre armarios, garaje o altillo. Sin un registro claro y accesible para todos, encontrar algo implica abrir varias cajas o depender de la memoria de una sola persona.

**BoxHome** permite saber exactamente **qué hay dentro de cada caja, cuántas unidades quedan y en qué espacio del hogar está guardada**, con acceso directo desde el celular o la computadora.

---

## ¿Cómo funciona?

BoxHome organiza tus cosas en una jerarquía simple de tres niveles:

**Almacenes (espacios del hogar) → Cajas físicas → Productos / Objetos**

### Colaboración familiar sin cuentas ni suscripciones

* **Sin registro ni contraseñas internas:** No tenés que crear cuentas nuevas ni depender de servidores de terceros.
* **Tus datos en tu propio Google Drive:** Toda la información del inventario (base de datos y fotografías) vive dentro de una **carpeta compartida en Google Drive**.
* **Compartir en segundos:** Podés invitar a otras personas de la casa enviando un **código QR** o un **enlace directo** para conectar su dispositivo a la misma carpeta compartida.
* **Siempre sincronizado:** BoxHome trabaja conectado a Internet para garantizar que toda la familia vea el inventario actualizado al instante y nunca se pisen cambios entre dispositivos.

---

## Características Principales

* **Carga rápida y flexible:** Guardá cualquier objeto directo en una caja con su nombre, descripción, fotos y cantidad opcional (si no necesitás llevar conteo exacto, no se muestra ni molesta; podés reutilizar un catálogo opcional para artículos repetidos).
* **Búsqueda instantánea:** Encontrá cualquier artículo, caja o ubicación al instante mientras escribís.
* **Etiquetas PDF listas para imprimir:** Generá planchas en grilla o etiquetas grandes individuales en hojas **A4 / Carta** —y etiquetas continuas para **mini impresora térmica portátil (`57 mm`)**— con código **QR**, número **`#ID` visible**, nombre de la caja y ubicación opcional.
* **Escáner QR y acceso manual:** Apuntá la cámara a la etiqueta de la caja para abrir su contenido al instante, o buscala manualmente por su número `#ID` o nombre.
* **Movimiento ágil entre cajas:** Transferí unidades de un artículo de una caja a otra en una sola acción.
* **Fotos optimizadas bajo demanda:** Las imágenes se comprimen automáticamente antes de subirse y solo se descargan cuando decidís abrir la galería, cuidando tus datos y almacenamiento.
* **Papelera con restauración:** Si enviás un espacio, caja o producto a *Archivados / Papelera*, podés restaurarlo en un toque o eliminarlo definitivamente liberando también las fotos en Drive.
* **Asistencia con Inteligencia Artificial *(etapa final)*:** Consultas en lenguaje natural (por ejemplo, *"¿Dónde están las luces de navidad?"*) usando tu propia clave gratuita de Gemini API, almacenada de forma segura en tu dispositivo.

---

## Ejemplo Práctico de Uso

### 1. Guardar, etiquetar y registrar contenido

![Registro de almacén, caja y etiqueta PDF en BoxHome](docs/imgs/ejemplo_1_registro.png)

### 2. Buscar desde otro dispositivo, abrir por QR y actualizar stock

![Búsqueda, apertura por QR y actualización compartida en BoxHome](docs/imgs/ejemplo_2_uso.png)

---

## Capturas de Pantalla e Instalación

> **Estado actual del proyecto:** BoxHome completó las **Fases 1 a 5** ([identidad visual](branding/README.md), [prototipo interactivo](prototipo/README.md) y [aplicación Flutter en `app/`](app/README.md) con núcleo SQLite + `FTS5`, sincronización Google Drive `drive.file` + Picker, CRUD completo, movimiento atómico entre cajas, fotografías comprimidas bajo demanda, papelera con purga física, enlaces profundos `boxhome://`, escáner QR con cámara e imagen, generación vectorial de etiquetas PDF y experiencia ergonómica tipo navegador web con historial Back/Forward, atajos, zoom `80%–150%` y guarda de formularios). Los instaladores finales se publicarán en la próxima etapa del [roadmap](docs/roadmap.md).

### Plataformas Previstas y Distribución Gratuita

BoxHome se distribuirá de forma **100% gratuita y directa** a través de **GitHub Releases** (y un sitio web informativo en **GitHub Pages** para descargar la última versión), sin intermediación de tiendas comerciales pagas:

| Plataforma | Formato de Distribución | Estado |
| :--- | :--- | :--- |
| **Android** | Instalador directo `.apk` (con soporte de cámara QR y enlaces directos) | En desarrollo (`app/`) |
| **Windows** | Instalador / ejecutable portable `.exe` | En desarrollo (`app/`) |
| **Linux** | `AppImage`, `.deb` (Debian/Ubuntu), paquetes **Arch** y **Fedora** | En desarrollo (`app/`) |
| **iOS (iPhone) y macOS** | Documentado para evaluación futura *(sin suscripciones pagas de Apple Store)* | Futuro |

---

## Privacidad y Licencia

* **Tus datos son tuyos:** Ni el proyecto ni terceros almacenan tu inventario. Toda la información reside en tu propia carpeta de Google Drive, solicitando acceso acotado mediante permisos estándar (`drive.file`).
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
* [Flujo de Trabajo Git](docs/git_workflow.md)
* [Guía para Agentes y Colaboradores](docs/agents.md)
