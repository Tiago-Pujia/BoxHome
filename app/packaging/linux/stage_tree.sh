#!/usr/bin/env bash
# Arma el árbol de instalación de BoxHome (FHS) a partir del bundle de
# `flutter build linux --release`. Lo comparten el PKGBUILD de Arch, el .deb y
# el .rpm para que los tres paquetes instalen exactamente los mismos archivos.
#
# Uso: stage_tree.sh <bundle_dir> <dest_root> <repo_root>
set -euo pipefail

bundle_dir="${1:?Falta el directorio del bundle}"
dest_root="${2:?Falta el directorio destino}"
repo_root="${3:?Falta la raíz del repositorio}"

if [ ! -x "${bundle_dir}/boxhome" ]; then
  echo "No se encontró el bundle compilado en ${bundle_dir}" >&2
  exit 1
fi

install -d "${dest_root}/usr/lib/boxhome"
cp -a "${bundle_dir}/." "${dest_root}/usr/lib/boxhome/"

install -d "${dest_root}/usr/bin"
cat > "${dest_root}/usr/bin/boxhome" <<'LAUNCHER'
#!/bin/sh
exec /usr/lib/boxhome/boxhome "$@"
LAUNCHER
chmod 755 "${dest_root}/usr/bin/boxhome"

install -Dm644 "${repo_root}/app/linux/boxhome.desktop" \
  "${dest_root}/usr/share/applications/boxhome.desktop"

icons="${repo_root}/branding/icons"
install -Dm644 "${icons}/favicon-64.png" \
  "${dest_root}/usr/share/icons/hicolor/64x64/apps/boxhome.png"
install -Dm644 "${icons}/app-icon-192.png" \
  "${dest_root}/usr/share/icons/hicolor/192x192/apps/boxhome.png"
install -Dm644 "${icons}/app-icon-512.png" \
  "${dest_root}/usr/share/icons/hicolor/512x512/apps/boxhome.png"
install -Dm644 "${icons}/app-icon.svg" \
  "${dest_root}/usr/share/icons/hicolor/scalable/apps/boxhome.svg"

install -Dm644 "${repo_root}/LICENSE" \
  "${dest_root}/usr/share/licenses/boxhome/LICENSE"
