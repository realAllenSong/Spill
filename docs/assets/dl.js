/* Download links (a[data-dl]): mainland China (by time zone) gets ModelScope's in-China CDN first, everyone
   else R2 (dl.entropinia.com). A source counts only if its latest.json answers within 5 s and lists the
   macOS disk image (or, before 0.3.0, the zip) with a sha256 on that same host; otherwise the next one, and the GitHub href stays as the last
   resort. The ModelScope copy is kept in step by .github/workflows/modelscope.yml. */
(function () {
  "use strict";
  var tz = "";
  try { tz = Intl.DateTimeFormat().resolvedOptions().timeZone || ""; } catch (e) {}
  var inChina = /^(Asia\/(Shanghai|Chongqing|Chungking|Harbin|Urumqi|Kashgar)|PRC)$/.test(tz);
  var r2 = { json: "https://dl.entropinia.com/spill/latest.json", host: "https://dl.entropinia.com/spill/" };
  var ms = { json: "https://modelscope.cn/models/oulasong/Spill-Releases/resolve/master/latest.json",
             host: "https://modelscope.cn/models/oulasong/Spill-Releases/" };
  var order = inChina ? [ms, r2] : [r2];
  function get(src) {
    var ctl = window.AbortController ? new AbortController() : null;
    var timer = setTimeout(function () { if (ctl) ctl.abort(); }, 5000);
    return fetch(src.json, { cache: "no-store", signal: ctl ? ctl.signal : undefined })
      .then(function (r) { return r.ok ? r.json() : null; })
      .then(function (j) {
        clearTimeout(timer);
        var url = null;
        [/\.dmg$/, /\.zip$/].forEach(function (kind) {
          if (j && j.assets) Object.keys(j.assets).sort().forEach(function (k) {
            var a = j.assets[k];
            if (!url && kind.test(k) && a && a.sha256 && typeof a.url === "string") url = a.url;
          });
        });
        return url && url.indexOf(src.host) === 0 ? url : null;
      })
      .catch(function () { clearTimeout(timer); return null; });
  }
  function first(i) {
    return i >= order.length ? Promise.resolve(null) : get(order[i]).then(function (url) { return url || first(i + 1); });
  }
  var links = document.querySelectorAll("a[data-dl]");
  var found = first(0).then(function (url) {
    if (url) links.forEach(function (a) { a.href = url; });
    return url;
  });
  // Clicked before the file is known: the click waits for it and downloads, it never lands on the releases page
  // unless no mirror answers.
  links.forEach(function (a) {
    a.addEventListener("click", function (e) {
      if (/\.(dmg|zip)$/.test(a.href) || e.metaKey || e.ctrlKey || e.shiftKey) return;
      e.preventDefault();
      a.setAttribute("aria-busy", "true");
      found.then(function (url) { a.removeAttribute("aria-busy"); location.href = url || a.href; });
    });
  });
})();
