import SwiftUI

/// Altta en çok beş simge sığar: ses panosu Ses sekmesinin içinde
struct SesVePano: View {
    @State private var pano = false

    var body: some View {
        VStack(spacing: 0) {
            Picker("Bölüm", selection: $pano) {
                Text("Ses").tag(false)
                Text("Pano").tag(true)
            }.pickerStyle(.segmented).frame(maxWidth: 640).padding(.horizontal, 16).padding(.vertical, 6)
            if pano { PanoSekmesi() } else { SesSekmesi() }
        }.background(Color(.systemGroupedBackground).ignoresSafeArea())
    }
}

struct PanoSekmesi: View {
    private let program = "Ses Değiştirici"
    @EnvironmentObject private var m: Merkez
    @State private var d: Pano?
    @State private var engel: String?
    @AppStorage("panoSekme") private var secili = ""

    var body: some View {
        Sayfa {
            if let engel { Not(engel) }
            if let sesler = d?.sesler {
                pano(sesler)
            } else if d != nil {
                Not(program + " kapalı.")
                Button("Aç") { m.yap { try await Baglanti.iste("ac", ["ad": program]); m.bildir(program + " açılıyor") } }.buttonStyle(KartDugme(renk: .accentColor))
            } else if engel == nil {
                Bekleme()
            }
        }
        .tazelenir {
            engel = await m.tazele {
                let yeni: Pano = try await Baglanti.al("pano")
                if yeni != d { d = yeni }
            }
        }
    }

    @ViewBuilder private func pano(_ sesler: [String: [String]]) -> some View {
        let dolu = sesler.filter { !$0.value.isEmpty }.keys.sorted { $0 == "Favoriler" || $1 != "Favoriler" && $0 < $1 }
        let sekme = dolu.contains(secili) ? secili : dolu.first ?? ""
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(dolu, id: \.self) { a in
                    Button(a) { secili = a }.buttonStyle(KartDugme(secili: a == sekme)).fixedSize().accessibilityAddTraits(a == sekme ? .isSelected : [])
                }
            }
        }
        Button { m.yap { try await Baglanti.iste("pano", ["is": "sus"]) } } label: { Label("Sus", systemImage: "stop.fill") }.buttonStyle(KartDugme(renk: .red))
        Not("Görüşmeye çalar. Tekrar basınca susar.")
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
            ForEach(sesler[sekme] ?? [], id: \.self) { dosya in
                Button((dosya as NSString).deletingPathExtension) { m.yap { try await Baglanti.iste("pano", ["is": "cal", "sekme": sekme, "dosya": dosya]) } }
            }
        }.buttonStyle(KartDugme())
    }
}
