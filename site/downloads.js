// Resuelve los enlaces de descarga contra la última release de GitHub.
// Si la API no responde (límite de peticiones, sin releases, etc.), los
// enlaces siguen apuntando a la página /releases/latest.
(function () {
  "use strict";

  var API = "https://api.github.com/repos/Tiago-Pujia/control-almacen/releases/latest";

  var matchers = {
    android: function (n) { return /\.apk$/.test(n); },
    windows: function (n) { return /windows.*\.exe$/.test(n); },
    deb: function (n) { return /\.deb$/.test(n); },
    rpm: function (n) { return /\.rpm$/.test(n); },
    arch: function (n) { return /\.pkg\.tar\.zst$/.test(n); },
    tar: function (n) { return /linux.*\.tar\.gz$/.test(n); }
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
        var test = matchers[link.getAttribute("data-asset")];
        var asset = assets.find(function (a) { return test && test(String(a.name).toLowerCase()); });
        if (!asset) return;
        link.href = asset.browser_download_url;
        var small = link.querySelector("small");
        var size = formatSize(asset.size);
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
