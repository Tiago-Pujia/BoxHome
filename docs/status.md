# Estado del Proyecto (Status)

**Última actualización:** 2026-12-05  
**Rama de trabajo actual:** `develop`  
**Versión publicada en producción (`main`):** Ninguna todavía (Fases 0, 1, 2 y 3 completadas en `develop`).

---

## Resumen General

El proyecto **BoxHome** completó la **Fase 0** (documentación técnica, licencia `GPL-3.0` y estructura de ramas), la **Fase 1** (identidad visual en `branding/` y prototipo interactivo en `prototipo/`), la **Fase 2** (núcleo Flutter multiplataforma en `app/`, SQLite de 4 tablas + `FTS5` + `PRAGMA user_version`, Google Drive REST API v3 con `drive.file` + Google Picker, bloqueo exclusivo `.lock` y guardia `RNF-04`) y la **Fase 3** (CRUD completo de inventario y catálogo opcional, movimiento atómico rápido entre cajas, compresión fotográfica `máx. 1600 px` JPEG `80%`, subida por `fileId` a `/fotos/`, descarga estrictamente bajo demanda con caché local, galería multifoto con portada + visor fullscreen, y papelera con purga física de `.jpg` en Google Drive).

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
| **Aplicación Flutter (`app/`)** | En progreso *(Fases 2 y 3 completadas)* | Núcleo SQLite + `FTS5`, sincronización Google Drive `.lock`, CRUD completo, movimiento atómico entre cajas, compresión JPEG `1600 px`/`80%`, fotos bajo demanda + galería/fullscreen y purga física en papelera. |
| **Distribución y Releases** | Pendiente | Pipelines para GitHub Releases y sitio informativo en GitHub Pages (Fase 6). |

---

## Plataformas Objetivo

| Plataforma | Alcance en el Proyecto | Estado |
| :--- | :--- | :--- |
| **Android** (`.apk`) | Activo — GitHub Releases | En desarrollo activo en `app/android/` (Fases 2 y 3 listas) |
| **Windows** (`.exe`) | Activo — GitHub Releases | En desarrollo activo en `app/windows/` (Fases 2 y 3 listas) |
| **Linux** (`AppImage`, `.deb`, Arch, Fedora) | Activo — GitHub Releases | En desarrollo activo y compilación nativa verificada en `app/linux/` (Fases 2 y 3 listas) |
| **iOS (iPhone) y macOS** | Documentado — Implementación a futuro | Fuera de alcance inicial (sin tiendas pagas) |

---

## Próximos Pasos Inmediatos (Fase 4)

1. Implementar Deep Links nativos (`app_links`) para `boxhome://caja/<id_caja>` y `boxhome://conectar?folder=<id_carpeta_drive>`.
2. Integrar escáner QR con cámara nativa en dispositivos compatibles junto al acceso manual por `#ID` o nombre (**RF-06**) y compartición de carpeta (**RF-08**).
3. Implementar generación, exportación e impresión real de etiquetas **PDF** en hojas **A4 / Carta** (`2 × 4`, `3 × 7`, `1 × 1`) y rollo continuo para **mini impresora térmica portátil (`57 mm`)** (**RF-05**).
