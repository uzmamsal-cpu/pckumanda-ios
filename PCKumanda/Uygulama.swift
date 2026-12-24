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

    func application(_: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken n: Data) { Haberci.ortak.numaraGeldi(n) }
    func application(_: UIApplication, didFailToRegisterForRemoteNotificationsWithError _: Error) { Haberci.ortak.numaraGeldi(nil) }

    static var yatay: Bool { UIApplication.shared.connectedScenes.contains { ($0 as? UIWindowScene)?.interfaceOrientation.isLandscape == true } }

    /// Büyük ekran telefonun tutuluşuna uyar, kendiliğinden yan dönmez
    static func serbest() { yonler = .allButUpsideDown }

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
                    SesSekmesi().tabItem { Label("Ses", systemImage: "speaker.wave.2") }
                    PanoSekmesi().tabItem { Label("Pano", systemImage: "music.note.list") }
                    GucSekmesi().tabItem { Label("Güç", systemImage: "power") }
                }
            } else {
                BagSayfasi { bagla($0, kameradan: true) }
            }
        }
        .onOpenURL { bagla($0) }
        .onReceive(NotificationCenter.default.publisher(for: Baglanti.dustu).receive(on: RunLoop.main)) { _ in bagli = false }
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

    /// Kod uygulamanın kendi kamerasıyla okutulduysa sormadan bağlanır; dışarıdan gelen bağlantı hep sorar
    private func bagla(_ u: URL, kameradan: Bool = false) {
        guard let b = Bag.coz(u) else { return m.bildir("Bu kod PC Kumanda'nın değil") }
        m.yap {
            let yeni = b.adres.host ?? "", eski = Bag.simdiki?.adres.host
            let baska = eski != nil && eski != yeni  // .ts.net adresi herkes alabilir: gelen bir bağlantı telefonu yabancıya çevirmesin
            if baska || !kameradan {
                guard await m.sor(baska ? "BAŞKA bir bilgisayar!" : "Bu bilgisayara bağlanılsın mı?",
                                  baska ? "Şimdiki: \(eski!)\nYeni: \(yeni)\n\nKodu kendi bilgisayarınızın ekranından okutmadıysanız Vazgeç'e basın." : yeni, "Bağlan") else { return }
            }
            try await Bag.bagla(b.adres, b.kod)
            bagli = true
            m.bildir("Bağlandı ✓")
            Haberci.ortak.hazirla()  // bildirimler yeni bağla sürsün
        }
    }
}
