import SwiftUI

/// Zili açık programlardan gelen bildirimlerin geçmişi; bilgisayarda durur
struct BildirimSekmesi: View {
    @EnvironmentObject private var m: Merkez
    @State private var d: Gecmis?
    @State private var engel: String?

    var body: some View {
        Sayfa {
            if let engel { Not(engel) }
            if let d {
                if d.haberler.isEmpty { Not("Henüz bildirim yok. Ekran sekmesinde programın ziline dokunun, kapanınca burada görünür.") }
                ForEach(d.haberler) { h in
                    Kart {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(h.saat).font(.footnote).foregroundColor(.secondary)
                            Text(h.baslik).font(.headline)
                            if !h.yazi.isEmpty { Text(h.yazi) }
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(14)
                    }.accessibilityElement(children: .combine)
                }
            } else if engel == nil, !m.kopuk {
                Bekleme()
            }
        }
        .tazelenir {
            engel = await m.tazele {
                let yeni: Gecmis = try await Baglanti.al("gecmis")
                if yeni != d { d = yeni }
            }
        }
    }
}
