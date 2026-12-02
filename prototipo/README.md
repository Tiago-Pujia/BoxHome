# Prototipo Temporal de Interfaz — BoxHome (`prototipo/`)

Este directorio implementa el **prototipo navegable e interactivo** de la **Fase 1** del [roadmap](../docs/roadmap.md), diseñado para validar la identidad visual (`branding/`), la jerarquía de pantallas y los flujos funcionales críticos antes de comenzar el desarrollo en Flutter (`app/`).

> **Alcance temporal:** No requiere instalación ni compilación; funciona abriendo directamente `prototipo/index.html` en cualquier navegador moderno o mediante un servidor HTTP estático local.

---

## Cómo Ejecutarlo

### Opción A — Apertura directa
Abrí el archivo `prototipo/index.html` con tu navegador web.

### Opción B — Servidor estático local
```bash
python3 -m http.server 8080
```
Y abrí `http://localhost:8080/prototipo/` en el navegador.

---

## Pantallas y Flujos Validados

1. **Navegación Jerárquica (`Almacenes → Cajas → Productos`):**
   * Alta, edición y envío a papelera de espacios del hogar (`tbl_almacen`).
   * Listado de cajas con insignia `#ID`, miniatura de código QR real, reubicación entre almacenes y ficha completa (`tbl_caja`).
   * Ficha de caja con ajuste rápido de stock (`−` / `+`), carga directa sin catálogo (`id_producto = NULL`), vinculación opcional a `tbl_producto` y transferencia atómica entre cajas (**RF-04**).
2. **Buscador Global Instantáneo (`FTS5`):**
   * Filtrado en tiempo real sin distinción de acentos (`unicode61 remove_diacritics 2`) sobre almacenes, cajas (`#14`) y objetos activos (`fecha_baja IS NULL`).
3. **Escáner QR y Acceso Manual (`RF-06` y `RF-08`):**
   * Simulación de lectura de `boxhome://caja/14` (caja activa), `boxhome://caja/9` (caja en papelera con alerta y restauración en un toque) y `boxhome://conectar?folder=...` (vinculación de nuevo dispositivo).
   * Búsqueda manual por número `#ID` o nombre.
4. **Etiquetas PDF Listas para Imprimir (`RF-05`):**
   * Generación de códigos QR reales (ISO/IEC 18004 en SVG puro) con selección de hoja **A4 / Carta**, plantillas **Grilla `2 × 4`**, **Grilla `3 × 7`** y **Etiqueta Grande Individual**, líneas de corte y soporte de impresión directa (`Imprimir / Guardar PDF`).
5. **Archivados / Papelera (`RF-09`) y Fotos bajo Demanda:**
   * Descarga simulada bajo demanda desde `/fotos/` por `fileId` con caché local.
   * Restauración en un toque (`fecha_baja = NULL`) y purga definitiva con eliminación simulada de `.jpg` en Google Drive.
6. **Simulador de Invariantes Arquitectónicas:**
   * Barra superior para probar en vivo **Sin Internet (`RNF-04`)**, conflicto optimista **`.lock` ocupado (`412 Precondition Failed`)**, **`PRAGMA user_version` superior**, cambio entre vista **Escritorio / Móvil** y el **Monitor SQLite / Drive**.
