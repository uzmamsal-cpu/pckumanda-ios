"""Sanal iPhone denemesi için uydurma bilgisayar: hiçbir şey açmaz, kapatmaz; gelen istekleri not eder.
/sifirla başa döner, /durum/kopuk|kilitli|yavas bozar, /haberver haber yollar, /androidhaber Android'inkini, /olay ve /son gelenleri, /hiz videoyu söyler."""
import base64
import hashlib
import json
import os
import ssl
import struct
import subprocess
import tempfile
import threading
import time
import deneme_dosya
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

KLASOR = os.path.dirname(os.path.abspath(__file__))
ILK = [dict(pid=p, ad=a, pencere=p * 10 + i, baslik=b, adet=k, donuk=d, gb=g, islemci=p * 4, gpu=p * 10, haber=p == 3) for p, a, b, i, k, d, g in (
    (1, "Google Chrome", "Uzun bir sayfa başlığı, satıra sığmayacak kadar uzun olsun diye", 0, 2, False, 2.3), (1, "Google Chrome", "Sekme 2", 1, 2, False, 2.3),
    (2, "Not Defteri", "teklif.txt", 0, 1, True, 0), (3, "Oyun", "Oyun", 0, 1, False, 1.4))]
KISAYOLLAR = ["Blender", "Google Chrome", "Opera GX Internet Browser", "Ses Değiştirici", "Steam", "TeamSpeak"]
SESLER = {"Efekt": ["Zil.mp3"], "Favoriler": ["Alkış.mp3", "Davul.mp3", "Uzun adlı bir ses dosyası örneği.mp3"]}
duy, kucuk, kayit = [False], set(), [None]
acik, olay, hiz, durum, ses = [dict(u) for u in ILK], [], {"giden": 0, "son": 0, "buyuk": 0, "konus": 0}, {}, {"seviye": 35, "sessiz": False}
kapanis, son = [None], [""]


def kayit_durumu():
    return {"sure": int(time.time() - kayit[0]) if kayit[0] else None, "son": "" if kayit[0] else "Kaydedildi: Videolar → Ekran kayıtları → Ekran.mp4"}


def dosya(ad):
    with open(os.path.join(KLASOR, ad), "rb") as f:
        return f.read()


SIFRELI = "AAECAwQFBgcICQoLNgshjFJOZxQcYaytp01LefPWp7WkPvUNy3HDV5efUIyXV5c516D3B/gWIG/MN2XyWmIrrz8RtmVjxHHkLPGflnHFmmhV2qMsFaLRn5hAhBM51NTaIjjB"  # anahtarı "deneme" olan telefon açabilir


def apple(baslik, yazi, **ek):
    """Apple'ın bildirimi yerine: aynı yük sanal iPhone'a doğrudan verilir"""
    yuk = json.dumps({"aps": {"alert": {"title": baslik, "body": yazi}, "sound": "default", "mutable-content": 1}, **ek})
    return subprocess.run(["xcrun", "simctl", "push", "booted", "com.pckumanda.app", "-"], input=yuk, text=True).returncode


