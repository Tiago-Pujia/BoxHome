# Prototipo Temporal de Interfaz — BoxHome (`prototipo/`)

Este directorio implementa el **prototipo navegable e interactivo** de la **Fase 1** del [roadmap](../docs/roadmap.md), diseñado para validar la identidad visual (`branding/`), la jerarquía de pantallas y los flujos funcionales críticos antes de comenzar el desarrollo en Flutter (`app/`).

> **Autocontenido y referencia visual oficial:** No requiere compilación ni dependencias externas y cuenta con sus propios recursos gráficos en `prototipo/assets/`. La aplicación final en Flutter (`app/`) deberá seguir muy fielmente cada estilo, margen, espaciado, botón y disposición definidos en este prototipo.

---

## Cómo Ejecutarlo

### Opción A — Apertura directa
Abrí el archivo `prototipo/index.html` con tu navegador web.

### Opción B — Servidor local (desde la raíz del repositorio)
```bash
python3 -m http.server 8080
```
Y abrí `http://localhost:8080/prototipo/`.

### Opción C — Servidor local (apuntando directo a `prototipo/`)
```bash
python3 -m http.server 8080 --directory prototipo
```
Y abrí `http://localhost:8080/`. *(Nota: si ejecutás `python3 -m http.server 8080` estando ya dentro de la carpeta `prototipo/`, la ruta correcta es `http://localhost:8080/`, ya que `/prototipo/` daría 404).*

---

## Pantallas y Flujos Validados

1. **Almacenes → Cajas → Productos + Búsqueda en vivo:**
   * Buscador instantáneo integrado en la parte superior de **Almacenes** (filtra letra por letra mientras escribís, sin distinción de acentos, sobre espacios, cajas `#ID` y objetos).
   * Alta, edición y envío a papelera de espacios del hogar con carga real de fotografías desde archivo o imagen de ejemplo.
   * Listado y ficha de cajas con insignia `#ID`, código QR escaneable, ajuste rápido de stock (`−` / `+`), carga de productos nuevos o guardados para reutilizar, carga de fotos y transferencia de unidades entre cajas.
2. **Escáner QR y Acceso Manual:**
   * Simulación de lectura de `boxhome://caja/14` (caja activa), `boxhome://caja/9` (caja en papelera con restauración en un toque) y `boxhome://conectar?folder=...` (invitación familiar), además de acceso manual por `#ID` o nombre.
3. **Etiquetas PDF e Impresión Portátil:**
   * Códigos QR reales en SVG puro con selección de hoja **A4**, **Carta** o **Mini impresora térmica portátil (57 mm)**, listo para imprimir desde el navegador.
4. **Papelera y Compartir:**
   * Restauración en un toque o eliminación definitiva con confirmación.
   * Código QR y enlace de invitación centrados junto al estado de la carpeta de Google Drive.
