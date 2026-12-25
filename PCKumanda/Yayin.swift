import AVFoundation
import Network
import SwiftUI

enum Akis {
    /// H.264 (Annex B) birimleri: başlangıç kodları arasında kalanlar
    static func birimler(_ d: [UInt8]) -> [Range<Int>] {
        var bulunan: [Range<Int>] = [], bas = -1, i = 0
        while i + 2 < d.count {
            if d[i + 2] > 1 {
                i += 3
            } else if d[i] == 0, d[i + 1] == 0, d[i + 2] == 1 {
                if bas >= 0 {
                    let son = d[i - 1] == 0 ? i - 1 : i
                    if son > bas { bulunan.append(bas..<son) }
                }
                bas = i + 3
                i += 3
            } else {
                i += 1
            }
        }
        if bas >= 0, bas < d.count { bulunan.append(bas..<d.count) }
        return bulunan
    }

    /// Tamamlanan kareler: [uzunluk 4][kare no 4][video]. Yarım kalan kısım `kalan`da bekler.
    static func kareler(_ kalan: inout Data) -> [(no: UInt32, veri: [UInt8])] {
        var cikan: [(no: UInt32, veri: [UInt8])] = []
        var i = kalan.startIndex
        func sayi(_ y: Int) -> UInt32 {
            var s: UInt32 = 0
            for b in kalan[y..<(y + 4)] { s = s << 8 | UInt32(b) }
            return s
        }
        while kalan.endIndex - i >= 8 {
            let boy = Int(sayi(i))
            guard kalan.endIndex - i - 8 >= boy else { break }
            cikan.append((no: sayi(i + 4), veri: [UInt8](kalan[(i + 8)..<(i + 8 + boy)])))
            i += 8 + boy
        }
        if i > kalan.startIndex { kalan = Data(kalan[i...]) }
        return cikan
    }
}

/// Bir ekranın canlı videosu: bilgisayardan alır, donanım çözücüye verir, koparsa yeniden bağlanır.
final class Yayin: NSObject, URLSessionDataDelegate {
    let uc: String, tur: Tur
    private let katman: AVSampleBufferDisplayLayer
    private let kuyruk = DispatchQueue(label: "yayin", qos: .userInteractive)  // aşağıdaki değişkenlere yalnız burada dokunulur
    private var oturum: URLSession!
    private var saat: DispatchSourceTimer?
    private var gorev: URLSessionDataTask?
    private let ag = NWPathMonitor()
    private var agAdi: String?
    private var kalan = Data()
    private var bicim: CMVideoFormatDescription?
    private var kimlik = ""
    private var gosterilen: UInt32 = 0, bildirilen: UInt32 = 0
    private var haberYolda = false, bitti = false, ara = 1.0

    init(_ uc: String, _ tur: Tur, _ katman: AVSampleBufferDisplayLayer) {
        self.uc = uc
        self.tur = tur
        self.katman = katman
        super.init()
        let sira = OperationQueue()
        sira.underlyingQueue = kuyruk
        sira.maxConcurrentOperationCount = 1
        let ayar = URLSessionConfiguration.ephemeral
        ayar.timeoutIntervalForRequest = 5  // kare ya da "yaşıyorum" hiç durmaz; susmuşsa bağlantı ölmüştür
        oturum = URLSession(configuration: ayar, delegate: self, delegateQueue: sira)
        let s = DispatchSource.makeTimerSource(queue: kuyruk)
        s.schedule(deadline: .now() + 0.1, repeating: 0.1)
        s.setEventHandler { [weak self] in self?.haberVer() }
        s.resume()
        saat = s
        ag.pathUpdateHandler = { [weak self] yol in self?.agDegisti(yol.availableInterfaces.map { $0.name }.joined()) }
        ag.start(queue: kuyruk)
        kuyruk.async { self.baglan() }
    }

