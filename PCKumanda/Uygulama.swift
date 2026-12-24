import SwiftUI

let adres = URL(string: "__SUNUCU__")!  // derlenirken gizli ayardan gelir

@main
struct Uygulama: App {
    @UIApplicationDelegateAdaptor(Temsilci.self) private var temsilci
    @StateObject private var merkez = Merkez()

    var body: some Scene {
        WindowGroup { Ana().environmentObject(merkez) }
    }
}

final class Temsilci: NSObject, UIApplicationDelegate {
    private static var yonler = UIInterfaceOrientationMask.portrait

    func application(_: UIApplication, didFinishLaunchingWithOptions _: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        Haberci.ortak.hazirla()
        return true
    }

    func application(_: UIApplication, supportedInterfaceOrientationsFor _: UIWindow?) -> UIInterfaceOrientationMask { Self.yonler }

    /// Telefonun döndürme kilidi açıkken de çalışır
    static func cevir(_ y: UIInterfaceOrientationMask) {
        yonler = y
        for case let sahne as UIWindowScene in UIApplication.shared.connectedScenes {
            var d = sahne.keyWindow?.rootViewController
            while let g = d {
                g.setNeedsUpdateOfSupportedInterfaceOrientations()
                d = g.presentedViewController
            }
            sahne.requestGeometryUpdate(.iOS(interfaceOrientations: y))
        }
    }
}

struct Ana: View {
    @EnvironmentObject private var m: Merkez

    var body: some View {
        TabView {
            EkranSekmesi().tabItem { Label("Ekran", systemImage: "display") }
            UygulamaSekmesi().tabItem { Label("Uygulama", systemImage: "square.grid.2x2") }
            SesSekmesi().tabItem { Label("Ses", systemImage: "speaker.wave.2") }
            PanoSekmesi().tabItem { Label("Pano", systemImage: "music.note.list") }
            GucSekmesi().tabItem { Label("Güç", systemImage: "power") }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if m.kopuk {
                Text("Bilgisayara ulaşılamıyor").font(.subheadline.weight(.semibold)).foregroundColor(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 10).background(Color.red, in: RoundedRectangle(cornerRadius: 12)).padding(.horizontal, 16)
            }
        }
        .overlay(alignment: .bottom) {
            if let y = m.yazi {
                Text(y).multilineTextAlignment(.center).foregroundColor(Color(.systemBackground))
                    .padding(.horizontal, 18).padding(.vertical, 12).background(Color(.label).opacity(0.92), in: RoundedRectangle(cornerRadius: 18))
                    .padding(.horizontal, 20).padding(.bottom, 70).allowsHitTesting(false).transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: m.yazi)
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: m.kopuk)
        .alert(m.soru?.baslik ?? "", isPresented: Binding(get: { m.soru != nil }, set: { _ in }), presenting: m.soru) { s in
            Button("Vazgeç", role: .cancel) { m.cevapla(false) }
            Button(s.dugme, role: .destructive) { m.cevapla(true) }
        } message: { s in Text(s.mesaj) }
    }
}
