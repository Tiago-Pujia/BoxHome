// Resuelve los enlaces de descarga contra la última release de GitHub.
// Si la API no responde (límite de peticiones, sin releases, etc.), los
// enlaces siguen apuntando a la página /releases/latest.
(function () {
  "use strict";

  var API = "https://api.github.com/repos/Tiago-Pujia/control-almacen/releases/latest";

  // Nombres que genera .github/workflows/release.yml.
  var patterns = {
    "android": /-android\.apk$/,
    "android-arm64": /-android-arm64-v8a\.apk$/,
    "android-armv7": /-android-armeabi-v7a\.apk$/,
    "android-x64": /-android-x86_64\.apk$/,
    "windows-x64": /-windows-x64-setup\.exe$/,
    "windows-arm64": /-windows-arm64-setup\.exe$/,
    "deb-x64": /_amd64\.deb$/,
    "deb-arm64": /_arm64\.deb$/,
    "rpm-x64": /\.x86_64\.rpm$/,
    "rpm-arm64": /\.aarch64\.rpm$/,
    "arch-x64": /-x86_64\.pkg\.tar\.zst$/,
    "arch-arm64": /-aarch64\.pkg\.tar\.zst$/,
    "tar-x64": /-linux-x86_64\.tar\.gz$/,
    "tar-arm64": /-linux-aarch64\.tar\.gz$/
  };

  var status = document.getElementById("release-status");

  function setStatus(html) {
    if (status) status.innerHTML = html;
  }

  function escapeHtml(text) {
    var div = document.createElement("div");
    div.textContent = text;
    return div.innerHTML;
  }

  function formatSize(bytes) {
    if (!bytes) return "";
    return (bytes / (1024 * 1024)).toFixed(1).replace(".", ",") + " MB";
  }

  fetch(API, { headers: { Accept: "application/vnd.github+json" } })
    .then(function (res) {
      if (!res.ok) throw new Error(String(res.status));
      return res.json();
    })
    .then(function (release) {
      var assets = release.assets || [];
      document.querySelectorAll("[data-asset]").forEach(function (link) {
        var pattern = patterns[link.getAttribute("data-asset")];
        var asset = assets.find(function (a) { return pattern && pattern.test(String(a.name).toLowerCase()); });
        if (!asset) return;
        link.href = asset.browser_download_url;
        var size = formatSize(asset.size);
        if (size) link.title = asset.name + " · " + size;
        var small = link.querySelector("small");
        if (small && size) small.textContent = small.textContent + " · " + size;
      });

      var tag = escapeHtml(String(release.tag_name || ""));
      var date = release.published_at
        ? new Date(release.published_at).toLocaleDateString("es-AR", { day: "numeric", month: "long", year: "numeric" })
        : "";
      setStatus(
        '<span class="pill">Última versión ' + tag + "</span> " +
        (date ? "publicada el " + escapeHtml(date) + " · " : "") +
        '<a href="' + escapeHtml(String(release.html_url)) + '">Notas de la versión</a>'
      );
    })
    .catch(function () {
      setStatus(
        'No pudimos consultar la última versión. Encontrala en ' +
        '<a href="https://github.com/Tiago-Pujia/control-almacen/releases">GitHub Releases</a>.'
      );
    });
})();
