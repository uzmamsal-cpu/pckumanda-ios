"""Dosyalar sekmesinin uydurma cihazı: /tmp/pck-dosya klasörünü gösterir, yükleme yarıda kalıp sürebilir."""
import hashlib
import json
import os
import shutil
from urllib.parse import parse_qs, urlparse

KOK = "/tmp/pck-dosya"
bekleyen = []


def ornek(n):  # BirimDenemeleri.ornek ile aynı
    return bytes((i * 31 + (i >> 8)) & 0xFF for i in range(n))


def hazirla():
    shutil.rmtree(KOK, ignore_errors=True)
    os.makedirs(KOK + "/Klasör/alt")
    for ad, veri in (("not.txt", "Deneme notu ğüş".encode()), ("rastgele.bin", ornek(1_500_123)), ("Klasör/alt/ş&+.txt", b"alt"), ("gelen.txt", b"gelen")):
        with open(f"{KOK}/{ad}", "wb") as f:
            f.write(veri)
        os.utime(f"{KOK}/{ad}", (1_700_000_000, 1_700_000_000))
    bekleyen.clear()


def oge(yol, ad=None):
    s = os.stat(yol)
    return {"ad": ad or os.path.basename(yol), "yol": yol, "klasor": os.path.isdir(yol), "boyut": s.st_size, "tarih": int(s.st_mtime)}


def hepsi(kok):
    return [os.path.join(k, d) for k, _, l in os.walk(kok) for d in l]


def isle(s, android):
    """s: BaseHTTPRequestHandler. Döner: (kod, cevap[, başlıklar])"""
    u = urlparse(s.path)
    q = {k: v[0] for k, v in parse_qs(u.query, keep_blank_values=True).items()}
    uc = s.command + " " + u.path[len("/api/dosya/"):]
    boy = int(s.headers.get("Content-Length") or 0)
    if uc == "GET liste":
        if not q["yol"]:
            return 200, {"yol": "", "ad": "Android" if android else "Bilgisayar", "ogeler": [oge(KOK, "Kamera" if android else "Deneme")], "varsayilan": KOK}
        return 200, {"yol": q["yol"], "ad": os.path.basename(q["yol"]), "ogeler": [oge(f"{q['yol']}/{a}") for a in os.listdir(q["yol"]) if not a.endswith(".parca")]}
    if uc in ("GET son", "GET ara"):
        return 200, {"yol": "", "ad": "Son", "ogeler": [oge(y) for y in hepsi(KOK) if q.get("q", "").lower() in y.lower()]}
    if uc == "GET agac":
        return 200, {"dosyalar": [{**oge(y), "goreli": os.path.relpath(y, os.path.dirname(q["yol"]))} for y in hepsi(q["yol"])], "atlanan": 0}
    if uc == "GET bekleyen":
        return 200, {"ogeler": [] if android else [oge(y) for y in bekleyen]}
    if uc == "DELETE bekleyen":
        bekleyen[:] = [y for y in bekleyen if y != q["yol"]]
        return 200, {}
    if uc == "GET indir":
        with open(q["yol"], "rb") as f:
            v = f.read()
        return 200, v, {"X-SHA256": hashlib.sha256(v).hexdigest(), "X-Tarih": str(os.stat(q["yol"]).st_mtime)}
    if uc in ("GET yukle/durum", "PUT yukle"):
        parca, hedef = f"{q['klasor']}/{q['parca']}.parca", f"{q['klasor']}/{q['ad']}"
        var = os.path.getsize(parca) if os.path.exists(parca) else 0
        if uc.startswith("GET"):
            return 200, {"konum": var}
        veri = s.rfile.read(boy)
        if int(q["konum"]) != var:
            return 409, {"konum": var}
        if q["ad"].startswith("kopuk") and not var:  # yarısı gelince hat kopar
            with open(parca, "wb") as f:
                f.write(veri[:len(veri) // 2])
            return None
        with open(parca, "ab") as f:
            f.write(veri)
        with open(parca, "rb") as f:
            ozet = hashlib.sha256(f.read()).hexdigest()
        if ozet != s.headers["X-SHA256"]:
            os.remove(parca)
            return 422, "Dosya bozuk geldi"
        os.rename(parca, hedef)
        return 200, {"ad": q["ad"], "sha256": ozet, "konum": int(q["toplam"]), "zatenVar": False}
    return 404, "Yok"
