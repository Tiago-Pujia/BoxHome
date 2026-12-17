# Publicar una versión (GitHub Releases y GitHub Pages)

BoxHome se distribuye gratis por **GitHub Releases** y tiene un sitio informativo en **GitHub Pages**. Todo lo arman tres workflows de GitHub Actions:

| Workflow | Cuándo corre | Qué hace |
| :--- | :--- | :--- |
| [`ci.yml`](../.github/workflows/ci.yml) | Push a `develop` / `main` y PRs que tocan `app/` | `flutter analyze` + `flutter test`. |
| [`release.yml`](../.github/workflows/release.yml) | Push de un tag `vX.Y.Z` (o a mano con un tag existente) | Verifica versión y tests, compila Android, Windows y Linux, empaqueta y publica la release. |
| [`pages.yml`](../.github/workflows/pages.yml) | Push a `main` que toca `site/`, `branding/` o `docs/imgs/`, al publicar una release, o a mano | Arma `site/` con `site/build.sh` y lo despliega en Pages. |

---

## 1. Archivos de cada release

| Plataforma | Archivo | Cómo se arma |
| :--- | :--- | :--- |
| Android (universal) | `BoxHome-<ver>-android.apk` | `flutter build apk --release`, firmado con la clave de release. Sirve en ARM64, ARMv7 y x86_64: es el que ofrece la app al actualizar. |
| Android (por ABI) | `BoxHome-<ver>-android-{arm64-v8a,armeabi-v7a,x86_64}.apk` | `flutter build apk --release --split-per-abi`: más livianos, uno por procesador. |
| Windows x64 / ARM64 | `BoxHome-<ver>-windows-{x64,arm64}-setup.exe` | `flutter build windows` (runners `windows-2022` y `windows-11-arm`) + runtime VC++ + Inno Setup ([`boxhome.iss`](../app/packaging/windows/boxhome.iss), `/DMyAppArch`). Instala por usuario (sin administrador) y registra `boxhome://`. |
| Linux | `boxhome-<ver>-linux-{x86_64,aarch64}.tar.gz` | Bundle portable. |
| Debian / Ubuntu | `boxhome_<ver>_{amd64,arm64}.deb` | [`build_packages.sh`](../app/packaging/linux/build_packages.sh) (`dpkg-deb`). |
| Fedora | `boxhome-<ver>-1.{x86_64,aarch64}.rpm` | `build_packages.sh` + [`boxhome.spec`](../app/packaging/linux/rpm/boxhome.spec) (`rpmbuild`). |
| Arch | `boxhome-<ver>-1-{x86_64,aarch64}.pkg.tar.zst` | [`PKGBUILD`](../app/packaging/linux/arch/PKGBUILD) con `makepkg` en un contenedor `archlinux:base-devel`; aarch64 se empaqueta con un `makepkg.conf` con `CARCH=aarch64` (`package()` solo copia archivos). |
| Todas | `SHA256SUMS.txt` | Sumas SHA-256 de todos los archivos. |

Linux se compila en **Ubuntu 22.04** (glibc 2.35), en `ubuntu-22.04` para x86_64 y en `ubuntu-22.04-arm` para ARM64, para que el binario corra también en distros más viejas. Los jobs ARM (y Windows) instalan Flutter clonando el SDK en el tag de `FLUTTER_VERSION`, que funciona igual en cualquier arquitectura. Los tres paquetes Linux instalan exactamente lo mismo ([`stage_tree.sh`](../app/packaging/linux/stage_tree.sh)): `/usr/lib/boxhome`, `/usr/bin/boxhome`, `boxhome.desktop` (con `x-scheme-handler/boxhome`), íconos `hicolor` y la licencia.

En versiones con prerelease (`0.3.0-beta.1`), la release se marca como *prerelease* y los paquetes usan `0.3.0~beta.1` (`.deb`/`.rpm`) o `0.3.0beta.1` (Arch), que ordenan antes de `0.3.0`.

---

## 2. Secretos del repositorio (una sola vez)

En **GitHub → Settings → Secrets and variables → Actions**:

| Secreto | Contenido |
| :--- | :--- |
| `BOXHOME_OAUTH_DEFINES` | El JSON completo que se pasa a `--dart-define-from-file` (las mismas claves `BOXHOME_*` del archivo local). Ver [google_drive_oauth.md](google_drive_oauth.md). |
| `ANDROID_KEYSTORE_BASE64` | El keystore de release en base64: `base64 -w0 boxhome-release.jks`. |
| `ANDROID_KEYSTORE_PASSWORD` | Contraseña del keystore. |
| `ANDROID_KEY_ALIAS` | Alias de la clave. |
| `ANDROID_KEY_PASSWORD` | Contraseña de la clave. |

Sin `BOXHOME_OAUTH_DEFINES` o sin keystore, el workflow falla a propósito: no se publican binarios sin inicio de sesión ni APK firmados con la clave de depuración.

### Clave de firma de Android

```bash
keytool -genkeypair -v -keystore boxhome-release.jks -alias boxhome \
  -keyalg RSA -keysize 4096 -validity 10000
keytool -list -v -keystore boxhome-release.jks -alias boxhome   # muestra el SHA-1
```

