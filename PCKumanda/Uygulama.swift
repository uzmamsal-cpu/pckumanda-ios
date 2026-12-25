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
        Arama.ortak.hazirla()
        Haberci.ortak.hazirla()
        _ = Aktarim.shared  // arka planda süren aktarımlara yeniden bağlan
        try? FileManager.default.removeItem(at: FileManager.default.temporaryDirectory.appendingPathComponent("Bakilan"))  // son bakılan belge kalmasın
        return true
    }

    /// Uygulama kapalıyken aktarım bitti: iOS uyandırır, sonuç işlenir
    func application(_: UIApplication, handleEventsForBackgroundURLSession _: String, completionHandler: @escaping () -> Void) {
        Aktarim.shared.arkaPlanBitti = completionHandler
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

/// Ekran kendiliğinden kapanmasın diyenler; biri vazgeçince ötekininki bozulmaz
enum EkranAcik {
    private static var isteyen: Set<String> = []
    static func ayarla(_ kim: String, _ acik: Bool) {
        if acik { isteyen.insert(kim) } else { isteyen.remove(kim) }
        if UIApplication.shared.isIdleTimerDisabled == isteyen.isEmpty { UIApplication.shared.isIdleTimerDisabled = !isteyen.isEmpty }
    }
}

struct Ana: View {
    @EnvironmentObject private var m: Merkez
    @Environment(\.scenePhase) private var evre
    @AppStorage("cihaz") private var secili = Tur.bilgisayar
    @AppStorage("rehberGoruldu") private var rehberGoruldu = false
    @State private var bagli = Set(Tur.allCases.filter { Bag.al($0) != nil })
    @State private var ekle = false
    @State private var liste = false
    @State private var baglaniyor = false

    private var acik: Tur? { bagli.contains(secili) ? secili : bagli.first }

    var body: some View {
        Group {
            if !rehberGoruldu {
                Rehber { rehberGoruldu = true }
            } else if let acik {
                VStack(spacing: 0) {
                    ustCubuk(acik).overlay(alignment: .leading) { RehberDugmesi().padding(.leading, 12) }
                        .overlay(alignment: .trailing) { if bagli.contains(.bilgisayar) { KonusmaDugmesi().padding(.trailing, 12) } }
                    KonusmaSeridi()
                    if acik == .android {
                        AndroidSayfasi()
                    } else {
                        TabView {
                            EkranSekmesi().tabItem { Label("Ekran", systemImage: "display") }
                            BildirimSekmesi().tabItem { Label("Bildirimler", systemImage: "bell") }
                            SesVePano().tabItem { Label("Ses", systemImage: "speaker.wave.2") }
                            Gezgin(cihaz: .bilgisayar).tabItem { Label("Dosyalar", systemImage: "folder") }
                            GucSekmesi().tabItem { Label("Güç", systemImage: "power") }
                        }
                    }
                }
            } else {
                bagSayfasi
            }
        }
        .background(AktarimUyarisi())
        .sheet(isPresented: $ekle) { bagSayfasi.sorular().environmentObject(m) }
        .sheet(isPresented: $liste) { BagliCihazlar(bagli: $bagli).environmentObject(m) }
        .onOpenURL { u in
            if u.isFileURL { Task { if let y = await Aktarim.shared.acildi(u) { m.bildir(y) } }; return }  // paylaş menüsünden gelen dosya
            guard let d = Davet(u) else { return m.bildir("Bu kod PC Kumanda'nın değil") }
            let ustte = ekle || liste
            (ekle, liste) = (false, false)
            Task {
                if ustte { try? await Task.sleep(nanoseconds: 800_000_000) }  // açık sayfa kapanmadan soru gösterilemez
                bagla(d)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: Baglanti.dustu).receive(on: RunLoop.main)) { n in
            guard let t = n.object as? Tur, bagli.remove(t) != nil else { return }
            if t == .bilgisayar { Konusma.ortak.kapat() }
            m.bildir(t.ad + " bu iPhone'un bağlantısını kesmiş")
        }
        .task(id: evre) { if evre == .active { await Yer.sec(.bilgisayar); await Kesme.bekleyenleriYolla(); await Aktarim.shared.bilgisayardanGelenleriAl() } }
        .onChange(of: acik) { _ in m.cihazDegisti() }
        .sorular(!ekle && !liste)
    }

    private var bagSayfasi: some View {
        BagSayfasi(baglan: { bagla($0, elden: $1) }, yanlisKod: { m.bildir("Adres ya da kod PC Kumanda'nın değil") })
    }

    private func ustCubuk(_ acik: Tur) -> some View {
        Menu {
            Picker("Cihaz", selection: $secili) { ForEach(Tur.allCases.filter(bagli.contains)) { Label($0.ad, systemImage: $0.simge).tag($0) } }
            Button { ekle = true } label: { Label("Cihaz ekle", systemImage: "plus") }
            Button { liste = true } label: { Label("Bağlı cihazlar", systemImage: "link") }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: acik.simge)
                Text(acik.ad)
                Image(systemName: "chevron.down").font(.caption.weight(.bold))
            }.font(.headline).foregroundColor(.primary).padding(.horizontal, 16).frame(minHeight: 44).contentShape(Rectangle())
        }
        .accessibilityLabel("Cihaz: " + acik.ad).frame(maxWidth: .infinity).background(Color(.systemGroupedBackground).ignoresSafeArea(edges: .top))
    }

    /// Kod uygulamanın içinde okutulduysa ya da yazıldıysa sormadan bağlanır; dışarıdan gelen bağlantı hep sorar
    private func bagla(_ d: Davet, elden: Bool = false) {
        guard !baglaniyor else { return }  // kamera aynı kodu durmadan okur
        baglaniyor = true
        m.yap {
            defer { baglaniyor = false }
            let yeni = d.adres.host ?? "", eski = Bag.al(d.tur)?.adres.host
            let baska = eski != nil && eski != yeni  // .ts.net adresi herkes alabilir: gelen bir bağlantı telefonu yabancıya çevirmesin
            if baska || !elden {
                guard await m.sor(baska ? "BAŞKA bir \(d.tur == .android ? "Android" : "bilgisayar")!" : d.tur.yonelme + " bağlanılsın mı?",
                                  baska ? "Şimdiki: \(eski!)\nYeni: \(yeni)\n\nKodu kendi cihazınızın ekranından almadıysanız Vazgeç'e basın." : yeni, "Bağlan") else { return }
            }
            try await d.bagla()
            bagli.insert(d.tur)
            secili = d.tur
            ekle = false
            m.bildir("Bağlandı ✓")
            if d.tur == .android { try await Haberci.ortak.ac(.android) } else { Haberci.ortak.hazirla() }  // bildirimler yeni bağla sürsün
        }
    }
}

/// Sorular ve kısa yazılar: açılan her sayfa kendi üstünde gösterir
private struct Sorular: ViewModifier {
    @EnvironmentObject private var m: Merkez
    let etkin: Bool

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let y = m.yazi {
                    Text(y).multilineTextAlignment(.center).foregroundColor(Color(.systemBackground))
                        .padding(.horizontal, 18).padding(.vertical, 12).background(Color(.label).opacity(0.92), in: RoundedRectangle(cornerRadius: 18))
                        .padding(.horizontal, 20).padding(.bottom, 70).allowsHitTesting(false).transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.85), value: m.yazi)
            .alert(m.soru?.baslik ?? "", isPresented: Binding(get: { etkin && m.soru != nil }, set: { _ in }), presenting: m.soru) { s in
                Button("Vazgeç", role: .cancel) { m.cevapla(false) }
                Button(s.dugme, role: .destructive) { m.cevapla(true) }
            } message: { s in Text(s.mesaj) }
    }
}

extension View {
    func sorular(_ etkin: Bool = true) -> some View { modifier(Sorular(etkin: etkin)) }
}
