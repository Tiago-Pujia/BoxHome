# Identidad Visual de BoxHome (`branding/`)

Este directorio contiene la identidad visual oficial de **BoxHome**, creada en la **Fase 1** del [roadmap](../docs/roadmap.md) para unificar el diseño del prototipo (`prototipo/`), la futura aplicación Flutter (`app/`), las etiquetas PDF imprimibles y el sitio informativo.

---

## 1. Concepto de Marca

**BoxHome** combina la calidez y organización del hogar con la precisión práctica de una etiqueta física en una caja cerrada:

* **Isotipo:** Un techo de hogar inclinado en tono **Kraft Ámbar** protege una caja organizadora en **Slate Navy** con una etiqueta frontal que sintetiza el código **QR** y el identificador **`#ID`**.
* **Personalidad:** Clara, doméstica, estructurada y legible tanto en pantallas táctiles como impresa en papel en garajes, armarios o altillos.

---

## 2. Activos Incluidos

### Logotipos (`branding/logo/`)

| Archivo | Uso Recomendado |
| :--- | :--- |
| `boxhome-isotipo.svg` | Símbolo aislado sobre fondos claros u oscuros neutros. |
| `boxhome-logo-horizontal-light.svg` | Cabeceras claras, documentación (`README.md`) y pantallas de bienvenida. |
| `boxhome-logo-horizontal-dark.svg` | Barras oscuras, banners y portadas de GitHub / sitio web. |
| `boxhome-logo-horizontal.png` | Versión rasterizada (`1280×320`) lista para Markdown y presentaciones. |
| `boxhome-logo-vertical.svg` | Portadas verticales, pantallas de carga (*splash*) y fichas de producto. |
| `boxhome-monocromo.svg` | Impresión en blanco y negro, marcas de agua en etiquetas PDF e íconos monocromos. |

### Íconos de Aplicación (`branding/icons/`)

| Archivo | Propósito |
| :--- | :--- |
| `app-icon.svg` | Vector maestro del ícono de aplicación (`1024×1024`). |
| `android-adaptive-bg.svg` / `android-adaptive-fg.svg` | Capas separadas para *Adaptive Icons* de Android (`108dp`, zona segura de `66dp`). |
| `app-icon-1024.png`, `app-icon-512.png`, `app-icon-192.png` | Exportaciones PNG de alta resolución para Android, Windows, Linux y PWA/web. |
| `favicon-64.png` | Ícono compacto de navegador para prototipo y página informativa. |

### Tokens y Guía Visual

* [`tokens.json`](tokens.json): Tokens de color, tipografía, radios de borde, espaciado y elevación listos para consumir en CSS y traducir directamente a `ThemeData` en Flutter.
* [`paleta-identidad.svg`](paleta-identidad.svg) y `paleta-identidad.png`: Tablero visual completo de identidad.

---

## 3. Paleta Cromática Oficial

| Rol | Token | Hex | Uso |
| :--- | :--- | :--- | :--- |
| **Primario Estructural** | `brand.slate900` | `#0F172A` | Títulos, cabeceras oscuras, códigos QR e impresión PDF. |
| **Primario Base** | `brand.slate800` | `#1E293B` | Contenedores estructurales y alineación con diagramas de `docs/imgs/`. |
| **Acento Principal** | `brand.amber600` | `#D97706` | Botones primarios, FAB, badges `#ID` y acento de marca. |
| **Acento Luminoso** | `brand.amber500` | `#F59E0B` | Destacados sobre superficies oscuras y techo del isotipo. |
| **Acento Texto / Pill** | `brand.amber700` / `amber100` | `#B45309` / `#FEF3C7` | Etiquetas `#14` de alto contraste sobre fondo suave. |
| **Conectado / Lock Libre** | `semantic.connected` | `#059669` | Estado de red activa, Drive sincronizado y `.lock` libre (`"free"`). |
| **Lock Ocupado** | `semantic.syncing` | `#EA580C` | Espera o reintento optimista (`If-Match` / TTL `60 s`). |
| **Sin Red / Purga** | `semantic.danger` | `#DC2626` | Bloqueo obligatorio sin conectividad (`RNF-04`) y purga definitiva en papelera. |
| **Canvas / Superficies** | `neutral.canvas` / `surface` | `#F8FAFC` / `#FFFFFF` | Fondos limpios de alta legibilidad. |

---

## 4. Tipografía y Reglas de Uso

* **UI Principal:** `Fira Sans` (o `Inter` / fuente sans del sistema), pesos `400`, `500`, `600` y `700`.
* **Identificadores y Datos Técnicos:** `JetBrains Mono` / `DejaVu Sans Mono` para códigos `#ID`, enlaces `boxhome://...`, fechas **ISO-8601 UTC** y estado de `inventario.db.lock`.
* **Área de respeto mínima:** Dejar al menos un margen libre equivalente al `25%` del alto del isotipo alrededor de cualquier versión del logotipo.
* **Tamaño mínimo:** No reducir el isotipo completo por debajo de `24 px` de alto; para tamaños menores usar la versión monocroma simplificada.
