import CryptoKit
import SwiftUI

/// Bir pencerenin görüntüsü: arkada kalmış olsa da görünür, küçültülmüşse yoktur
enum PencereResmi {
    /// eski: telefondaki; aynıysa bilgisayar yeniden yollamaz ve nil döner
    static func al(_ pencere: Int, buyuk: Bool = false, eski: Data? = nil) async throws -> Data? {
        var i = try Baglanti.istek("pencere/\(pencere)" + (buyuk ? "/buyuk" : ""))
        if let eski { i.setValue(Insecure.MD5.hash(data: eski).map { String(format: "%02x", $0) }.joined(), forHTTPHeaderField: "X-Resim") }
        let veri = try await Baglanti.gonder(i)
        return veri.isEmpty ? nil : veri
    }
}

struct PencereOnizleme: View {
    let u: Uygulamalar.Acik, one: () -> Void, kucult: () -> Void
    @EnvironmentObject private var m: Merkez
    @Environment(\.dismiss) private var kapat
    @State private var veri: Data?
    @State private var resim: UIImage?
    @State private var engel: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                if let engel { Not(engel) }
                if let resim {
                    Image(uiImage: resim).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous)).accessibilityLabel(u.ad + " önizlemesi")
                } else if engel == nil {
                    Bekleme()
                }
                Spacer(minLength: 0)
                HStack(spacing: 10) {
                    Button("Küçült") { kucult(); kapat() }.buttonStyle(KartDugme())
                    Button("Öne getir") { one(); kapat() }.buttonStyle(KartDugme(secili: true))
                }
            }
            .padding(16).background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle(u.baslik).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Kapat") { kapat() } } }
        }
        .tazelenir(aralik: 1.5) {
            engel = await m.tazele {
                guard let yeni = try await PencereResmi.al(u.pencere, buyuk: true, eski: veri) else { return }
                (veri, resim) = (yeni, UIImage(data: yeni))
            }
        }
    }
}
