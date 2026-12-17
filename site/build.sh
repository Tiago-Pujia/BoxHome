#!/usr/bin/env bash
# Arma el sitio de GitHub Pages en <out_dir> copiando las páginas de site/ y
# los recursos que ya viven en el repo (logos, íconos, capturas y fuentes),
# para no duplicar binarios.
#
# Uso: bash site/build.sh <out_dir>
# Vista previa local: bash site/build.sh /tmp/boxhome-site && python3 -m http.server -d /tmp/boxhome-site
set -euo pipefail

out="${1:?Falta el directorio de salida}"
site_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="$(cd "${site_dir}/.." && pwd)"

rm -rf "${out}"
mkdir -p "${out}/assets/img" "${out}/assets/fonts"

cp "${site_dir}"/*.html "${site_dir}"/*.css "${site_dir}"/*.js "${out}/"
touch "${out}/.nojekyll"

cp "${repo}/branding/logo/boxhome-logo-horizontal-light.svg" \
   "${repo}/branding/logo/boxhome-logo-horizontal-dark.svg" \
   "${repo}/branding/logo/boxhome-isotipo.svg" \
   "${repo}/branding/icons/favicon-64.png" \
   "${repo}/branding/icons/app-icon-192.png" \
   "${out}/assets/img/"
cp "${repo}/docs/imgs/app_almacenes.png" \
   "${repo}/docs/imgs/app_caja_detalle.png" \
   "${out}/assets/img/"
cp "${repo}/app/assets/fonts/FiraSans-Regular.ttf" \
   "${repo}/app/assets/fonts/FiraSans-SemiBold.ttf" \
   "${repo}/app/assets/fonts/FiraSans-Bold.ttf" \
   "${repo}/app/assets/fonts/DejaVuSansMono-Bold.ttf" \
   "${out}/assets/fonts/"
cp "${repo}/LICENSE" "${out}/LICENSE.txt"

echo "Sitio armado en ${out}"
