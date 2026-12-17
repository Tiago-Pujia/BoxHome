#!/usr/bin/env bash
# Empaqueta el bundle Linux de BoxHome como .tar.gz, .deb y .rpm.
# El paquete de Arch (.pkg.tar.zst) se arma aparte con `arch/PKGBUILD`
# porque necesita `makepkg` (en CI corre dentro de un contenedor archlinux).
#
# Uso: build_packages.sh <bundle_dir> <version> <out_dir>
#   version: la de pubspec.yaml sin build (p. ej. 0.3.0 o 0.3.0-beta.1).
# Requiere: dpkg-deb y rpmbuild (paquete `rpm` en Debian/Ubuntu).
set -euo pipefail

bundle_dir="$(realpath "${1:?Falta el directorio del bundle}")"
version="${2:?Falta la versión}"
out_dir="$(realpath -m "${3:?Falta el directorio de salida}")"

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "${script_dir}/../../.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "${work}"' EXIT
mkdir -p "${out_dir}"

# Debian y RPM ordenan las prereleases con `~` (0.3.0~beta.1 < 0.3.0).
pkg_version="${version//-/\~}"

# --- .tar.gz portable -------------------------------------------------------
tar -C "$(dirname "${bundle_dir}")" \
  --transform "s|^$(basename "${bundle_dir}")|boxhome-${version}|" \
  -czf "${out_dir}/boxhome-${version}-linux-x86_64.tar.gz" \
  "$(basename "${bundle_dir}")"

# --- .deb ---------------------------------------------------------------------
deb_root="${work}/deb"
bash "${script_dir}/stage_tree.sh" "${bundle_dir}" "${deb_root}" "${repo_root}"
install -d "${deb_root}/DEBIAN"
installed_kb="$(du -sk --exclude=DEBIAN "${deb_root}" | cut -f1)"
cat > "${deb_root}/DEBIAN/control" <<CONTROL
Package: boxhome
Version: ${pkg_version}
Section: utils
Priority: optional
Architecture: amd64
Installed-Size: ${installed_kb}
Depends: libgtk-3-0 | libgtk-3-0t64, libsecret-1-0, xdg-utils
Recommends: gnome-keyring | kwalletmanager, xdg-desktop-portal
Suggests: zenity
Maintainer: Tiago Pujia <https://github.com/Tiago-Pujia>
Homepage: https://github.com/Tiago-Pujia/control-almacen
Description: Inventario del hogar organizado por espacios, cajas y objetos
 BoxHome guarda tu inventario doméstico (lugares, cajas y cosas) en una
 carpeta de tu propio Google Drive, sin servidores ni cuentas nuevas.
CONTROL
dpkg-deb --root-owner-group --build "${deb_root}" \
  "${out_dir}/boxhome_${pkg_version}_amd64.deb"

# --- .rpm (Fedora) --------------------------------------------------------------
rpm_stage="${work}/rpm-stage"
bash "${script_dir}/stage_tree.sh" "${bundle_dir}" "${rpm_stage}" "${repo_root}"
rpmbuild -bb "${script_dir}/rpm/boxhome.spec" \
  --define "_topdir ${work}/rpmbuild" \
  --define "_boxhome_version ${pkg_version}" \
  --define "_boxhome_stage ${rpm_stage}" \
  --target x86_64
find "${work}/rpmbuild/RPMS" -name '*.rpm' -exec cp {} "${out_dir}/" \;

echo "Paquetes generados en ${out_dir}:"
ls -1 "${out_dir}"
