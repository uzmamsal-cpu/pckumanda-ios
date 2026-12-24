import SwiftUI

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
    @State private var bagli = Bag.simdiki != nil

    var body: some View {
        Group {
            if bagli {
                TabView {
                    EkranSekmesi().tabItem { Label("Ekran", systemImage: "display") }
                    UygulamaSekmesi().tabItem { Label("Uygulama", systemImage: "square.grid.2x2") }
                    SesSekmesi().tabItem { Label("Ses", systemImage: "speaker.wave.2") }
                    PanoSekmesi().tabItem { Label("Pano", systemImage: "music.note.list") }
                    GucSekmesi().tabItem { Label("Güç", systemImage: "power") }
                }
            } else {
                VStack(spacing: 14) {
                    Image(systemName: "qrcode.viewfinder").font(.system(size: 64)).foregroundColor(.accentColor).accessibilityHidden(true)
                    Text("Telefonu bağla").font(.title2.bold())
                    Text("Bilgisayarda “Telefon bağla”yı açın, çıkan kareyi iPhone'un kamerasıyla okutun.")
                        .multilineTextAlignment(.center).foregroundColor(.secondary)
                }.padding(32).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onOpenURL { u in
            guard let b = Bag.coz(u) else { return m.bildir("Bu bağlantı geçerli değil") }
            m.yap {
                let yeni = b.adres.host ?? "", eski = Bag.simdiki?.adres.host
                let baska = eski != nil && eski != yeni  // .ts.net adresi herkes alabilir: gelen bir bağlantı telefonu yabancıya çevirmesin
                guard await m.sor(baska ? "BAŞKA bir bilgisayar!" : "Bu bilgisayara bağlanılsın mı?",
                                  baska ? "Şimdiki: \(eski!)\nYeni: \(yeni)\n\nKodu kendi bilgisayarınızın ekranından okutmadıysanız Vazgeç'e basın." : yeni, "Bağlan") else { return }
                try await Bag.bagla(b.adres, b.kod)
                bagli = true
                m.bildir("Bağlandı ✓")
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
        .alert(m.soru?.baslik ?? "", isPresented: Binding(get: { m.soru != nil }, set: { _ in }), presenting: m.soru) { s in
            Button("Vazgeç", role: .cancel) { m.cevapla(false) }
            Button(s.dugme, role: .destructive) { m.cevapla(true) }
        } message: { s in Text(s.mesaj) }
    }
}