    func dur() {
        kuyruk.async { [self] in
            bitti = true
            saat?.cancel()
            ag.cancel()
            oturum.invalidateAndCancel()
        }
    }

    private func baglan() {
        guard !bitti else { return }
        kimlik = (0..<8).map { _ in String(format: "%02x", Int.random(in: 0...255)) }.joined()
        kalan = Data()
        bicim = nil
        gosterilen = 0
        bildirilen = 0
        haberYolda = false
        katman.flush()
        guard let istek = try? Baglanti.istek("yayin/\(uc)/\(kimlik)", nil, Bag.al(tur)) else { return }
        gorev = oturum.dataTask(with: istek)
        gorev?.resume()
    }

    private func agDegisti(_ yeni: String) {  // Wi-Fi ↔ mobil: bilgisayar hız sınırını bağlanırken seçer
        defer { agAdi = yeni }
        guard let agAdi, agAdi != yeni else { return }
        kuyruk.asyncAfter(deadline: .now() + 3) { [weak self] in self?.gorev?.cancel() }
    }

    private func haberVer() {  // bilgisayar hızı buna göre ayarlar: telefon yetişemezse kare atlar
        guard !haberYolda, gosterilen > bildirilen, var istek = try? Baglanti.istek("yayin", ["id": kimlik, "no": Int(gosterilen)], Bag.al(tur)) else { return }
        istek.timeoutInterval = 3
        haberYolda = true
        bildirilen = gosterilen
        let bu = kimlik
        Baglanti.oturum.dataTask(with: istek) { [weak self] _, _, hata in
            guard let self else { return }
            self.kuyruk.async {
                guard self.kimlik == bu else { return }
                self.haberYolda = false
                if hata != nil { self.bildirilen = 0 }  // ulaşmadı: yeniden söylenir
            }
        }.resume()
    }

    func urlSession(_: URLSession, task _: URLSessionTask, willPerformHTTPRedirection _: HTTPURLResponse, newRequest _: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }

    func urlSession(_: URLSession, task _: URLSessionTask, didReceive soru: URLAuthenticationChallenge, completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        Kimlik.denetle(soru, completionHandler)
    }

    func urlSession(_: URLSession, dataTask _: URLSessionDataTask, didReceive cevap: URLResponse, completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        let kod = (cevap as? HTTPURLResponse)?.statusCode
        ara = kod == 401 || kod == 403 ? 20 : 1  // bu telefon artık bağlı değil: bilgisayarı yormasın
        completionHandler(kod == 200 ? .allow : .cancel)
    }

    func urlSession(_: URLSession, dataTask gorev: URLSessionDataTask, didReceive veri: Data) {
        kalan.append(veri)
        for k in Akis.kareler(&kalan) {
            if k.veri.isEmpty {  // Android'in ekranı kıpırdamıyor; "hâlâ bakıyorum" denmezse yayını bitirir
                bildirilen = 0
                continue
            }
            guard goster(k.veri) else {  // çözücü bozuldu: yeni ana kareyle baştan
                gorev.cancel()
                return
            }
            gosterilen = k.no
        }
    }

    func urlSession(_: URLSession, task _: URLSessionTask, didCompleteWithError _: Error?) {
        guard !bitti else { return }
        kuyruk.asyncAfter(deadline: .now() + ara) { [weak self] in self?.baglan() }
    }

