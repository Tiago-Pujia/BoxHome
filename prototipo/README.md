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
   * Alta, edición y envío a papelera de espacios del hogar con acceso directo a fotografía (`Ver foto`) y papelera por ícono.
   * Listado y ficha de cajas con insignia `#ID`, código QR escaneable, botones de acción (`Abrir caja →`, `Ver foto`, `Editar / Mover`, `Etiqueta PDF`, papelera), ajuste rápido de stock (`−` / `+`), carga de productos nuevos o del catálogo reutilizable, **adjunto de múltiples fotos por producto** (mostrando solo la portada en la vista predeterminada + galería/pantalla completa al expandir) y transferencia de unidades entre cajas con filtro por almacén, `#ID` o nombre.
2. **Escáner QR y Acceso Manual:**
   * Simulación de lectura de `boxhome://caja/14` (caja activa), `boxhome://caja/9` (caja en papelera con restauración en un toque) y `boxhome://conectar?folder=...` (invitación familiar), además de acceso manual por `#ID` o nombre.
3. **Etiquetas PDF e Impresión Portátil:**
   * Códigos QR reales en SVG puro con buscador/filtro por almacén, `#ID` o nombre, selección por caja con cantidad de copias y vista previa lista para imprimir en **A4**, **Carta** o **Mini impresora térmica portátil (57 mm)**.
4. **Papelera, Compartir y Tutorial OAuth:**
   * Restauración en un toque, eliminación individual o vaciado definitivo completo con confirmación (simulando borrado de `.jpg` en Google Drive).
   * Código QR y enlace de invitación junto al estado de la carpeta de Google Drive y modal paso a paso por pestañas para configurar **OAuth en Google Cloud Console** (con enlaces directos y guía en GitHub).
   * Enlace **Sitio web** en el pie de la barra lateral fija (junto con controles responsivos escritorio/móvil).
