import SwiftUI
import WebKit

let adres = URL(string: "__SUNUCU__")!  // derlenirken gizli ayardan gelir

@main
struct Uygulama: App {
    var body: some Scene {
        WindowGroup { Ekran() }
    }
}

struct Ekran: View {
    @StateObject private var sayfa = Sayfa()

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()
            Tarayici(gorunum: sayfa.gorunum).ignoresSafeArea().opacity(sayfa.durum == .acik ? 1 : 0)
                .accessibilityHidden(sayfa.durum != .acik)
            switch sayfa.durum {
            case .acik: EmptyView()
            case .aciliyor: ProgressView()
            case .kopuk:
                VStack(spacing: 16) {
                    Text("Bilgisayara ulaşılamıyor").font(.headline)
                    Text("Bilgisayar ve telefondaki Tailscale açık olmalı.").foregroundColor(.secondary).multilineTextAlignment(.center)
                    Button("Yeniden dene") { sayfa.ac() }.buttonStyle(.borderedProminent).controlSize(.large)
                }.padding(32)
            }
        }
    }
}

struct Tarayici: UIViewRepresentable {
    let gorunum: WKWebView
    func makeUIView(context: Context) -> WKWebView { gorunum }
    func updateUIView(_: WKWebView, context: Context) {}
}

final class Sayfa: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    enum Durum { case aciliyor, acik, kopuk }
    @Published var durum = Durum.aciliyor
    let gorunum: WKWebView = {
        let ayar = WKWebViewConfiguration()
        ayar.applicationNameForUserAgent = "PCKumanda/2"  // sayfa uygulamada açıldığını buradan anlar
        return WKWebView(frame: .zero, configuration: ayar)
    }()
    private var yeniden: Timer?

    override init() {
        super.init()
        gorunum.navigationDelegate = self
        for ad in ["bildirim", "uyanik"] { gorunum.configuration.userContentController.add(self, name: ad) }
        Haberci.ortak.hazirla()
        gorunum.uiDelegate = self
        gorunum.isOpaque = false
        gorunum.backgroundColor = .clear
        gorunum.scrollView.contentInsetAdjustmentBehavior = .never  // sayfa çentik payını kendi bırakır
        NotificationCenter.default.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            if self?.durum == .kopuk { self?.ac() }
        }
        ac()
    }

    func ac(sessiz: Bool = false) {
        yeniden?.invalidate()
        if !sessiz { durum = .aciliyor }
        gorunum.load(URLRequest(url: adres, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15))
    }

    private func koptu() {  // Tailscale geç bağlanabilir: düğmeye basmadan da toparlansın
        durum = .kopuk
        yeniden?.invalidate()
        yeniden = Timer.scheduledTimer(withTimeInterval: 5, repeats: false) { [weak self] _ in self?.ac(sessiz: true) }
    }

    // MARK: sayfanın istekleri

    func userContentController(_: WKUserContentController, didReceive m: WKScriptMessage) {
        if m.name == "uyanik" { return UIApplication.shared.isIdleTimerDisabled = m.body as? Bool ?? false }
        Task { @MainActor in
            switch m.body as? String {
            case "ac": if await !Haberci.ortak.ac() { sor("Bildirim izni kapalı\niPhone Ayarlar → Bildirimler → PC Kumanda", vazgec: false) { _ in } }
            case "kapat": Haberci.ortak.kapat()
            default: break
            }
            _ = try? await gorunum.evaluateJavaScript("window.haberDurumu(\(Haberci.ortak.acik)); 0")
        }
    }

    // MARK: gezinme

    func webView(_: WKWebView, decidePolicyFor a: WKNavigationAction) async -> WKNavigationActionPolicy {
        let u = a.request.url
        return u?.scheme == adres.scheme && u?.host == adres.host && u?.port == adres.port ? .allow : .cancel
    }

    func webView(_: WKWebView, decidePolicyFor c: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        if let kod = (c.response as? HTTPURLResponse)?.statusCode, kod >= 400 {  // 502: Tailscale var, program kapalı
            koptu()
            return .cancel
        }
        return .allow
    }

    func webView(_: WKWebView, didFinish _: WKNavigation!) { durum = .acik }

    func webView(_: WKWebView, didFailProvisionalNavigation _: WKNavigation!, withError hata: Error) {
        if (hata as NSError).code != NSURLErrorCancelled { koptu() }
    }

    func webView(_: WKWebView, didFail _: WKNavigation!, withError hata: Error) {
        if (hata as NSError).code != NSURLErrorCancelled { koptu() }
    }

    func webViewWebContentProcessDidTerminate(_: WKWebView) { ac() }  // iOS bellek için sayfayı atmış: boş ekran kalmasın

    // MARK: sayfanın soruları (confirm, prompt, alert): iOS bunları uygulamaya bırakır

    private func sor(_ mesaj: String, yazi: String? = nil, vazgec: Bool, cevap: @escaping (String?) -> Void) {
        var ust = gorunum.window?.rootViewController
        while let u = ust?.presentedViewController, !u.isBeingDismissed { ust = u }
        guard let ust else { return cevap(nil) }
        let satir = mesaj.split(separator: "\n", maxSplits: 1).map(String.init)
        let kutu = UIAlertController(title: satir.first, message: satir.count > 1 ? satir[1] : nil, preferredStyle: .alert)
        if let yazi { kutu.addTextField { $0.text = yazi } }
        if vazgec { kutu.addAction(UIAlertAction(title: "Vazgeç", style: .cancel) { _ in cevap(nil) }) }
        kutu.addAction(UIAlertAction(title: "Tamam", style: .default) { _ in cevap(kutu.textFields?.first?.text ?? "") })
        ust.present(kutu, animated: true)
    }

    func webView(_: WKWebView, runJavaScriptAlertPanelWithMessage m: String, initiatedByFrame _: WKFrameInfo, completionHandler: @escaping () -> Void) {
        sor(m, vazgec: false) { _ in completionHandler() }
    }

    func webView(_: WKWebView, runJavaScriptConfirmPanelWithMessage m: String, initiatedByFrame _: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        sor(m, vazgec: true) { completionHandler($0 != nil) }
    }

    func webView(_: WKWebView, runJavaScriptTextInputPanelWithPrompt m: String, defaultText: String?, initiatedByFrame _: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
        sor(m, yazi: defaultText ?? "", vazgec: true, cevap: completionHandler)
    }
}