    private func goster(_ kare: [UInt8]) -> Bool {
        var govde = Data(capacity: kare.count + 16)
        var sps: [UInt8] = [], pps: [UInt8] = [], ana = false
        for b in Akis.birimler(kare) {
            let tur = kare[b.lowerBound] & 31
            if tur == 7 {
                sps = Array(kare[b])
            } else if tur == 8 {
                pps = Array(kare[b])
            } else if tur == 1 || tur == 5 {
                ana = ana || tur == 5
                withUnsafeBytes(of: UInt32(b.count).bigEndian) { govde.append(contentsOf: $0) }
                govde.append(contentsOf: kare[b])
            }
        }
        if !sps.isEmpty, !pps.isEmpty {
            var yeni: CMVideoFormatDescription?
            sps.withUnsafeBufferPointer { s in
                pps.withUnsafeBufferPointer { p in
                    let yerler = [s.baseAddress!, p.baseAddress!], boylar = [s.count, p.count]
                    CMVideoFormatDescriptionCreateFromH264ParameterSets(allocator: kCFAllocatorDefault, parameterSetCount: 2, parameterSetPointers: yerler,
                                                                        parameterSetSizes: boylar, nalUnitHeaderLength: 4, formatDescriptionOut: &yeni)
                }
            }
            bicim = yeni
        }
        guard let bicim else { return false }
        guard !govde.isEmpty else { return true }
        var boy = govde.count
        var blok: CMBlockBuffer?
        guard CMBlockBufferCreateWithMemoryBlock(allocator: kCFAllocatorDefault, memoryBlock: nil, blockLength: boy, blockAllocator: kCFAllocatorDefault,
                                                 customBlockSource: nil, offsetToData: 0, dataLength: boy, flags: kCMBlockBufferAssureMemoryNowFlag,
                                                 blockBufferOut: &blok) == noErr, let blok else { return false }
        let kopya = govde.withUnsafeBytes { CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: blok, offsetIntoDestination: 0, dataLength: $0.count) }
        var ornek: CMSampleBuffer?
        guard kopya == noErr,
              CMSampleBufferCreateReady(allocator: kCFAllocatorDefault, dataBuffer: blok, formatDescription: bicim, sampleCount: 1, sampleTimingEntryCount: 0,
                                        sampleTimingArray: nil, sampleSizeEntryCount: 1, sampleSizeArray: &boy, sampleBufferOut: &ornek) == noErr,
              let ornek else { return false }
        if let ekler = CMSampleBufferGetSampleAttachmentsArray(ornek, createIfNecessary: true), CFArrayGetCount(ekler) > 0 {
            let ek = unsafeBitCast(CFArrayGetValueAtIndex(ekler, 0), to: CFMutableDictionary.self)
            func koy(_ anahtar: CFString) {
                CFDictionarySetValue(ek, Unmanaged.passUnretained(anahtar).toOpaque(), Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
            }
            koy(kCMSampleAttachmentKey_DisplayImmediately)  // bekletme: gelen kare hemen ekrana
            if !ana { koy(kCMSampleAttachmentKey_NotSync) }
        }
        katman.enqueue(ornek)
        return katman.status != .failed
    }
}

final class CanliGorunum: UIView {
    override class var layerClass: AnyClass { AVSampleBufferDisplayLayer.self }
    private var yayin: Yayin?

    /// nil: durur, son görüntü ekranda kalır
    func ayarla(_ uc: String?, _ tur: Tur = .bilgisayar) {
        guard uc != yayin?.uc, let katman = layer as? AVSampleBufferDisplayLayer else { return }
        yayin?.dur()
        katman.preventsDisplaySleepDuringVideoPlayback = false
        yayin = uc.map { Yayin($0, tur, katman) }
    }

    deinit { yayin?.dur() }
}

/// Canlı ekran: iki parmakla yakınlaşır. Kipe göre parmak ya görüntüyü kaydırır ya bilgisayarın faresi olur.
struct YakinCanli: UIViewRepresentable {
    let ekran: Int, etkin: Bool, oran: CGFloat
    var buyuk = false, kip = Kip.bak
    @Binding var klavye: Bool
    var hata: (String) -> Void = { _ in }, dokunuldu: () -> Void = {}

    func makeUIView(context _: Context) -> Kaydirma { Kaydirma() }

    func updateUIView(_ k: Kaydirma, context _: Context) {
        k.oran = oran
        k.dokunuldu = dokunuldu
        k.fare.hata = hata
        k.klavyeDegisti = { klavye = $0 }
        k.ayarla(ekran, etkin, buyuk, kip)
        k.klavyeAyarla(klavye)
    }

