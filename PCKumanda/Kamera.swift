import AVFoundation
import SwiftUI

/// Öteki cihazın ekranındaki kare kodu okur
struct Kamera: UIViewRepresentable {
    let okundu: (URL) -> Void

    func makeUIView(context _: Context) -> Gorunum { Gorunum(okundu) }
    func updateUIView(_: Gorunum, context _: Context) {}
    static func dismantleUIView(_ g: Gorunum, coordinator _: ()) { g.dur() }

    final class Gorunum: UIView, AVCaptureMetadataOutputObjectsDelegate {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        private let oturum = AVCaptureSession(), okundu: (URL) -> Void
        private static let kuyruk = DispatchQueue(label: "kamera")
        private var son = (yazi: "", an: Date.distantPast)

        init(_ okundu: @escaping (URL) -> Void) {
            self.okundu = okundu
            super.init(frame: .zero)
            guard let kamera = AVCaptureDevice.default(for: .video), let giris = try? AVCaptureDeviceInput(device: kamera), oturum.canAddInput(giris) else { return }
            oturum.addInput(giris)
            let cikis = AVCaptureMetadataOutput()
            guard oturum.canAddOutput(cikis) else { return }
            oturum.addOutput(cikis)
            cikis.setMetadataObjectsDelegate(self, queue: .main)
            cikis.metadataObjectTypes = [.qr]
            if let katman = layer as? AVCaptureVideoPreviewLayer {
                katman.session = oturum
                katman.videoGravity = .resizeAspectFill
            }
            Self.kuyruk.async { [oturum] in oturum.startRunning() }
        }

        @available(*, unavailable) required init?(coder _: NSCoder) { fatalError("kullanılmaz") }

        func dur() { Self.kuyruk.async { [oturum] in oturum.stopRunning() } }

        func metadataOutput(_: AVCaptureMetadataOutput, didOutput nesneler: [AVMetadataObject], from _: AVCaptureConnection) {
            guard let yazi = (nesneler.first as? AVMetadataMachineReadableCodeObject)?.stringValue, let u = URL(string: yazi),
                  yazi != son.yazi || Date().timeIntervalSince(son.an) > 5 else { return }  // aynı kod saniyede 30 kez okunur
            son = (yazi, Date())
            okundu(u)
        }
    }
}
