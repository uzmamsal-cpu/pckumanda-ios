"""Sanal iPhone denemesi: gerçek sayfanın kullandığı tarayıcı işlerini sınayan küçük sayfa. /kapat → 502, /ac → yeniden açık."""
from http.server import BaseHTTPRequestHandler, HTTPServer

SAYFA = """<!doctype html><meta charset=utf-8><meta name=viewport content="width=device-width,viewport-fit=cover"><title>Deneme</title>
<style>body{font:20px -apple-system;padding:calc(20px + env(safe-area-inset-top)) 20px}button{display:block;font:inherit;padding:14px;margin:12px 0}</style>
<h1>Deneme sayfası</h1>
<button onclick="yaz('soru:' + confirm('Kapansın mı?\\nİş kaybolabilir.'))">Sor</button>
<button onclick="yaz('ad:' + prompt('Düzenin adı', 'Oyun'))">Ad</button>
<button onclick="paylas()">Paylaş</button>
<button onclick="location='https://example.com/'">Dışarı</button>
<p id=c>boş</p><p id=y></p>
<script>
const yaz = m => c.textContent = m;
localStorage.kac = +(localStorage.kac || 0) + 1;
y.textContent = "açılış:" + localStorage.kac;
const tuval = Object.assign(document.createElement("canvas"), {width: 200, height: 100});
tuval.getContext("2d").fillRect(0, 0, 200, 100);
function paylas() { tuval.toBlob(async r => {
  const d = new File([r], "ekran.jpg", {type: "image/jpeg"});
  if (!navigator.canShare?.({files: [d]})) return yaz("paylaşma yok");
  yaz("paylaşılıyor");
  try { await navigator.share({files: [d]}); yaz("paylaşıldı"); } catch (e) { yaz("paylaşma:" + e.name); }
}, "image/jpeg"); }
</script>"""
acik, son = True, ""


class S(BaseHTTPRequestHandler):
    def do_GET(self):
        global acik
        if self.path in ("/kapat", "/ac"):
            acik = self.path == "/ac"
        govde = (son if self.path == "/son" else SAYFA).encode()
        self.send_response(200 if acik or self.path == "/kapat" else 502)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(govde)))
        self.end_headers()
        self.wfile.write(govde)

    def do_POST(self):
        global son
        son = f"{self.path} {self.headers.get('X-Aktar')} {self.rfile.read(int(self.headers['Content-Length'])).decode()}"
        self.send_response(404 if self.path == "/api/yok" else 200)
        self.send_header("Content-Length", "0")
        self.end_headers()


HTTPServer(("127.0.0.1", 8898), S).serve_forever()
