# Esquema y Diccionario de Base de Datos (SQLite)

## 1. Modelo Entidad-Relación

El modelo relacional de **BoxHome** (`inventario.db`) se compone de cuatro tablas principales diseñadas para desacoplar las ubicaciones físicas (`tbl_almacen`), los contenedores (`tbl_caja`), el catálogo opcional de artículos reutilizables (`tbl_catalogo`) y el contenido real dentro de cada caja (`tbl_producto_x_caja`).

* **Catálogo `tbl_catalogo` opcional:** No es obligatorio registrar cada objeto en `tbl_catalogo` antes de guardarlo; se puede cargar cualquier artículo directamente en `tbl_producto_x_caja` con su propio `nombre` y `descripcion`, o vincularlo a `tbl_catalogo` cuando interesa reutilizarlo y agrupar stock idéntico entre distintas cajas.
* **Convenciones del esquema:**
  * Todos los identificadores y columnas utilizan `snake_case` consistente.
  * Todas las fechas se almacenan como texto `TEXT` en formato estándar **ISO-8601 UTC** (ej. `2026-12-02T03:50:00Z`).
  * Integridad referencial activa en cada conexión: `PRAGMA foreign_keys = ON;`.
  * Validación JSON en todas las columnas `fotos`: `CHECK (fotos IS NULL OR json_valid(fotos))`.
  * Control de versión de esquema mediante `PRAGMA user_version`.

![Esquema de Base de Datos SQLite](imgs/bd_esquema.png)

---

## 2. Diccionario de Datos

### `tbl_almacen`

Representa los espacios físicos o zonas del hogar donde se guardan las cajas (por ejemplo, un armario, altillo o garaje).

| Campo | Tipo | Descripción |
| :--- | :--- | :--- |
| `id_almacen` | `INTEGER` | Clave primaria. Identificador numérico único de cada almacén. |
| `ubicacion` | `TEXT` | Lugar o zona del hogar donde se encuentra (ej. *"Galpón - Piso de arriba"*). Obligatorio. |
| `descripcion` | `TEXT` | Notas adicionales para reconocer o detallar ese espacio (opcional). |
| `fotos` | `TEXT` | JSON array validado (`json_valid`) con los `fileId` en Google Drive de las fotos del almacén. |
| `fecha_alta` | `TEXT` | Fecha y hora de creación en formato ISO-8601 UTC. |
| `fecha_modificacion` | `TEXT` | Fecha y hora de la última edición en formato ISO-8601 UTC. |
| `fecha_baja` | `TEXT` | Fecha y hora de envío a papelera en ISO-8601 UTC (`NULL` mientras sigue activo). |

---

### `tbl_caja`

Representa cada caja o contenedor físico que almacena objetos y que puede identificarse con una etiqueta QR, su ID o su nombre.

| Campo | Tipo | Descripción |
| :--- | :--- | :--- |
| `id_caja` | `INTEGER` | Clave primaria. Número identificador único de la caja (usado en el QR y en la búsqueda manual). |
| `nombre` | `TEXT` | Nombre corto y fácil de recordar para identificar la caja (ej. *"Cosas de Navidad"*). Obligatorio. |
| `descripcion` | `TEXT` | Detalles físicos o aclaraciones sobre la caja (color, tamaño, notas). |
| `fotos` | `TEXT` | JSON array validado (`json_valid`) con los `fileId` en Google Drive de las fotos de la caja. |
| `fecha_alta` | `TEXT` | Fecha y hora en que se registró la caja por primera vez (ISO-8601 UTC). |
| `fecha_modificacion` | `TEXT` | Fecha y hora de la última actualización realizada sobre la caja (ISO-8601 UTC). |
| `fecha_baja` | `TEXT` | Fecha y hora en que se envió a papelera (`NULL` si sigue activa). |
| `id_almacen` | `INTEGER` | Clave foránea hacia `tbl_almacen.id_almacen` indicando en qué almacén está guardada. |

---

### `tbl_catalogo`

Catálogo general **opcional** de objetos o artículos reutilizables que suelen repetirse en distintas cajas (por ejemplo, cables HDMI, pilas o guirnaldas LED), útil para autocompletar y consultar unidades totales entre cajas.

