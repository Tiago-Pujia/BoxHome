# Empaquetado de BoxHome

Recetas que usa el workflow [`release.yml`](../../.github/workflows/release.yml)
para publicar en GitHub Releases. Ninguna compila desde fuentes: todas
reempaquetan la salida de `flutter build`.

| Archivo | Salida |
| :--- | :--- |
| `linux/stage_tree.sh` | Árbol FHS común (`/usr/lib/boxhome`, `/usr/bin/boxhome`, `.desktop`, íconos, licencia). |
| `linux/build_packages.sh` | `.tar.gz`, `.deb` (Debian/Ubuntu) y `.rpm` (Fedora). |
| `linux/arch/PKGBUILD` | `.pkg.tar.zst` (Arch). Versión y bundle por `BOXHOME_PKGVER`, `BOXHOME_PKGREL`, `BOXHOME_BUNDLE_DIR`. |
| `linux/rpm/boxhome.spec` | Spec binaria que usa `build_packages.sh`. |
| `windows/boxhome.iss` | Instalador `.exe` (Inno Setup 6), registra el esquema `boxhome://`. |

Prueba local en Linux (requiere `dpkg-deb` y `rpmbuild`):

```bash
flutter build linux --release --dart-define-from-file="$HOME/.config/boxhome/oauth_defines.json"
bash packaging/linux/build_packages.sh build/linux/x64/release/bundle 0.2.0 build/dist
```

Ver [docs/releases.md](../../docs/releases.md) para publicar una versión.
