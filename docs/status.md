# Estado del Proyecto (Status)

**Última actualización:** 2026-12-17  
**Rama de trabajo actual:** `develop`  
**Versión publicada en producción (`main`):** Ninguna todavía (Fases 0 a 5 completadas en `develop`).

---

## Resumen General

El proyecto **BoxHome** completó la **Fase 0** (documentación técnica, licencia `GPL-3.0` y estructura de ramas), la **Fase 1** (identidad visual en `branding/` y prototipo interactivo en `prototipo/`), la **Fase 2** (núcleo Flutter multiplataforma en `app/`, SQLite de 4 tablas + `FTS5` + `PRAGMA user_version`, Google Drive REST API v3 con `drive.file` + Google Picker, bloqueo exclusivo `.lock` y guardia `RNF-04`), la **Fase 3** (CRUD completo de inventario y catálogo opcional, movimiento atómico rápido entre cajas, compresión fotográfica `máx. 1600 px` JPEG `80%`, subida por `fileId` a `/fotos/`, descarga bajo demanda con caché local, galería multifoto + visor fullscreen, y papelera con purga física de `.jpg` en Drive), la **Fase 4** (enlaces profundos nativos `boxhome://caja/<id>` y `boxhome://conectar?folder=<id>`, compartición de carpeta por enlace y exportación QR PNG, escáner QR con cámara en vivo `mobile_scanner` + decodificación desde imagen `zxing2` + acceso manual `#ID`, y generación vectorial/impresión de etiquetas PDF en hojas A4, Carta y rollo térmico continuo de `57 mm`) y la **Fase 5** (ergonomía y navegación tipo navegador web en ventana única `RNF-06`: historial unificado Back/Forward de 80 entradas con restauración instantánea de `scrollOffset` sin red ni `.lock`, soporte global para `Mouse 4/5`, `PopScope`, `F5`/`Ctrl+R`/`Ctrl+Shift+R`, `Alt+←/→`, `Alt+Home`, `Ctrl+K`, `Ctrl+F` con `BrowserFindBar`, zoom adaptable `80%–150%` persistido, menús contextuales en tarjetas, controles opcionales `← → ↻` ocultos por defecto y protección de formularios con cambios sin guardar). Además, se incorporó el **modo oscuro** (mejora del roadmap): selector *Sistema / Claro / Oscuro* en **Compartir y Ajustes** con persistencia local, paleta basada en `colors.dark` de `branding/tokens.json` y etiquetas PDF / QR siempre sobre blanco. También se sumaron la **introducción de primer uso** (6 pantallas con **Omitir**, que se puede volver a ver desde **Ajustes**), **deslizar hacia abajo para recargar** en móvil (Fase 5), la **lectura sin cuenta por URL pública** de Drive con el `db` del QR (sin Clave de API) y la **autorización de la carpeta compartida eligiendo solo la carpeta** en Google Picker.

---

## Estado por Área y Directorio

| Área / Directorio | Estado | Detalle |
| :--- | :--- | :--- |
| **Repositorio Git y Ramas** | Completado | Inicializado con `main` reservada para producción y `develop` como rama de integración activa. |
| **Licencia (`LICENSE`)** | Completado | Licencia **GNU General Public License v3.0 (GPL-3.0)** agregada en la raíz. |
| **Presentación (`README.md`)** | Completado | Documento base orientado a lectura de cliente / usuario final. |
| **Documentación (`docs/`)** | Completado | Documentación técnica, requerimientos, base de datos, diagramas (`imgs/`), guía OAuth, roadmap, workflow y `agents.md`. |
| **Identidad visual (`branding/`)** | Completado | Logotipos SVG/PNG, ícono de app + capas adaptativas Android, tokens (`tokens.json`) y hoja de identidad (`paleta-identidad.png`). |
| **Prototipo UI (`prototipo/`)** | Desechado | Prototipo web temporal de la Fase 1. Ya no se mantiene ni es referencia de diseño: la referencia es la app Flutter (`app/`) y `branding/tokens.json`. |
| **Aplicación Flutter (`app/`)** | En progreso *(Fases 2 a 5 completadas)* | SQLite + `FTS5`, sincronización Google Drive `.lock`, CRUD completo, movimiento atómico, fotos comprimidas bajo demanda, papelera con purga física, Deep Links `boxhome://`, escáner QR, etiquetas PDF vectoriales, navegación/atajos estilo navegador web (`RNF-06`, incluido deslizar para recargar en móvil), modo oscuro e introducción de primer uso. |
| **Distribución y Releases** | Pendiente *(Siguiente — Fase 6)* | Pipelines para GitHub Releases, verificador in-app de actualizaciones y sitio informativo en GitHub Pages. |

---

## Plataformas Objetivo

| Plataforma | Alcance en el Proyecto | Estado |
| :--- | :--- | :--- |
| **Android** (`.apk`) | Activo — GitHub Releases | En desarrollo activo en `app/android/` (Fases 2 a 5 listas; `PopScope`, cámara QR y esquema `boxhome://`) |
| **Windows** (`.exe`) | Activo — GitHub Releases | En desarrollo activo en `app/windows/` (Fases 2 a 5 listas; `Mouse 4/5`, atajos y zoom) |
| **Linux** (Arch, `.deb`, Fedora) | Activo — GitHub Releases | En desarrollo activo y compilación nativa verificada en `app/linux/` (Fases 2 a 5 listas; `Mouse 4/5`, atajos, `.desktop` y zoom) |
| **iOS (iPhone) y macOS** | Documentado — Implementación a futuro | Fuera de alcance inicial (sin tiendas pagas) |

---

## Próximos Pasos Inmediatos (Fase 6)

1. Automatizar los flujos de compilación y empaquetado gratuito en **GitHub Releases** para **Android** (`.apk`), **Windows** (instalador `.exe`) y **Linux** (paquetes nativos Arch `.pkg.tar.zst` / `PKGBUILD`, `.deb` y Fedora `.rpm`).
2. Incorporar verificación in-app de nuevas versiones publicadas en GitHub Releases (integrada también con el aviso de esquema superior `PRAGMA user_version`).
3. Construir el sitio web estático en **GitHub Pages** exclusivamente informativo y de descarga directa de la última release.
