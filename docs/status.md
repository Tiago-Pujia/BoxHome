# Estado del Proyecto (Status)

**Última actualización:** 2026-12-05  
**Rama de trabajo actual:** `develop`  
**Versión publicada en producción (`main`):** Ninguna todavía (Fases 0, 1 y 2 completadas en `develop`).

---

## Resumen General

El proyecto **BoxHome** completó la **Fase 0** (documentación técnica, licencia `GPL-3.0` y estructura de ramas), la **Fase 1** (identidad visual en `branding/` y prototipo interactivo en `prototipo/`) y la **Fase 2** (núcleo multiplataforma en `app/` con Flutter para Android, Windows y Linux, motor SQLite de 4 tablas + `FTS5` con triggers y `PRAGMA user_version`, integración con Google Drive REST API v3 bajo `drive.file` + Google Picker, protocolo de bloqueo exclusivo `If-Match`/`ETag` sobre `inventario.db.lock` con respaldo `.bak`, y guardia obligatoria de conectividad `RNF-04`).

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
| **Aplicación Flutter (`app/`)** | En progreso *(Fase 2 completada)* | Núcleo Flutter con diseño fiel a `prototipo/`, SQLite (`sqlite3` + `FTS5` + triggers + `PRAGMA user_version`), OAuth 2.0 PKCE (`drive.file` + Google Picker) en `flutter_secure_storage`, protocolo `inventario.db.lock` (`If-Match`, TTL `60s`, `.bak`), guardia `RNF-04` y pruebas automatizadas aprobadas. |
| **Distribución y Releases** | Pendiente | Pipelines para GitHub Releases y sitio informativo en GitHub Pages (Fase 6). |

---

## Plataformas Objetivo

| Plataforma | Alcance en el Proyecto | Estado |
| :--- | :--- | :--- |
| **Android** (`.apk`) | Activo — GitHub Releases | Núcleo inicializado en `app/android/` (Fase 2) |
| **Windows** (`.exe`) | Activo — GitHub Releases | Núcleo inicializado en `app/windows/` (Fase 2) |
| **Linux** (`AppImage`, `.deb`, Arch, Fedora) | Activo — GitHub Releases | Núcleo inicializado y compilación nativa verificada en `app/linux/` (Fase 2) |
| **iOS (iPhone) y macOS** | Documentado — Implementación a futuro | Fuera de alcance inicial (sin tiendas pagas) |

---

## Próximos Pasos Inmediatos (Fase 3)

1. Implementar compresión automática de fotografías (`máx. 1600 px`, JPEG `80%`), subida por `fileId` a la subcarpeta `/fotos/` de Google Drive, descarga bajo demanda y caché local en disco.
2. Completar galería multiphoto con portada predeterminada, visor en pantalla completa y adjunto de fotos en los modales de Almacenes, Cajas y Productos dentro de `app/`.
3. Verificar purga física de extremo a extremo desde **Archivados / Papelera** eliminando también los `.jpg` correspondientes en `/fotos/` de Google Drive.
