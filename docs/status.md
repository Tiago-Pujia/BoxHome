# Estado del Proyecto (Status)

**Última actualización:** 2026-12-05  
**Rama de trabajo actual:** `feat/prototipo-ux-mejoras` (derivada de `develop`)  
**Versión publicada en producción (`main`):** Ninguna todavía (Fase 1 completada; código Flutter en preparación).

---

## Resumen General

El proyecto **BoxHome** completó la **Fase 0** (documentación técnica, licencia `GPL-3.0` y estructura de ramas) y la **Fase 1** (identidad visual completa en `branding/` y prototipo navegable e interactivo en `prototipo/`). El prototipo valida la jerarquía **Almacenes → Cajas → Productos**, la búsqueda instantánea integrada en `Almacenes` (`FTS5`), el escáner QR, la generación de etiquetas PDF imprimibles (`A4` / `Carta` / térmica `57 mm`), el flujo de papelera y las guardas de conectividad (`RNF-04`) y bloqueo optimista.

---

## Estado por Área y Directorio

| Área / Directorio | Estado | Detalle |
| :--- | :--- | :--- |
| **Repositorio Git y Ramas** | Completado | Inicializado con `main` reservada para producción y `develop` como rama de desarrollo activo. |
| **Licencia (`LICENSE`)** | Completado | Licencia **GNU General Public License v3.0 (GPL-3.0)** agregada en la raíz. |
| **Presentación (`README.md`)** | Completado | Documento base orientado a lectura de cliente / usuario final. |
| **Documentación (`docs/`)** | Completado | Documentación técnica, requerimientos, base de datos, diagramas (`imgs/`), roadmap, workflow y guía para agentes. |
| **Identidad visual (`branding/`)** | Completado | Logotipos SVG/PNG (horizontal claro/oscuro, vertical, isotipo y monocromo), ícono de app + capas adaptativas Android, tokens (`tokens.json`) y hoja de identidad (`paleta-identidad.png`). |
| **Prototipo UI (`prototipo/`)** | Completado | Prototipo web temporal interactivo y autocontenido (desktop y móvil) con generador QR real, vista previa e impresión PDF A4/Carta/térmica 57 mm, buscador instantáneo, carga de fotos y papelera. |
| **Aplicación Flutter (`app/`)** | Pendiente | Próxima etapa (Fase 2 en adelante): núcleo SQLite, sincronización Google Drive, UI fiel a `prototipo/`, QR/PDF, navegación tipo navegador web e IA. |
| **Distribución y Releases** | Pendiente | Pipelines para GitHub Releases y sitio informativo en GitHub Pages. |

---

## Plataformas Objetivo

| Plataforma | Alcance en el Proyecto | Estado |
| :--- | :--- | :--- |
| **Android** (`.apk`) | Activo — GitHub Releases | Pendiente de implementación |
| **Windows** (`.exe`) | Activo — GitHub Releases | Pendiente de implementación |
| **Linux** (`AppImage`, `.deb`, Arch, Fedora) | Activo — GitHub Releases | Pendiente de implementación |
| **iOS (iPhone) y macOS** | Documentado — Implementación a futuro | Fuera de alcance inicial (sin tiendas pagas) |

---

## Próximos Pasos Inmediatos

1. Inicializar el proyecto Flutter en `app/` replicando fielmente cada estilo, margen, botón, componente y layout del prototipo en `prototipo/`, consumiendo los tokens definidos en [branding/tokens.json](../branding/tokens.json) y respetando las invariantes de [arquitectura.md](arquitectura.md), [base_de_datos.md](base_de_datos.md) y [agents.md](agents.md).
2. Implementar el esquema SQLite de 4 tablas con `FTS5`, `PRAGMA foreign_keys = ON` y `PRAGMA user_version`.
3. Integrar autenticación `drive.file` + *Google Picker* (según [google_drive_oauth.md](google_drive_oauth.md)) y protocolo optimista sobre `inventario.db.lock` (`If-Match` / `ETag`).
