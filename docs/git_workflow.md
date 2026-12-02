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
3. Fusionar hacia `main` y crear una etiqueta semántica (`git tag vX.Y.Z`).
4. Publicar los instaladores gratuitos en **GitHub Releases** y actualizar enlaces en **GitHub Pages**.
