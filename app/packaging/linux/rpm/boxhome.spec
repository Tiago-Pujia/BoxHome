# Reempaqueta el bundle ya compilado de BoxHome (no compila desde fuentes).
# Lo invoca `build_packages.sh` con _boxhome_version, _boxhome_stage y _boxhome_arch.
%global debug_package %{nil}
%global __os_install_post %{nil}
%global _build_id_links none

Name:           boxhome
Version:        %{_boxhome_version}
Release:        1
Summary:        Inventario del hogar organizado por espacios, cajas y objetos
License:        GPL-3.0-or-later
URL:            https://github.com/Tiago-Pujia/control-almacen
BuildArch:      %{_boxhome_arch}
AutoReqProv:    no
Requires:       gtk3
Requires:       libsecret
Requires:       xdg-utils
Recommends:     xdg-desktop-portal
Suggests:       zenity

%description
BoxHome guarda tu inventario doméstico (lugares, cajas y cosas) en una carpeta
de tu propio Google Drive, sin servidores ni cuentas nuevas.

%install
mkdir -p %{buildroot}
cp -a %{_boxhome_stage}/. %{buildroot}/

%files
/usr/lib/boxhome
/usr/bin/boxhome
/usr/share/applications/boxhome.desktop
/usr/share/icons/hicolor/64x64/apps/boxhome.png
/usr/share/icons/hicolor/192x192/apps/boxhome.png
/usr/share/icons/hicolor/512x512/apps/boxhome.png
/usr/share/icons/hicolor/scalable/apps/boxhome.svg
/usr/share/licenses/boxhome/LICENSE
