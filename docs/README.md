# Documentación Técnica de BoxHome

Bienvenido a la documentación del proyecto **BoxHome** (`Tiago-Pujia/BoxHome`), una aplicación multiplataforma de código abierto (GPL-3.0) para organizar el inventario del hogar en **Almacenes → Cajas → Productos**, sin servidores propios ni cuentas internas, sincronizando un archivo SQLite y fotografías dentro de una carpeta compartida en Google Drive.

## Índice de Documentos

| Documento | Contenido |
| :--- | :--- |
| [arquitectura.md](arquitectura.md) | Arquitectura general, modelo sin cuentas (`drive.file` + Google Picker), protocolo de bloqueo (`If-Match` / `ETag`), gestión de fotos, stack tecnológico, navegación tipo navegador web, IA (BYOK), distribución y deep links. |
| [google_drive_oauth.md](google_drive_oauth.md) | Guía paso a paso con rutas y capturas reales de Google Cloud Console / Google Auth Platform para configurar `Google Drive API`, `Google Picker API`, alcances (`drive.file`), publicación y clientes OAuth (Android, Desktop, Web). |
| [base_de_datos.md](base_de_datos.md) | Modelo Entidad-Relación, diccionario completo de datos (`tbl_almacen`, `tbl_caja`, `tbl_catalogo`, `tbl_producto_x_caja`), borrado lógico/papelera, integridad, versionado (`PRAGMA user_version`) e índice `FTS5`. |
| [requerimientos.md](requerimientos.md) | Propósito, objetivos, requerimientos funcionales (`RF-01`–`RF-10`) y no funcionales (`RNF-01`–`RNF-06`), flujo QR/PDF, compartición de carpeta y ejemplo completo de uso. |
| [status.md](status.md) | Estado actual del repositorio, avance por módulo y plataformas objetivo. |
| [roadmap.md](roadmap.md) | Planificación por etapas del proyecto desde la base documental hasta la integración de IA y alcance futuro en Apple. |
| [releases.md](releases.md) | Publicación en GitHub Releases (workflows, secretos, firma Android, paquetes por plataforma), aviso de nuevas versiones in-app y sitio en GitHub Pages. |
| [git_workflow.md](git_workflow.md) | Estrategia de ramas (`main` producción, `develop` integración), flujo de cambios, `.gitignore` y publicación de releases. |
| [agents.md](agents.md) | Reglas de contexto, invariantes de diseño y convenciones para agentes de IA y colaboradores técnicos. |

## Diagramas en `imgs/`

* [imgs/arquitectura_sistema.png](imgs/arquitectura_sistema.png) — Arquitectura general cliente Flutter + carpeta compartida en Google Drive.
* [imgs/bd_esquema.png](imgs/bd_esquema.png) — Esquema Entidad-Relación de la base de datos SQLite.
* [imgs/protocolo_bloqueo.png](imgs/protocolo_bloqueo.png) — Secuencia del protocolo de bloqueo optimista sobre `inventario.db.lock`.
* [imgs/ejemplo_1_registro.png](imgs/ejemplo_1_registro.png) — Ejemplo de alta de almacén, caja y etiqueta PDF.
* [imgs/ejemplo_2_uso.png](imgs/ejemplo_2_uso.png) — Ejemplo de búsqueda `FTS5`, apertura por QR/manual y actualización segura.
* [imgs/gcp_1_biblioteca_drive.png](imgs/gcp_1_biblioteca_drive.png) — Biblioteca de APIs de Google Cloud Console (`Google Drive API`).
* [imgs/gcp_2_oauth_alcances.png](imgs/gcp_2_oauth_alcances.png) — Google Auth Platform (`Acceso a los datos`: comparación entre `drive.file` no sensible y `drive` restringido).
* [imgs/gcp_3_oauth_publico.png](imgs/gcp_3_oauth_publico.png) — Google Auth Platform (`Público`: usuarios externos, estado y límite de usuarios).
* [imgs/gcp_4_oauth_cliente_android.png](imgs/gcp_4_oauth_cliente_android.png) — Creación de cliente OAuth 2.0 para Android (paquete y SHA-1).

## Identidad y Estructura Proyectada del Repositorio

* **Nombre oficial de la aplicación:** **BoxHome**
* **Esquemas de Deep Link:**
  * Apertura directa de caja: `boxhome://caja/<id_caja>[?folder=<id_carpeta_drive>&db=<id_inventario_db>]` (por ejemplo, `boxhome://caja/14`; las etiquetas incluyen `folder` y `db` para abrir la caja del inventario correcto, también sin cuenta)
  * Vinculación de carpeta de inventario: `boxhome://conectar?folder=<id_carpeta_drive>&db=<id_inventario_db>`
* **Estructura proyectada del repositorio:**

```text
BoxHome/
├── app/                # Código fuente principal de la aplicación en Flutter
├── branding/           # Identidad visual, logotipos, paleta e iconos de la app
├── docs/               # Documentación técnica, imgs/, status, roadmap, git_workflow, agents.md
├── prototipo/          # Prototipo desechado de la Fase 1: no usar como referencia
├── site/               # Sitio informativo y de descarga (GitHub Pages)
├── .github/workflows/  # CI, Release y Pages
├── LICENSE             # Licencia pública general (GPL-3.0)
└── README.md           # Presentación general, captura e instrucciones de descarga
```