| Campo | Tipo | Descripción |
| :--- | :--- | :--- |
| `id_catalogo` | `INTEGER` | Clave primaria. Identificador único del producto en el catálogo. |
| `nombre` | `TEXT` | Nombre corto base del objeto reutilizable (ej. *"Luces LED cálidas"*). Obligatorio. |
| `descripcion` | `TEXT` | Especificaciones o detalles generales del producto en el catálogo (opcional). |
| `fecha_alta` | `TEXT` | Fecha y hora de alta del producto en ISO-8601 UTC. |
| `fecha_modificacion` | `TEXT` | Fecha y hora de la última edición del producto en ISO-8601 UTC. |
| `fecha_baja` | `TEXT` | Fecha y hora de envío a papelera (`NULL` si sigue activo). |

---

### `tbl_producto_x_caja`

Indica qué objetos hay dentro de cada caja y, opcionalmente, su cantidad exacta. Permite cargar **cualquier cosa directamente** en la caja especificando su `nombre` y `descripcion`, o vincularla opcionalmente a `tbl_catalogo`.

| Campo | Tipo | Descripción |
| :--- | :--- | :--- |
| `id_producto_x_caja` | `INTEGER` | Clave primaria. Identificador único del registro dentro de la caja. |
| `nombre` | `TEXT` | Nombre visible del objeto (ingresado directo al cargar sin catálogo, o tomado desde `tbl_catalogo.nombre`). |
| `descripcion` | `TEXT` | Detalles particulares de las unidades en esta caja (estado, medidas, color, notas adicionales). |
| `fotos` | `TEXT` | JSON array validado (`json_valid`) con los `fileId` en Google Drive de las fotos del objeto guardado. |
| `mostrar_cantidad` | `INTEGER` | Bandera booleana (`0` o `1`, por defecto `0`). Indica si el usuario solicitó guardar y mostrar la cantidad exacta en la interfaz. |
| `cantidad` | `INTEGER` | Cantidad de unidades de ese objeto guardadas en la caja (`>= 0`; por defecto `1` cuando no se solicita especificar cantidad). |
| `fecha_alta` | `TEXT` | Fecha y hora en que se registró por primera vez el objeto en esta caja (ISO-8601 UTC). |
| `fecha_modificacion` | `TEXT` | Fecha y hora de la última actualización realizada sobre este registro (ISO-8601 UTC). |
| `fecha_baja` | `TEXT` | Fecha y hora en que se retiró/envió a papelera (`NULL` si sigue activo). |
| `id_catalogo` | `INTEGER` | Clave foránea **opcional** hacia `tbl_catalogo.id_catalogo` (`NULL` si se cargó directo sin catalogar). |
| `id_caja` | `INTEGER` | Clave foránea obligatoria hacia `tbl_caja.id_caja` indicando la caja contenedora. |

---

## 3. Trazabilidad, Papelera y Purga Física

* **Borrado lógico (`fecha_baja`):** Al dar de baja un almacén, caja o producto, se registra la fecha actual en `fecha_baja` ocultándolo de las vistas y búsquedas principales sin romper referencias.
* **Pantalla dedicada de "Archivados / Papelera":**
  1. **Restaurar** cualquier elemento archivado al inventario activo (`fecha_baja = NULL`).
  2. **Eliminar definitivamente (purga física)** elementos seleccionados, lo cual borra el registro de SQLite y **elimina también de Google Drive los archivos `.jpg` asociados** en `/fotos/` para no acumular espacio innecesario.

---

## 4. Índice Virtual de Búsqueda Rápida (`FTS5`)

Para que buscar cualquier objeto activo (`fecha_baja IS NULL`), caja o almacén sea instantáneo al escribir, se mantiene un índice virtual SQLite `FTS5` actualizado mediante triggers tras cada escritura:

```sql
CREATE VIRTUAL TABLE fts_inventario USING fts5(
    tipo_entidad,      -- 'almacen' | 'caja' | 'producto'
    id_referencia UNINDEXED,
    id_caja UNINDEXED,
    titulo,            -- ubicacion, nombre de caja o nombre del producto/ítem
    detalle,           -- descripcion y notas asociadas
    tokenize = 'unicode61 remove_diacritics 2'
);
```

---

## 5. Versionado de Esquema (`PRAGMA user_version`)

* **Protección hacia adelante:** Si el `user_version` del archivo `inventario.db` abierto es mayor al soportado por la aplicación instalada, BoxHome detiene la carga e indica actualizar la app desde GitHub Releases.
* **Migración automática:** Si `user_version` es inferior al esperado, la app adquiere `inventario.db.lock`, ejecuta las migraciones SQL incrementales dentro de una transacción y actualiza `PRAGMA user_version`.
