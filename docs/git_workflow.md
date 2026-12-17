# Flujo de Trabajo Git (Git Workflow)

Este documento define las reglas de versionado y ramificación para mantener limpia la historia del repositorio `control-almacen` y proteger la rama de producción.

---

## 1. Estrategia de Ramas

| Rama | Propósito | Regla de Protección |
| :--- | :--- | :--- |
| **`main`** | **Producción.** Contiene únicamente código estable y versiones listas para release. | **Nunca se comitea directamente en `main`.** Solo recibe fusiones desde `develop` (o `release/*` / `hotfix/*`). |
| **`develop`** | **Integración y desarrollo activo.** Reúne los avances validados antes de pasar a producción. | Rama base para iniciar nuevas tareas. |
| **`feat/<nombre>`** | Nuevas funcionalidades (ej. `feat/qr-scanner`, `feat/pdf-labels`). | Nace de `develop` y vuelve a `develop`. |
| **`fix/<nombre>`** | Corrección de errores detectados en desarrollo. | Nace de `develop` y vuelve a `develop`. |
| **`docs/<nombre>`** | Cambios o ampliaciones de documentación. | Nace de `develop` y vuelve a `develop`. |
| **`release/<vX.Y.Z>`** | Preparación final de una versión antes de publicar en `main`. | Opcional para estabilizar antes del merge a `main` y `develop`. |
| **`hotfix/<nombre>`** | Corrección urgente sobre producción. | Nace de `main` y se fusiona tanto en `main` como en `develop`. |

### Separación por Tipo de Cambio y Flujo de Integración

Para mantener limpio el historial de `develop` y evitar conflictos al integrar trabajo paralelo:

1. **No trabajar directamente sobre `develop`:** Toda tarea nueva nace desde `develop` en una rama `feat/<nombre>`, `fix/<nombre>` o `docs/<nombre>`.
2. **Separar código y documentación general:**
   * Las ramas `docs/<nombre>` (por ejemplo, `docs/fase-1`) agrupan los cambios en `README.md` y `docs/` (especificaciones, diagramas en `docs/imgs/`, `status.md`, `roadmap.md`).
   * Las ramas `feat/<nombre>` / `fix/<nombre>` (por ejemplo, `feat/prototipo`) agrupan implementación y activos del módulo (`branding/`, `prototipo/`, `app/`).
3. **Estructura de ramas en Fase 1:**
   * `develop`: base limpia sincronizada con `origin/develop`.
   * `docs/fase-1`: commits de documentación de la Fase 1 (`README.md` y `docs/`).
   * `feat/prototipo`: commits de identidad visual (`branding/`) y prototipo de interfaz (`prototipo/`).
   * `main`: se creará al publicar el primer release estable desde `develop`.
4. **Integración en `develop`:** Una vez validada cada rama, se integra en `develop` conservando el contexto del grupo de cambios (`git merge --no-ff <rama>`).

---

## 2. Convención de Mensajes de Commit

Se recomienda utilizar prefijos descriptivos siguiendo *Conventional Commits*:

* `feat:` nueva funcionalidad para la aplicación.
* `fix:` corrección de un bug.
* `docs:` cambios en documentación (`README.md`, `docs/`).
* `style:` formato de código sin cambios lógicos.
* `refactor:` reestructuración interna sin alterar comportamiento externo.
* `test:` incorporación o ajuste de pruebas.
* `chore:` mantenimiento del repositorio, dependencias o `.gitignore`.
* `build:` empaquetado, CI/CD y artefactos de release.

Ejemplo:

```text
docs: crear documentación base y guía de arquitectura de BoxHome
```

---

## 3. Archivos Ignorados y Confidencialidad

El archivo `.gitignore` en la raíz excluye explícitamente:

* `especificacion_base/` y borradores de planificación local (`idea.md`) para no ensuciar el historial público.
* Secretos locales (`.env`, almacenes de claves `.jks`, `.keystore`, certificados).
* Archivos temporales del sistema operativo, editores y artefactos de compilación.

> **Importante:** Nunca se deben versionar API Keys de Gemini, credenciales OAuth privadas ni archivos reales de prueba (`inventario.db` con datos personales).

---

## 4. Publicación de Releases hacia Producción (`main`)

1. Verificar que `develop` compila correctamente y pasa las pruebas en las plataformas soportadas (**Android**, **Windows**, **Linux**).
2. Actualizar [status.md](status.md) y notas de versión correspondientes.
3. Subir la versión en `app/pubspec.yaml` y `kBoxHomeVersion` (`app/lib/core/updates/app_version.dart`): deben coincidir con el tag.
4. Fusionar hacia `main` y crear una etiqueta semántica (`git tag vX.Y.Z`) desde `main`.
5. Al empujar el tag, el workflow **Release** compila y publica los instaladores en **GitHub Releases**, y el sitio de **GitHub Pages** se vuelve a desplegar solo. Ver [releases.md](releases.md).
