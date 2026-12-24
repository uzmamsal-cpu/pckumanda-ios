import SwiftUI

// Sekmelerin ortak parçaları

struct Sayfa<Icerik: View>: View {
    @EnvironmentObject var m: Merkez
    var tur = Tur.bilgisayar
    @ViewBuilder let icerik: Icerik

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) { icerik }
                .frame(maxWidth: 640).padding(.horizontal, 16).padding(.vertical, 12).frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .top, spacing: 0) {  // kayan içerik saatin altında okunmaz hale gelmesin
            ZStack {
                if m.kopuk {
                    Text(tur.yonelme + " ulaşılamıyor").font(.subheadline.weight(.semibold)).foregroundColor(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 10).background(Color.red, in: RoundedRectangle(cornerRadius: 12)).padding(.horizontal, 16).padding(.bottom, 8)
                }
            }.frame(maxWidth: .infinity, minHeight: 1).background(.bar)
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: m.kopuk)
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
    }
}

struct Baslik: View {
    let yazi: String
    init(_ y: String) { yazi = y }

    var body: some View {
        Text(yazi).font(.subheadline.weight(.semibold)).foregroundColor(.secondary).padding(.leading, 4).padding(.top, 10).accessibilityAddTraits(.isHeader)
    }
}

struct Not: View {
    let yazi: String
    init(_ y: String) { yazi = y }

    var body: some View { Text(yazi).font(.subheadline).foregroundColor(.secondary).padding(.horizontal, 4) }
}

struct Kart<Icerik: View>: View {
    @ViewBuilder let icerik: Icerik

    var body: some View {
        VStack(spacing: 0) { icerik }.frame(maxWidth: .infinity)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct Bekleme: View {
    var body: some View { ProgressView().frame(maxWidth: .infinity).padding(40) }
}

struct KartDugme: ButtonStyle {
    var renk = Color.primary
    var hiza = Alignment.center
    var secili = false

    func makeBody(configuration c: Configuration) -> some View { Govde(c: c, b: self) }

    private struct Govde: View {
        @Environment(\.isEnabled) var etkin
        let c: ButtonStyleConfiguration, b: KartDugme

        var body: some View {
            c.label.foregroundColor(b.secili ? .white : b.renk).opacity(etkin ? 1 : 0.35)
                .padding(.horizontal, 12).padding(.vertical, 8).frame(maxWidth: .infinity, minHeight: 52, alignment: b.hiza)
                .background(b.secili ? Color.accentColor : Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .contentShape(Rectangle())
                .scaleEffect(c.isPressed ? 0.97 : 1).opacity(c.isPressed ? 0.6 : 1).animation(.easeOut(duration: 0.12), value: c.isPressed)
        }
    }
}

/// Görünen sekme kendini tazeler; uygulama arkadayken durur
struct Tazeleme: ViewModifier {
    @Environment(\.scenePhase) var evre
    let etkin: Bool, aralik: Double, is_: @MainActor () async -> Void

    func body(content: Content) -> some View {
        content.task(id: etkin && evre == .active) {
            guard etkin, evre == .active else { return }
            while !Task.isCancelled {
                await is_()
                try? await Task.sleep(nanoseconds: UInt64(aralik * 1e9))
            }
        }
    }
}

extension View {
    func tazelenir(_ etkin: Bool = true, aralik: Double = 4, _ is_: @escaping @MainActor () async -> Void) -> some View {
        modifier(Tazeleme(etkin: etkin, aralik: aralik, is_: is_))
    }
}
