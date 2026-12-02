# Estado del Proyecto (Status)

**Última actualización:** 2026-12-02  
**Rama de trabajo actual:** `develop`  
**Versión publicada en producción (`main`):** Ninguna todavía (proyecto en etapa inicial de documentación).

---

## Resumen General

El proyecto **BoxHome** ha completado su fase inicial de estructuración del repositorio, licencia libre (`GPL-3.0`) y documentación técnica base extraída de la especificación inicial. Aún no se ha iniciado el desarrollo del prototipo ni del código fuente Flutter.

---

## Estado por Área y Directorio

| Área / Directorio | Estado | Detalle |
| :--- | :--- | :--- |
| **Repositorio Git y Ramas** | Completado | Inicializado con `main` reservada para producción y `develop` como rama de desarrollo activo. |
| **Licencia (`LICENSE`)** | Completado | Licencia **GNU General Public License v3.0 (GPL-3.0)** agregada en la raíz. |
| **Presentación (`README.md`)** | Completado | Documento base orientado a lectura de cliente / usuario final. |
| **Documentación (`docs/`)** | Completado | Documentación técnica, requerimientos, base de datos, diagramas (`imgs/`), roadmap, workflow y guía para agentes. |
| **Identidad visual (`branding/`)** | Pendiente | Logotipos, paleta de colores e íconos oficiales por crear. |
| **Prototipo UI (`prototipo/`)** | Pendiente | Prototipo temporal de interfaz previo al desarrollo en Flutter. |
| **Aplicación Flutter (`app/`)** | Pendiente | Implementación del núcleo SQLite, sincronización Google Drive, UI, QR/PDF e IA. |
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

1. Definir identidad visual y recursos gráficos base en `branding/`.
2. Construir prototipo navegable/visual en `prototipo/` para validar flujos principales (Almacenes → Cajas → Productos, QR y papelera).
3. Inicializar proyecto Flutter en `app/` respetando las invariantes definidas en [arquitectura.md](arquitectura.md), [base_de_datos.md](base_de_datos.md) y [agents.md](agents.md).
