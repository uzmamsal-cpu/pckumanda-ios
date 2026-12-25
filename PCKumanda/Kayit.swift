import SwiftUI

struct KayitDurumu: Decodable, Equatable { let sure: Int?, son: String }

/// Bilgisayar kendi ekranını sesiyle kendi diskine kaydeder; telefon kopsa da sürer
struct KayitDugmesi: View {
    let ekran: Int, buyuk: Bool, haber: (String) -> Void
    @EnvironmentObject private var m: Merkez
    @State private var d: KayitDurumu?

    private var sure: Int? { d?.sure }

    var body: some View {
        Button {
            m.yap {
                let basla = sure == nil
                let yeni: KayitDurumu = try await Baglanti.al("kayit", (basla ? ["ekran": ekran] : [:]) as [String: Any])
                koy(yeni)
                if basla { haber("Ekran kaydediliyor") }
            }
        } label: {
            VStack(spacing: 0) {
                Image(systemName: sure == nil ? "record.circle" : "stop.circle.fill").font(buyuk ? .system(size: 18, weight: .semibold) : .body)
                if let sure { Text(String(format: "%d:%02d", sure / 60, sure % 60)).font(.system(size: 10).monospacedDigit()) }
            }
            .foregroundColor(sure != nil ? .red : buyuk ? .white : .accentColor)
            .frame(width: buyuk ? 48 : 40, height: buyuk ? 48 : 44)
            .background { if buyuk { Circle().fill(Color.black.opacity(0.55)).overlay(Circle().stroke(Color.white.opacity(0.25))) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(sure == nil ? "Ekranı kaydet" : "Kaydı bitir")
        .tazelenir(aralik: sure == nil ? 5 : 1) { if let yeni: KayitDurumu = try? await Baglanti.al("kayit") { koy(yeni) } }
    }

    private func koy(_ yeni: KayitDurumu) {
        if sure != nil, yeni.sure == nil { haber(yeni.son) }
        if yeni != d { d = yeni }
    }
}
