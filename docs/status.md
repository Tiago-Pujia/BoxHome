# Estado del Proyecto (Status)

**Última actualización:** 2026-12-06  
**Rama de trabajo actual:** `develop`  
**Versión publicada en producción (`main`):** Ninguna todavía (Fases 0, 1, 2, 3 y 4 completadas en `develop`).

---

## Resumen General

El proyecto **BoxHome** completó la **Fase 0** (documentación técnica, licencia `GPL-3.0` y estructura de ramas), la **Fase 1** (identidad visual en `branding/` y prototipo interactivo en `prototipo/`), la **Fase 2** (núcleo Flutter multiplataforma en `app/`, SQLite de 4 tablas + `FTS5` + `PRAGMA user_version`, Google Drive REST API v3 con `drive.file` + Google Picker, bloqueo exclusivo `.lock` y guardia `RNF-04`), la **Fase 3** (CRUD completo de inventario y catálogo opcional, movimiento atómico rápido entre cajas, compresión fotográfica `máx. 1600 px` JPEG `80%`, subida por `fileId` a `/fotos/`, descarga bajo demanda con caché local, galería multifoto + visor fullscreen, y papelera con purga física de `.jpg` en Drive) y la **Fase 4** (enlaces profundos nativos `boxhome://caja/<id>` y `boxhome://conectar?folder=<id>`, compartición de carpeta por enlace y exportación QR PNG, escáner QR con cámara en vivo `mobile_scanner` + decodificación desde imagen `zxing2` + acceso manual `#ID`, y generación vectorial/impresión de etiquetas PDF en hojas A4, Carta y rollo térmico continuo de `57 mm`).

---

## Estado por Área y Directorio

| Área / Directorio | Estado | Detalle |
| :--- | :--- | :--- |
| **Repositorio Git y Ramas** | Completado | Inicializado con `main` reservada para producción y `develop` como rama de integración activa. |
| **Licencia (`LICENSE`)** | Completado | Licencia **GNU General Public License v3.0 (GPL-3.0)** agregada en la raíz. |
| **Presentación (`README.md`)** | Completado | Documento base orientado a lectura de cliente / usuario final. |
| **Documentación (`docs/`)** | Completado | Documentación técnica, requerimientos, base de datos, diagramas (`imgs/`), guía OAuth, roadmap, workflow y `agents.md`. |
| **Identidad visual (`branding/`)** | Completado | Logotipos SVG/PNG, ícono de app + capas adaptativas Android, tokens (`tokens.json`) y hoja de identidad (`paleta-identidad.png`). |
| **Prototipo UI (`prototipo/`)** | Completado | Prototipo web temporal interactivo y referencia oficial de diseño validada en Fase 1. |
| **Aplicación Flutter (`app/`)** | En progreso *(Fases 2, 3 y 4 completadas)* | SQLite + `FTS5`, sincronización Google Drive `.lock`, CRUD completo, movimiento atómico, fotos comprimidas bajo demanda, papelera con purga física, Deep Links `boxhome://`, escáner QR (cámara + imagen + `#ID`) y etiquetas PDF vectoriales (A4, Carta y térmica `57 mm`). |
| **Distribución y Releases** | Pendiente | Pipelines para GitHub Releases y sitio informativo en GitHub Pages (Fase 6). |

---

## Plataformas Objetivo

| Plataforma | Alcance en el Proyecto | Estado |
| :--- | :--- | :--- |
| **Android** (`.apk`) | Activo — GitHub Releases | En desarrollo activo en `app/android/` (Fases 2 a 4 listas; cámara QR y esquema `boxhome://` declarados) |
| **Windows** (`.exe`) | Activo — GitHub Releases | En desarrollo activo en `app/windows/` (Fases 2 a 4 listas) |
| **Linux** (`AppImage`, `.deb`, Arch, Fedora) | Activo — GitHub Releases | En desarrollo activo, entrada `.desktop` (`x-scheme-handler/boxhome`) y compilación nativa verificada en `app/linux/` (Fases 2 a 4 listas) |
| **iOS (iPhone) y macOS** | Documentado — Implementación a futuro | Fuera de alcance inicial (sin tiendas pagas) |

---

## Próximos Pasos Inmediatos (Fase 5)

1. Implementar controlador lineal unificado de historial **Back / Forward** (`NavigationHistoryController`) con restauración instantánea (*bfcache* de sesión y desplazamiento vertical) y limpieza al desvincular carpeta de Drive.
2. Integrar captura global de botones laterales del ratón (`Mouse 4` / `Mouse 5`), manejo jerárquico de retroceso en Android (`PopScope`) y atajos de teclado (`F5` / `Ctrl+R`, `Alt+←/→`, `Ctrl+K`, `Ctrl+F` inline, zoom `80%–150%` y `Esc`).
3. Incorporar menús contextuales en tarjetas de almacenes/cajas, controles opcionales discretos en barra superior y protección de formularios con cambios sin guardar en ventana única.
