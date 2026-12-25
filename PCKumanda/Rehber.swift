import SwiftUI

/// Cihazlar nasıl bağlanır: ilk açılışta ve ⓘ düğmesinde
struct Rehber: View {
    let tamam: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Cihazlar nasıl bağlanır?").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                adim(1, "Aynı ağ", "Bilgisayardaki pencerede “Wi-Fi’dan bağlanır” yazıyorsa evde aynı Wi-Fi yeter. Dışarıdan bağlanmak ve Android için bütün cihazlar aynı özel ağa (VPN) bağlı olmalı.")
                adim(2, "Kodu gösterin", "Kumanda edilecek cihazda PC Kumanda'yı açın, izinleri işaretleyin, kodu gösterin.")
                adim(3, "Kodu okutun", "Kare kodu bu iPhone'a okutun ya da adresle kodu yazın. Kod 5 dakika geçerlidir ve bir kez kullanılır.")
                Text("Bilgisayar ile Android birbirini kumanda eder. iPhone ikisini de kumanda eder, kendisi kumanda edilemez.")
                Text("Bağlanmıyorsa: iki cihaz aynı Wi-Fi’da ya da aynı özel ağda mı? Bilgisayar uyanık mı?").font(.footnote).foregroundColor(.secondary)
                Button("Anladım", action: tamam).buttonStyle(KartDugme(secili: true))
            }.padding(24).frame(maxWidth: 480).frame(maxWidth: .infinity)
        }.background(Color(.systemGroupedBackground).ignoresSafeArea())
    }

    private func adim(_ no: Int, _ ad: String, _ yazi: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "\(no).circle.fill").font(.title2).foregroundColor(.accentColor).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(ad).font(.headline)
                Text(yazi).foregroundColor(.secondary)
            }
        }
    }
}

struct RehberDugmesi: View {
    @State private var acik = false

    var body: some View {
        Button { acik = true } label: { Image(systemName: "info.circle").font(.title3).frame(width: 44, height: 44).contentShape(Rectangle()) }
            .accessibilityLabel("Cihazlar nasıl bağlanır?")
            .sheet(isPresented: $acik) { Rehber { acik = false } }
    }
}
