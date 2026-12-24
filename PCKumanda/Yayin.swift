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
    let uc: String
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

    init(_ uc: String, _ katman: AVSampleBufferDisplayLayer) {
        self.uc = uc
        self.katman = katman
        super.init()
        let sira = OperationQueue()
        sira.underlyingQueue = kuyruk
        sira.maxConcurrentOperationCount = 1
        let ayar = URLSessionConfiguration.ephemeral
        ayar.timeoutIntervalForRequest = 5  // kare hiç durmaz; susmuşsa bağlantı ölmüştür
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
        katman.flush()
        guard let istek = try? Baglanti.istek("yayin/\(uc)/\(kimlik)") else { return }
        gorev = oturum.dataTask(with: istek)
        gorev?.resume()
    }

    private func agDegisti(_ yeni: String) {  // Wi-Fi ↔ mobil: bilgisayar hız sınırını bağlanırken seçer
        defer { agAdi = yeni }
        guard let agAdi, agAdi != yeni else { return }
        kuyruk.asyncAfter(deadline: .now() + 3) { [weak self] in self?.gorev?.cancel() }
    }

    private func haberVer() {  // bilgisayar hızı buna göre ayarlar: telefon yetişemezse kare atlar
        guard !haberYolda, gosterilen > bildirilen, var istek = try? Baglanti.istek("yayin", ["id": kimlik, "no": Int(gosterilen)]) else { return }
        istek.timeoutInterval = 3
        haberYolda = true
        bildirilen = gosterilen
        Baglanti.oturum.dataTask(with: istek) { [weak self] _, _, _ in
            guard let self else { return }
            self.kuyruk.async { self.haberYolda = false }
        }.resume()
    }

    func urlSession(_: URLSession, task _: URLSessionTask, willPerformHTTPRedirection _: HTTPURLResponse, newRequest _: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }

    func urlSession(_: URLSession, dataTask _: URLSessionDataTask, didReceive cevap: URLResponse, completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        let kod = (cevap as? HTTPURLResponse)?.statusCode
        ara = kod == 401 || kod == 403 ? 20 : 1  // bu telefon artık bağlı değil: bilgisayarı yormasın
        completionHandler(kod == 200 ? .allow : .cancel)
    }

    func urlSession(_: URLSession, dataTask gorev: URLSessionDataTask, didReceive veri: Data) {
        kalan.append(veri)
        for k in Akis.kareler(&kalan) {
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
    func ayarla(_ uc: String?) {
        guard uc != yayin?.uc, let katman = layer as? AVSampleBufferDisplayLayer else { return }
        yayin?.dur()
        katman.preventsDisplaySleepDuringVideoPlayback = false
        yayin = uc.map { Yayin($0, katman) }
    }

    deinit { yayin?.dur() }
}

struct Canli: UIViewRepresentable {
    let uc: String?

    func makeUIView(context _: Context) -> CanliGorunum {
        let g = CanliGorunum()
        g.isUserInteractionEnabled = false  // dokunuş altındaki düğmeye gitsin
        return g
    }

    func updateUIView(_ g: CanliGorunum, context _: Context) { g.ayarla(uc) }
    static func dismantleUIView(_ g: CanliGorunum, coordinator _: ()) { g.ayarla(nil) }
}

/// Parmakla yakınlaşan canlı ekran; çift dokunuş yakınlaştırır, geri alır
struct YakinCanli: UIViewRepresentable {
    let uc: String?, oran: CGFloat

    func makeUIView(context _: Context) -> Kaydirma { Kaydirma() }

    func updateUIView(_ k: Kaydirma, context _: Context) {
        k.oran = oran
        k.canli.ayarla(uc)
    }

    static func dismantleUIView(_ k: Kaydirma, coordinator _: ()) { k.canli.ayarla(nil) }

    final class Kaydirma: UIScrollView, UIScrollViewDelegate {
        let canli = CanliGorunum()
        private var sonBoy = CGSize.zero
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
            addSubview(canli)
            let cift = UITapGestureRecognizer(target: self, action: #selector(ciftDokunus))
            cift.numberOfTapsRequired = 2
            addGestureRecognizer(cift)
        }

        @available(*, unavailable) required init?(coder _: NSCoder) { fatalError("kullanılmaz") }

        override func layoutSubviews() {
            super.layoutSubviews()
            if bounds.size != sonBoy, bounds.width > 0, bounds.height > 0 {  // ilk yerleşim ya da telefon döndü
                sonBoy = bounds.size
                zoomScale = 1
                let en = min(bounds.width, bounds.height * oran)
                canli.bounds = CGRect(x: 0, y: 0, width: en, height: en / oran)
                contentSize = canli.bounds.size
            }
            canli.center = CGPoint(x: max(contentSize.width, bounds.width) / 2, y: max(contentSize.height, bounds.height) / 2)
        }

        func viewForZooming(in _: UIScrollView) -> UIView? { canli }

        @objc private func ciftDokunus(_ d: UITapGestureRecognizer) {
            if zoomScale > 1 { return setZoomScale(1, animated: true) }
            let p = d.location(in: canli), en = bounds.width / 2.5, boy = bounds.height / 2.5
            zoom(to: CGRect(x: p.x - en / 2, y: p.y - boy / 2, width: en, height: boy), animated: true)
        }
    }
}
