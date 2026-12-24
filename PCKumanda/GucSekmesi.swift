import SwiftUI

struct GucSekmesi: View {
    @EnvironmentObject private var m: Merkez
    @State private var d: Guc?
    @State private var engel: String?

    var body: some View {
        Sayfa {
            if let engel { Not(engel) }
            islem("lock", "Kilitle", "kilitle", nil, "Kilitlendi")
            islem("moon", "Ekranları karart", "karart", nil, "Ekranlar karartılıyor")
            islem("arrow.clockwise", "Yeniden başlat", "yeniden", ("Bilgisayar yeniden başlasın mı?", "Kaydedilmemiş oyun ya da iş kaybolabilir."), "Yeniden başlatılıyor")
            islem("powersleep", "Uyut", "uyut", ("Bilgisayar uyusun mu?", "Telefondan geri açılamaz."), "Uyutuluyor")
            islem("power", "Kapat", "kapat", ("Bilgisayar kapansın mı?", "Kaydedilmemiş oyun ya da iş kaybolabilir. Telefondan geri açılamaz."), "Kapatılıyor", renk: .red)
            Baslik("Süreli kapat")
            if let k = d?.kapanis {
                Button("Kapanış \(k) · Vazgeç") { sureli(0) }.buttonStyle(KartDugme(renk: .red))
            } else {
                HStack(spacing: 10) {
                    sureDugmesi(30, "30 dk")
                    sureDugmesi(60, "1 saat")
                    sureDugmesi(120, "2 saat")
                }.buttonStyle(KartDugme())
            }
            Not("Uyuyan ya da kapalı bilgisayar telefondan açılamaz.")
            if let b = d?.bilgisayar { Not(b).padding(.top, 6) }
        }
        .tazelenir { await tazele() }
    }

    private func tazele() async {
        engel = await m.tazele { d = try await Baglanti.al("guc") }
    }

    private func sureli(_ dakika: Int) {
        m.yap { d = try await Baglanti.al("guc", ["is": "sureli", "dakika": dakika]) }
    }

    private func sureDugmesi(_ dakika: Int, _ ad: String) -> some View {
        Button(ad) {
            m.yap {
                guard await m.sor(ad + " sonra kapansın mı?", "Kaydedilmemiş oyun ya da iş kaybolabilir.", "Kur") else { return }
                sureli(dakika)
            }
        }
    }

    private func islem(_ simge: String, _ ad: String, _ is_: String, _ soru: (String, String)?, _ haber: String, renk: Color = .primary) -> some View {
        Button {
            m.yap {
                if let soru { guard await m.sor(soru.0, soru.1, ad) else { return } }
                let once: Guc = try await Baglanti.al("guc")
                try await Baglanti.iste("guc", ["is": is_])
                m.bildir(haber)
                if soru != nil { await izle(is_, once.acilis) }
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: simge).frame(width: 28)
                Text(ad)
            }
        }.buttonStyle(KartDugme(renk: renk, hiza: .leading)).accessibilityLabel(ad)
    }

    /// Yeniden başlatmada önce bağlantı kopar, sonra başka açılış numarasıyla geri gelir
    private func izle(_ is_: String, _ acilis: String) async {
        let bas = Date()
        var adim = bas
        while Date().timeIntervalSince(bas) < 300 {
            let c: Guc? = try? await Baglanti.al("guc")
            if let c, c.acilis != acilis { return m.bildir("Bilgisayar geri geldi ✓") }
            if Date().timeIntervalSince(adim) > 30 { return }  // telefon arada uyumuş
            adim = Date()
            if c != nil, Date().timeIntervalSince(bas) > 60 { return m.bildir("Hâlâ açık: bir program durdurmuş olabilir. Ekran'a bakın.") }
            if c == nil, is_ != "yeniden" { return }
            try? await Task.sleep(nanoseconds: 4_000_000_000)
        }
    }
}