class S(BaseHTTPRequestHandler):
    def yolla(self, kod, govde=b"", tur="application/json; charset=utf-8"):
        if isinstance(govde, str):
            govde, tur = govde.encode(), "text/plain; charset=utf-8"
        elif not isinstance(govde, bytes):
            govde = json.dumps(govde, ensure_ascii=False).encode()
        self.send_response(kod)
        self.send_header("Content-Type", tur)
        self.send_header("Content-Length", str(len(govde)))
        for k, v in self.ek.items():
            self.send_header(k, v)
        self.end_headers()
        self.wfile.write(govde)

    def dosya(self):
        if self.headers.get("X-Anahtar") != "deneme" or self.headers.get("X-Aktar") != "1":
            return self.yolla(401, "Bu telefon bağlı değil")
        c = deneme_dosya.isle(self, self.server.server_port not in (8898, 8901))
        if c is None:
            self.close_connection = True
            return self.connection.shutdown(2)
        self.ek = c[2] if len(c) > 2 else {}
        self.yolla(*c[:2])
        self.ek = {}

    ek = {}
    do_PUT = do_DELETE = dosya

    def do_GET(self):
        if self.path == "/sifirla":
            acik[:], kapanis[0] = [dict(u) for u in ILK], None
            deneme_dosya.hazirla()
            duy[0] = False
            kucuk.clear()
            kayit[0] = None
            olay.clear(), durum.clear(), ses.update(seviye=35, sessiz=False)
            return self.yolla(200, {})
        if self.path.startswith("/durum/"):
            durum.clear()
            durum[self.path[7:]] = True
            return self.yolla(200, {})
        if self.path == "/gelen":  # bilgisayarda Gönder → Telefon denmiş
            deneme_dosya.bekleyen[:] = [deneme_dosya.KOK + "/gelen.txt"]
            return self.yolla(200, {})
        if self.path == "/haberver":
            return self.yolla(200, {"kod": apple("Oyun kapandı", "Saat 02:50")})
        if self.path == "/androidhaber":
            return self.yolla(200, {"kod": apple("WhatsApp", "Android'e yeni bildirim geldi", sifreli=SIFRELI, kaynak="android")})
        if self.path == "/ornek":  # uygulama donduysa nerede beklediği
            return self.yolla(200, {"kod": subprocess.run(["sample", "PCKumanda", "2", "-file", "deneme/ornek.txt"], stdout=subprocess.DEVNULL).returncode})
        if self.path == "/parmak":
            return self.yolla(200, parmak)
        if self.path in ("/olay", "/hiz", "/son"):
            return self.yolla(200, {"/olay": olay, "/hiz": hiz, "/son": son[0]}[self.path])
        uc = self.path.replace("/api/", "")
        if "kopuk" in durum or self.headers.get("X-Aktar") != "1":
            return self.yolla(502)
        if self.headers.get("X-Anahtar") != "deneme":
            return self.yolla(401, "Bu telefon bağlı değil")
        if self.path.startswith("/api/dosya/"):
            return self.dosya()
        if self.server.server_port not in (8898, 8901) and not uc.startswith("yayin/"):  # Android
            cevap = {"durum": {"ad": "Deneme Android", "en": 1080, "boy": 2400, "kilitli": "akilitli" in durum, "ekran": True, "dokunma": True, "yol": True, "akici": True, "bildirim": True, "arayan": "Ayşe" if "ariyor" in durum else None, "caliyor": False},
                     "haber": {"haberler": [dict(no=2, uygulama="WhatsApp", baslik="Ayşe", yazi="Yarın geliyor musunuz?", saat="21:40", cevap=True), dict(no=1, uygulama="Outlook", baslik="Teklif", yazi="", saat="21:05")]},
                     "cihazlar": {"cihazlar": [dict(tur="iphone", ad="iPhone")] + [dict(tur="pc", ad="PC")] * ("ayri" not in durum)}}.get(uc)
            return self.yolla(200 if cevap else 404, cevap or "Yok")
        if uc.startswith("yayin/"):
            return self.yayin()
        if uc.startswith("konus"):
            return self.konus(uc)
        if "kilitli" in durum and uc.startswith("ekran"):
            return self.yolla(409, "Bilgisayar kilitli ya da yönetici izni soruyor")
        if uc.startswith("ekran/"):
            return self.yolla(200, dosya("deneme.jpg"), "image/jpeg")
        if uc.startswith("pencere/"):
            if int(uc.split("/")[1]) in kucuk:
                return self.yolla(404, "Pencere küçültülmüş ya da kapanmış")
            resim = dosya("deneme.jpg")
            return self.yolla(204) if self.headers.get("X-Resim") == hashlib.md5(resim).hexdigest() else self.yolla(200, resim, "image/jpeg")
        if uc.startswith("simge/"):
            return self.yolla(200, dosya("deneme.png"), "image/png")
        ana = dict(ses)
        if "yavas" in durum and uc == "ses":
            time.sleep(3)
        cevap = {"ekran": {"ekranlar": [[1920, 1080], [1920, 1080]]}, "uygulama": {"acik": acik, "kapanan": ["Oyun 22:35"], "kisayollar": KISAYOLLAR, "toplam": {"bellek": 44, "islemci": 18, "gpu": 43}},
                 "ses": {"calan": "Parça · Sanatçı", "ana": ana, "cikislar": [dict(id="a", ad="Hoparlör", secili=True), dict(id="b", ad="Monitör", secili=False)],
                         "uygulamalar": [dict(ad="Google Chrome", seviye=60, sessiz=False, duy=duy[0]), dict(ad="Sistem sesleri", seviye=100, sessiz=True, duy=None)], "duyKapali": []},
                 "pano": {"sesler": None if "panosuz" in durum else SESLER}, 
                 "guc": {"acilis": "1", "bilgisayar": "İşlemci %8 · Bellek %44 · C: 340 GB boş · 5 saattir açık", "kapanis": kapanis[0]},
                 "programlar": {"programlar": ["Excel", "Hesap Makinesi"]}, "kayit": kayit_durumu(), "gecmis": {"haberler": [dict(no=2, baslik="Oyun kapandı", yazi="", saat="Bugün 02:50"), dict(no=1, baslik="Oyun bağlantısı koptu", yazi="Oyun açık ama bağlı değil", saat="24 Ara 21:05")]},
                 "cihazlar": {"cihazlar": [dict(tur="iphone", ad="iPhone")] + [dict(tur="android", ad="Deneme Android")] * ("ayri" not in durum)}}.get(uc)
        self.yolla(200 if cevap else 404, cevap or "Yok")

    def konus(self, uc):
        """Telefonla konuşma: gelen ses paketleri sayılır, dosyaya yazılır ve geri yollanır (yankı)"""
        k = base64.b64encode(hashlib.sha1((self.headers["Sec-WebSocket-Key"] + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").encode()).digest()).decode()
        self.close_connection = True
        self.wfile.write(f"HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: {k}\r\n\r\n".encode())
        olay.append([uc, {}])
        an = 0
        try:
            with open("deneme/konus.bin", "wb") as f:
                while "kopuk" not in durum:
                    if time.time() - an > 3:
                        an, y = time.time(), json.dumps({"alan": ["Kanki"]}).encode()
                        self.wfile.write(bytes([0x81, len(y)]) + y)
                    a, n = self.rfile.read(2)
                    n &= 127
                    n = struct.unpack(">H", self.rfile.read(2))[0] if n == 126 else n
                    m, v = self.rfile.read(4), self.rfile.read(n)
                    v = bytes(x ^ m[i % 4] for i, x in enumerate(v))
                    if a & 15 == 2:
                        hiz["konus"] += 1
                        f.write(struct.pack(">H", n) + v)
                        self.wfile.write(b"\x82" + (bytes([n]) if n < 126 else b"\x7e" + struct.pack(">H", n)) + v)
                    elif a & 15 == 1:
                        olay.append(["konus", {"yazi": v.decode()}])
                    elif a & 15 == 8:
                        break
        except (OSError, ValueError):
            pass

    def yayin(self):
        self.send_response(200)
        self.send_header("Content-Type", "application/octet-stream")
        self.end_headers()
        video, no, bas = dosya("deneme.video"), 0, time.time()
        hiz.update(giden=0, son=0, buyuk=int("/buyuk/" in self.path))
        try:
            while not {"kopuk", "kilitli"} & set(durum):
                i = 0
                while i < len(video):
                    boy = struct.unpack_from(">I", video, i)[0]
                    no += 1
                    hiz["giden"] = no
                    self.wfile.write(struct.pack(">II", boy, no) + video[i + 4:i + 4 + boy])
                    i += 4 + boy
                    time.sleep(max(0, bas + no / 30 - time.time()))  # bulutta kısa uykular uzuyor: saate göre
        except OSError:
            pass

    def do_POST(self):
        metin = self.rfile.read(int(self.headers["Content-Length"])).decode()
        if "kopuk" in durum:
            return self.yolla(502)
        uc, g = self.path.replace("/api/", ""), json.loads(metin)
        if uc == "esle":
            return self.yolla(200, {"anahtar": "deneme"}) if g["kod"].lower() == "dogru" and g["tur"] == "iphone" else self.yolla(403, "Kodun süresi geçmiş")
        if self.headers.get("X-Anahtar") != "deneme":
            return self.yolla(401, "Bu telefon bağlı değil")
        if uc == "yayin":
            hiz["son"] = g["no"]
            return self.yolla(200, {})
        son[0] = f"{self.path} {self.headers.get('X-Aktar')} {metin}"
        olay.append([uc, g])
        cevap = {}
        if uc == "yok":
            return self.yolla(404, "Yok")
        if uc == "haberli":
            for u in acik:
                if u["pid"] == g["pid"]:
                    u["haber"] = g["ac"]
            cevap = {"kalan": sum(u["haber"] for u in acik)}
        if uc == "cihazlar" and g["kes"] != "iphone":
            durum["ayri"] = True
        if uc == "bildirim" and self.server.server_port in (8898, 8901):
            threading.Thread(target=apple, args=("Bildirimler açık", "Uygulama kapalıyken de haber gelir")).start()  # simctl yavaş Mac'te uzun sürüyor, telefon cevabı beklemekten vazgeçiyordu
        if uc == "fare":
            cevap = {} if g["is"] == "yaz" else {"x": 0.5, "y": 0.9, "yazi": "yazi" in durum and g["is"] == "tikla"}
        if uc == "bitir":
            cevap = {"sonuc": "acik" if g["ad"] == "Not Defteri" and not g["zorla"] else "kapandi"}
            if cevap["sonuc"] == "kapandi":
                acik[:] = [u for u in acik if u["pencere"] != g["pencere"]]
        if uc == "kayit":
            kayit[0] = time.time() if "ekran" in g else None
            cevap = kayit_durumu()
        if uc == "kucult":
            kucuk.add(g["pencere"])
        if uc == "duy":
            duy[0] = g["ac"]
        if uc == "ses" and g["ad"] is None:
            ses.update({k: v for k, v in g.items() if k != "ad"})
        if uc == "guc" and g["is"] == "sureli":
            kapanis[0] = "23:59" if g["dakika"] else None
            cevap = {"acilis": "1", "bilgisayar": "", "kapanis": kapanis[0]}
        self.yolla(200, cevap)

    def log_message(self, *a):
        pass


gecici = tempfile.mkdtemp()
subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "30", "-subj", "/CN=deneme", "-keyout", gecici + "/a", "-out", gecici + "/s"], check=True, capture_output=True)
with open(gecici + "/s") as f:
    parmak = base64.urlsafe_b64encode(hashlib.sha256(ssl.PEM_cert_to_DER_cert(f.read())).digest()).rstrip(b"=").decode()


class Android(S):
    protocol_version = "HTTP/1.1"  # Android bağlantıyı açık tutar


tls = ThreadingHTTPServer(("127.0.0.1", 8900), Android)  # Android gibi: sertifikasını kendi yapmış
b = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
b.load_cert_chain(gecici + "/s", gecici + "/a")
tls.socket = b.wrap_socket(tls.socket, server_side=True)
pc = ThreadingHTTPServer(("127.0.0.1", 8901), Android)  # aynı Wi-Fi'daki bilgisayar
pc.socket = b.wrap_socket(pc.socket, server_side=True)
for s in (tls, pc, ThreadingHTTPServer(("127.0.0.1", 8899), S)):
    threading.Thread(target=s.serve_forever, daemon=True).start()
ThreadingHTTPServer(("127.0.0.1", 8898), S).serve_forever()