* **Guardá el `.jks` y sus contraseñas fuera del repo** (gestor de contraseñas). Si se pierde, las nuevas versiones no se pueden instalar encima de las anteriores.
* El inicio de sesión en Android usa el cliente OAuth de **App de escritorio** (loopback + PKCE), que no depende de la firma del APK. Solo si creaste el cliente opcional de tipo **Android** en Google Cloud tenés que cargarle el SHA-1 de esta clave. Ver [google_drive_oauth.md](google_drive_oauth.md) (paso 5.1).
* Un APK firmado con la clave de release no se instala encima de uno compilado localmente con la de depuración: hay que desinstalar el anterior (los datos están en Drive, no se pierden).

Gradle usa la clave de release solo si existe `app/android/key.properties` (ignorado por git; el workflow lo genera). Sin ese archivo, `flutter build apk --release` sigue firmando con la clave de depuración, como hasta ahora.

---

## 3. Publicar una versión

1. En una rama `chore/version-X.Y.Z` desde `develop`, subí la versión en **los dos lugares** (el workflow y `test/update_checker_test.dart` verifican que coincidan):
   * `app/pubspec.yaml` → `version: X.Y.Z+N` (subí también el `+N`: es el `versionCode` de Android).
   * `app/lib/core/updates/app_version.dart` → `const String kBoxHomeVersion = 'X.Y.Z';`
2. `flutter analyze` y `flutter test` en verde, merge a `develop`.
3. Merge de `develop` a `main` (ver [git_workflow.md](git_workflow.md)).
4. Desde `main`: `git tag vX.Y.Z && git push origin main vX.Y.Z`.
5. El workflow **Release** compila todo (~20 min) y publica la release con notas generadas automáticamente. Al publicarse, **Sitio (GitHub Pages)** se vuelve a desplegar.

Para repetir una publicación fallida sin crear otro tag: **Actions → Release → Run workflow** con el tag existente.

---

## 4. Aviso de nuevas versiones en la app

* Al abrir la app (con conexión), `GitHubReleasesUpdateChecker` consulta `GET https://api.github.com/repos/Tiago-Pujia/control-almacen/releases/latest`. Es una petición anónima: no envía datos del inventario ni de la cuenta. Las *prereleases* no cuentan como "última".
* Si el tag es mayor que `kBoxHomeVersion` (comparación SemVer en `AppVersion`), aparece un aviso descartable debajo de la barra superior. Al cerrarlo se recuerda esa versión (`BrowserUxPreferences.dismissedUpdateVersion`) y no vuelve a aparecer hasta que salga otra.
* **Ajustes → Versión y actualizaciones** muestra la versión instalada, el estado, el botón **Buscar actualizaciones** y el interruptor **Avisarme cuando haya una versión nueva** (`checkForUpdates`, en `flutter_secure_storage`, nunca en la BD ni Drive).
* **Descargar** abre el `.apk` universal en Android, el instalador `.exe` de la arquitectura del equipo en Windows (x64 o ARM64, por `Abi.current()`) y la página de la release en Linux (el paquete depende de la distro).
* **Integración con `PRAGMA user_version`:** si el inventario remoto tiene un esquema más nuevo que el soportado, la guardia bloqueante consulta la última versión **aunque los avisos estén apagados** y su botón pasa a ser **Descargar BoxHome X.Y.Z ↗**.
* Sin conexión no se consulta nada (`RNF-04`). En los tests, `BoxHomeController` se arma sin `updateChecker` y nunca sale a la red.

---

## 5. Sitio en GitHub Pages

* Fuente en [`site/`](../site): `index.html` (portada y descargas), `privacidad.html` (política de privacidad, útil también para la pantalla de consentimiento de Google), `styles.css` (tokens de `branding/tokens.json`, claro y oscuro) y `downloads.js`.
* `downloads.js` resuelve cada botón (y cada chip de arquitectura) contra los archivos de `releases/latest`; si la API de GitHub no responde, los enlaces quedan apuntando a la página de releases.
* `site/build.sh <dir>` copia además logos, íconos, capturas (`docs/imgs/`), fuentes y la licencia, para no duplicar binarios. Vista previa local:

```bash
bash site/build.sh /tmp/boxhome-site && python3 -m http.server -d /tmp/boxhome-site
```

* Activación (una sola vez): **Settings → Pages → Source: GitHub Actions**. El sitio queda en `https://tiago-pujia.github.io/control-almacen/`.
* Es exclusivamente informativo: **no es un cliente web** de BoxHome.

---

## 6. Pendientes conocidos

* **Compilaciones ARM64 sin probar:** Windows ARM64 y Linux ARM64 recién se compilan en la primera release; si algún plugin no soporta la arquitectura, el job falla sin frenar los demás (`fail-fast: false`), pero `publish` necesita todos.
* **Windows, instancia única:** el instalador registra `boxhome://`, pero abrir un enlace con BoxHome ya abierta lanza otra ventana (falta reenviar el enlace a la instancia existente en `windows/runner/main.cpp`).
* **Firma de código en Windows:** el instalador no está firmado; SmartScreen puede advertir la primera vez ("Más información → Ejecutar de todas formas").
* **Actualización automática:** la app avisa y abre la descarga, pero no se instala sola.