    static func dismantleUIView(_ k: Kaydirma, coordinator _: ()) { k.canli.ayarla(nil) }

    final class Kaydirma: UIScrollView, UIScrollViewDelegate, UIKeyInput {
        let canli = CanliGorunum(), fare = Fare()
        var dokunuldu: () -> Void = {}
        var klavyeDegisti: (Bool) -> Void = { _ in }
        private var klavye = false, sonImlec: CGPoint?
        private var ekran = 0, etkin = false, buyuk = false, kip: Kip?
        private var sonBoy = CGSize.zero, sonDokunus = (an: Date.distantPast, yer: CGPoint.zero)
        private var basildi: CGPoint?, surukluyor = false
        private var cift: UITapGestureRecognizer!, kumanda: [UIGestureRecognizer] = [], teker: UIPanGestureRecognizer!
        var oran: CGFloat = 16 / 9 {
            didSet {
                guard oran != oldValue else { return }
                sonBoy = .zero
                setNeedsLayout()
            }
        }

        init() {
            super.init(frame: .zero)
            delegate = self
            maximumZoomScale = 6
            showsVerticalScrollIndicator = false
            showsHorizontalScrollIndicator = false
            contentInsetAdjustmentBehavior = .never
            clipsToBounds = true
            addSubview(canli)
            canli.isAccessibilityElement = true
            canli.accessibilityTraits = .button
            cift = UITapGestureRecognizer(target: self, action: #selector(ciftDokunus))
            cift.numberOfTapsRequired = 2
            let tek = UITapGestureRecognizer(target: self, action: #selector(tekDokunus))
            tek.require(toFail: cift)
            let iki = UITapGestureRecognizer(target: self, action: #selector(ikiParmak))
            iki.numberOfTouchesRequired = 2
            let uzun = UILongPressGestureRecognizer(target: self, action: #selector(uzunBasis))
            uzun.minimumPressDuration = 0.4
            let parmak = UIPanGestureRecognizer(target: self, action: #selector(parmakla))
            parmak.maximumNumberOfTouches = 1
            teker = UIPanGestureRecognizer(target: self, action: #selector(tekerle))
            teker.minimumNumberOfTouches = 2
            teker.maximumNumberOfTouches = 2
            kumanda = [iki, uzun, parmak]
            let hepsi: [UIGestureRecognizer] = [cift, tek, teker] + kumanda
            hepsi.forEach(addGestureRecognizer)
            fare.imlec = { [weak self] in self?.izle($0) }
            fare.yaziYeri = { [weak self] in self?.klavyeDegisti(true) }
        }

        @available(*, unavailable) required init?(coder _: NSCoder) { fatalError("kullanılmaz") }

        func ayarla(_ ekran: Int, _ etkin: Bool, _ buyuk: Bool, _ kip: Kip) {
            let yeni = kip != self.kip || ekran != self.ekran
            (self.ekran, self.etkin, self.buyuk, self.kip) = (ekran, etkin, buyuk, kip)
            yayinSec()
            guard yeni else { return }
            cift.isEnabled = kip == .bak
            for g in kumanda { g.isEnabled = kip != .bak }
            teker.isEnabled = kip == .fare
            panGestureRecognizer.isEnabled = kip != .fare  // farede görüntü imleci kendisi izler
            panGestureRecognizer.minimumNumberOfTouches = kip == .bak ? 1 : 2
            canli.accessibilityLabel = "\(ekran + 1). ekran" + (kip == .bak && !buyuk ? ", büyütmek için dokun" : "")
            if kip == .fare { fare.yolla("kay", ekran, .zero) }  // imleç öteki ekrandaysa buraya gelir
        }

        private func yayinSec() {  // yakından bakılınca küçük yayının yazıları okunmaz
            canli.ayarla(etkin ? "\(ekran)" + (buyuk || zoomScale > 1.2 ? "/buyuk" : "") : nil)
        }

        // MARK: klavye. Harfler yazıldıkça gider; hiçbir yerde saklanmaz.

        override var canBecomeFirstResponder: Bool { true }
        var hasText: Bool { true }  // silme tuşu hep çalışsın: bilgisayardaki yazıyı telefon bilmez
        var autocorrectionType = UITextAutocorrectionType.no, autocapitalizationType = UITextAutocapitalizationType.none, spellCheckingType = UITextSpellCheckingType.no
        var smartQuotesType = UITextSmartQuotesType.no, smartDashesType = UITextSmartDashesType.no

        func insertText(_ yazi: String) { fare.yolla("yaz", ekran, metin: yazi) }
        func deleteBackward() { fare.yolla("yaz", ekran, metin: "\u{8}") }

        private lazy var klavyeUstu: UIToolbar = {
            let c = UIToolbar(frame: CGRect(x: 0, y: 0, width: 320, height: 44))
            let kapat = UIBarButtonItem(primaryAction: UIAction(image: UIImage(systemName: "keyboard.chevron.compact.down")) { [weak self] _ in self?.klavyeDegisti(false) })
            kapat.accessibilityLabel = "Klavyeyi kapat"
            c.items = [.flexibleSpace(), kapat]
            c.sizeToFit()
            return c
        }()

        override var inputAccessoryView: UIView? { klavyeUstu }

        func klavyeAyarla(_ acik: Bool) {
            guard acik != klavye else { return }
            klavye = acik
            DispatchQueue.main.async { [self] in  // SwiftUI çizerken odak değiştirilmez
                if klavye { if !becomeFirstResponder() { klavyeDegisti(false) } } else { _ = resignFirstResponder() }
            }
        }

        override func resignFirstResponder() -> Bool {
            let oldu = super.resignFirstResponder()
            if oldu, klavye { DispatchQueue.main.async { [self] in klavyeDegisti(false) } }  // sistem kapattı
            return oldu
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            var goster = false
            if bounds.size != sonBoy, bounds.width > 0, bounds.height > 0 {  // ilk yerleşim, telefon döndü ya da klavye açılıp kapandı
                let onceki = sonBoy.width == bounds.width ? canli.frame.width : 0
                sonBoy = bounds.size
                zoomScale = 1
                let en = min(bounds.width, bounds.height * oran)
                canli.bounds = CGRect(x: 0, y: 0, width: en, height: en / oran)
                contentSize = canli.bounds.size
                if onceki > en + 1 {  // klavye yer açtı: yazılar küçülmesin
                    zoomScale = min(onceki / en, maximumZoomScale)
                    goster = true
                }
                yayinSec()
            }
            canli.center = CGPoint(x: max(contentSize.width, bounds.width) / 2, y: max(contentSize.height, bounds.height) / 2)
            if goster, let sonImlec { imleciGoster(sonImlec) }
        }

        func viewForZooming(in _: UIScrollView) -> UIView? { canli }
        func scrollViewDidEndZooming(_: UIScrollView, with _: UIView?, atScale _: CGFloat) { yayinSec() }

        @objc private func ciftDokunus(_ d: UITapGestureRecognizer) {
            if zoomScale > 1 { return setZoomScale(1, animated: true) }
            let p = d.location(in: canli), en = bounds.width / 2.5, boy = bounds.height / 2.5
            zoom(to: CGRect(x: p.x - en / 2, y: p.y - boy / 2, width: en, height: boy), animated: true)
        }

        // MARK: kumanda

        /// Parmağın ekrandaki yeri (0–1); görüntünün dışındaysa nil
        private func yer(_ g: UIGestureRecognizer, kenarda: Bool = false) -> CGPoint? {
            let p = g.location(in: canli), b = canli.bounds
            guard b.width > 0, kenarda || b.contains(p) else { return nil }
            return CGPoint(x: min(max(p.x / b.width, 0), 1), y: min(max(p.y / b.height, 0), 1))
        }

        private func tikla(_ g: UIGestureRecognizer, _ tus: String) {
            if kip == .fare { return fare.yolla("tikla", ekran, tus: tus) }
            guard var p = yer(g) else { return }
            let parmak = g.location(in: self)
            // ikinci dokunuş biraz kaysa da Windows çift tıklama saysın
            if Date().timeIntervalSince(sonDokunus.an) < 0.45, let q = sonDokunusYeri, hypot(parmak.x - sonDokunus.yer.x, parmak.y - sonDokunus.yer.y) < 30 { p = q }
            sonDokunus = (Date(), parmak)
            sonDokunusYeri = p
            fare.yolla("tikla", ekran, p, tus: tus)
        }

        private var sonDokunusYeri: CGPoint?

        @objc private func tekDokunus(_ d: UITapGestureRecognizer) {
            if kip == .bak { dokunuldu() } else { tikla(d, "sol") }
        }

        @objc private func ikiParmak(_ d: UITapGestureRecognizer) { tikla(d, "sag") }

        /// Basılı tut: kımıldamadan bırakınca sağ tık, kaydırınca sürükleme
        @objc private func uzunBasis(_ g: UILongPressGestureRecognizer) {
            let p = g.location(in: canli)
            switch g.state {
            case .began:
                guard yer(g) != nil else { return }
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                (basildi, surukluyor) = (p, false)
            case .changed:
                guard let b = basildi else { return }
                if !surukluyor {
                    guard hypot(p.x - b.x, p.y - b.y) * zoomScale > 8 else { return }
                    surukluyor = true
                    fare.yolla("bas", ekran, kip == .fare ? nil : CGPoint(x: b.x / canli.bounds.width, y: b.y / canli.bounds.height))
                }
                if kip == .fare {
                    fare.yolla("kay", ekran, CGPoint(x: (p.x - b.x) / canli.bounds.width, y: (p.y - b.y) / canli.bounds.height))
                    basildi = p
                } else if let q = yer(g, kenarda: true) {
                    fare.yolla("git", ekran, q)
                }
            default:
                guard basildi != nil else { return }
                basildi = nil
                if surukluyor { fare.yolla("birak", ekran) } else if g.state == .ended { tikla(g, "sag") }
            }
        }

        /// Tek parmak: farede imleci götürür, dokunmatikte altındaki sayfayı kaydırır
        @objc private func parmakla(_ g: UIPanGestureRecognizer) {
            if kip == .dokun {
                if g.state == .began, let p = yer(g, kenarda: true) { fare.yolla("git", ekran, p) }
                return tekerle(g)
            }
            let t = g.translation(in: canli)
            g.setTranslation(.zero, in: canli)
            fare.yolla("kay", ekran, CGPoint(x: t.x / canli.bounds.width, y: t.y / canli.bounds.height))
        }

        @objc private func tekerle(_ g: UIPanGestureRecognizer) {
            guard g.state == .began || g.state == .changed else { return }
            let t = g.translation(in: self)
            g.setTranslation(.zero, in: self)
            if t.y != 0 { fare.yolla("teker", ekran, CGPoint(x: 0, y: t.y / 25)) }
        }

        private func izle(_ p: CGPoint) {  // yakınken imleç görüntüden çıkmasın
            sonImlec = p
            if kip == .fare, zoomScale > 1 { imleciGoster(p) }
        }

        private func imleciGoster(_ p: CGPoint) {
            let c = CGPoint(x: canli.frame.minX + p.x * canli.frame.width, y: canli.frame.minY + p.y * canli.frame.height)
            scrollRectToVisible(CGRect(x: c.x - 40, y: c.y - 40, width: 80, height: 80).intersection(canli.frame), animated: false)
        }
    }
}
