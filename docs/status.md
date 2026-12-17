# Estado del Proyecto (Status)

**Última actualización:** 2026-12-17  
**Rama de trabajo actual:** `develop`  
**Versión publicada en producción (`main`):** Ninguna todavía (Fases 0 a 6 completadas en `develop`; la primera release sale al fusionar a `main` y crear el tag `v0.2.0` o posterior).

---

## Resumen General

El proyecto **BoxHome** completó la **Fase 0** (documentación técnica, licencia `GPL-3.0` y estructura de ramas), la **Fase 1** (identidad visual en `branding/` y prototipo interactivo en `prototipo/`), la **Fase 2** (núcleo Flutter multiplataforma en `app/`, SQLite de 4 tablas + `FTS5` + `PRAGMA user_version`, Google Drive REST API v3 con `drive.file` + Google Picker, bloqueo exclusivo `.lock` y guardia `RNF-04`), la **Fase 3** (CRUD completo de inventario y catálogo opcional, movimiento atómico rápido entre cajas, compresión fotográfica `máx. 1600 px` JPEG `80%`, subida por `fileId` a `/fotos/`, descarga bajo demanda con caché local, galería multifoto + visor fullscreen, y papelera con purga física de `.jpg` en Drive), la **Fase 4** (enlaces profundos nativos `boxhome://caja/<id>` y `boxhome://conectar?folder=<id>`, compartición de carpeta por enlace y exportación QR PNG, escáner QR con cámara en vivo `mobile_scanner` + decodificación desde imagen `zxing2` + acceso manual `#ID`, y generación vectorial/impresión de etiquetas PDF en hojas A4, Carta y rollo térmico continuo de `57 mm`) y la **Fase 5** (ergonomía y navegación tipo navegador web en ventana única `RNF-06`: historial unificado Back/Forward de 80 entradas con restauración instantánea de `scrollOffset` sin red ni `.lock`, soporte global para `Mouse 4/5`, `PopScope`, `F5`/`Ctrl+R`/`Ctrl+Shift+R`, `Alt+←/→`, `Alt+Home`, `Ctrl+K`, `Ctrl+F` con `BrowserFindBar`, zoom adaptable `80%–150%` persistido, menús contextuales en tarjetas, controles opcionales `← → ↻` ocultos por defecto y protección de formularios con cambios sin guardar). Además, se incorporó el **modo oscuro** (mejora del roadmap): selector *Sistema / Claro / Oscuro* en **Compartir y Ajustes** con persistencia local, paleta basada en `colors.dark` de `branding/tokens.json` y etiquetas PDF / QR siempre sobre blanco. También se sumaron la **introducción de primer uso** (6 pantallas con **Omitir**, que se puede volver a ver desde **Ajustes**), **deslizar hacia abajo para recargar** en móvil (Fase 5), la **lectura sin cuenta por URL pública** de Drive con el `db` del QR (sin Clave de API) y la **autorización de la carpeta compartida eligiendo sus archivos de a uno** en Google Picker (con `drive.file` elegir solo la carpeta no da acceso a su contenido), el **cierre de sesión sin revocar** el permiso en los demás dispositivos (con aviso **Iniciar sesión** si Google rechaza la sesión). La **Fase 6** dejó lista la distribución: workflow de **GitHub Releases** por tag `vX.Y.Z` (APK firmado, instalador `.exe` de Inno Setup que registra `boxhome://`, `.tar.gz`, `.deb`, `.rpm`, Arch `.pkg.tar.zst` y `SHA256SUMS.txt`), CI de `analyze` + `test`, **aviso in-app de nuevas versiones** (barra superior descartable, tarjeta *Versión y actualizaciones* en Ajustes e integración con la guardia de `PRAGMA user_version`) y el **sitio informativo en GitHub Pages** (`site/`, con descargas y política de privacidad).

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
| **Aplicación Flutter (`app/`)** | En progreso *(Fases 2 a 6 completadas)* | SQLite + `FTS5`, sincronización Google Drive `.lock`, CRUD completo, movimiento atómico, fotos comprimidas bajo demanda, papelera con purga física, Deep Links `boxhome://`, escáner QR, etiquetas PDF vectoriales, navegación/atajos estilo navegador web (`RNF-06`, incluido deslizar para recargar en móvil), modo oscuro, introducción de primer uso y aviso de nuevas versiones en GitHub Releases. |
| **Distribución y Releases** | Completado *(Fase 6)* | Workflows `release.yml`, `ci.yml` y `pages.yml`, recetas en `app/packaging/`, aviso in-app de versiones (`lib/core/updates/`) y sitio en `site/`. Ver [releases.md](releases.md). Falta cargar los secretos y publicar el primer tag. |

---

## Plataformas Objetivo

| Plataforma | Alcance en el Proyecto | Estado |
| :--- | :--- | :--- |
| **Android** (`.apk`) | Activo — GitHub Releases | APK firmado con clave de release en CI (`key.properties` desde secretos); `PopScope`, cámara QR y esquema `boxhome://` |
| **Windows** (`.exe`) | Activo — GitHub Releases | Instalador Inno Setup por usuario con runtime VC++ y registro de `boxhome://`; `Mouse 4/5`, atajos y zoom (sin probar todavía en un equipo Windows real) |
| **Linux** (Arch, `.deb`, Fedora) | Activo — GitHub Releases | Compilado en Ubuntu 22.04; `.deb`, `.rpm`, `.pkg.tar.zst` y `.tar.gz` con el mismo árbol de archivos; `.desktop` con `x-scheme-handler/boxhome` |
| **iOS (iPhone) y macOS** | Documentado — Implementación a futuro | Fuera de alcance inicial (sin tiendas pagas) |

---

## Próximos Pasos Inmediatos

1. **Primera release:** cargar los secretos (`BOXHOME_OAUTH_DEFINES` y el keystore de Android), activar Pages (*Source: GitHub Actions*), fusionar `develop` → `main` y crear el tag. Pasos en [releases.md](releases.md).
2. **Windows:** probar el instalador en un equipo real y reenviar los enlaces `boxhome://` a la instancia ya abierta.
3. **Fase 7:** asistente de búsqueda en lenguaje natural con Gemini (BYOK).
