# Documentación Técnica de BoxHome

Bienvenido a la documentación del proyecto **BoxHome** (`control-almacen`), una aplicación multiplataforma de código abierto (GPL-3.0) para organizar el inventario del hogar en **Almacenes → Cajas → Productos**, sin servidores propios ni cuentas internas, sincronizando un archivo SQLite y fotografías dentro de una carpeta compartida en Google Drive.

## Índice de Documentos

| Documento | Contenido |
| :--- | :--- |
| [arquitectura.md](arquitectura.md) | Arquitectura general, modelo sin cuentas (`drive.file` + Google Picker), protocolo de bloqueo (`If-Match` / `ETag`), gestión de fotos, stack tecnológico, navegación tipo navegador web, IA (BYOK), distribución y deep links. |
| [base_de_datos.md](base_de_datos.md) | Modelo Entidad-Relación, diccionario completo de datos (`tbl_almacen`, `tbl_caja`, `tbl_catalogo`, `tbl_producto_x_caja`), borrado lógico/papelera, integridad, versionado (`PRAGMA user_version`) e índice `FTS5`. |
| [requerimientos.md](requerimientos.md) | Propósito, objetivos, requerimientos funcionales (`RF-01`–`RF-10`) y no funcionales (`RNF-01`–`RNF-06`), flujo QR/PDF, compartición de carpeta y ejemplo completo de uso. |
| [status.md](status.md) | Estado actual del repositorio, avance por módulo y plataformas objetivo. |
| [roadmap.md](roadmap.md) | Planificación por etapas del proyecto desde la base documental hasta la integración de IA y alcance futuro en Apple. |
| [git_workflow.md](git_workflow.md) | Estrategia de ramas (`main` producción, `develop` integración), flujo de cambios, `.gitignore` y publicación de releases. |
| [agents.md](agents.md) | Reglas de contexto, invariantes de diseño y convenciones para agentes de IA y colaboradores técnicos. |

## Diagramas en `imgs/`

* [imgs/arquitectura_sistema.png](imgs/arquitectura_sistema.png) — Arquitectura general cliente Flutter + carpeta compartida en Google Drive.
* [imgs/bd_esquema.png](imgs/bd_esquema.png) — Esquema Entidad-Relación de la base de datos SQLite.
* [imgs/protocolo_bloqueo.png](imgs/protocolo_bloqueo.png) — Secuencia del protocolo de bloqueo optimista sobre `inventario.db.lock`.
* [imgs/ejemplo_1_registro.png](imgs/ejemplo_1_registro.png) — Ejemplo de alta de almacén, caja y etiqueta PDF.
* [imgs/ejemplo_2_uso.png](imgs/ejemplo_2_uso.png) — Ejemplo de búsqueda `FTS5`, apertura por QR/manual y actualización segura.

## Identidad y Estructura Proyectada del Repositorio

* **Nombre oficial de la aplicación:** **BoxHome**
* **Esquemas de Deep Link:**
  * Apertura directa de caja: `boxhome://caja/<id_caja>` (por ejemplo, `boxhome://caja/14`)
  * Vinculación de carpeta de inventario: `boxhome://conectar?folder=<id_carpeta_drive>`
* **Estructura proyectada del repositorio:**

```text
control-almacen/
├── app/                # Código fuente principal de la aplicación en Flutter
├── branding/           # Identidad visual, logotipos, paleta e iconos de la app
├── docs/               # Documentación técnica, imgs/, status, roadmap, git_workflow, agents.md
├── prototipo/          # Prototipo temporal de interfaz previo al desarrollo de la app
├── LICENSE             # Licencia pública general (GPL-3.0)
└── README.md           # Presentación general, captura e instrucciones de descarga
```
