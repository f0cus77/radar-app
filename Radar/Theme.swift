import SwiftUI

/// Radar – světlý deník příležitostí. Bílý papír s plynoucími linkami (rodina Eternity), karty jako squircly,
/// jeden sytý modrý akcent jen na tom, co „sedí“, černý squircle jako výběr.
enum Theme {
    static let bg = Color(red: 0.961, green: 0.961, blue: 0.949)        // #F5F5F2
    static let card = Color.white
    static let ink = Color(red: 0.067, green: 0.067, blue: 0.078)        // #111114
    static let muted = Color(red: 0.361, green: 0.361, blue: 0.4)        // #5C5C66 (6,4 : 1 na bílé)
    static let accent = Color(red: 0.2, green: 0.333, blue: 1.0)         // #3355FF
    static let onAccent = Color.white
    static let fill = Color.black.opacity(0.045)
    static let line = Color.black.opacity(0.07)
    static let warn = Color(red: 0.659, green: 0.353, blue: 0.0)         // #A85A00
    static let cardRadius: CGFloat = 26
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font { .system(size: size, weight: weight, design: .monospaced) }
    static func display(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font { .system(size: size, weight: weight, design: .rounded) }
    static let spring = Animation.spring(response: 0.35, dampingFraction: 0.82)

    /// Velké zaoblené nadpisy v navigaci (SF Pro Rounded).
    static func styleNavigationBar() {
        func rounded(_ size: CGFloat, _ weight: UIFont.Weight) -> UIFont {
            let base = UIFont.systemFont(ofSize: size, weight: weight)
            return base.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: size) } ?? base
        }
        let ink = UIColor(red: 0.067, green: 0.067, blue: 0.078, alpha: 1)
        UINavigationBar.appearance().largeTitleTextAttributes = [.font: rounded(36, .heavy), .foregroundColor: ink]
        UINavigationBar.appearance().titleTextAttributes = [.font: rounded(17, .bold), .foregroundColor: ink]
    }
}

enum Haptics {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func medium() { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
}

extension View {
    /// Liquid Glass na iOS 26+, jinak běžná systémová tlačítka.
    @ViewBuilder func glassButton(prominent: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            if prominent { self.buttonStyle(.glassProminent) } else { self.buttonStyle(.glass) }
        } else {
            if prominent { self.buttonStyle(.borderedProminent) } else { self.buttonStyle(.bordered) }
        }
    }

    /// Bílá karta tvaru squircle s měkkým dvouvrstvým stínem.
    func card(_ radius: CGFloat = Theme.cardRadius, padding: CGFloat = 18) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Theme.card)
                    .shadow(color: .black.opacity(0.04), radius: 1, y: 1)
                    .shadow(color: .black.opacity(0.06), radius: 18, y: 8)
            }
            .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: radius, style: .continuous))
    }

    /// Nativní sklo v daném tvaru (iOS 26), jinak materiál.
    @ViewBuilder func glassSurface<S: Shape>(_ shape: S, interactive: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
        } else {
            self.background(.ultraThinMaterial, in: shape)
                .overlay { shape.stroke(Theme.line) }
        }
    }

    /// Postupné naskočení při prvním zobrazení (index = pořadí v seznamu).
    func appear(_ index: Int) -> some View { modifier(Appear(index: index)) }
}

private struct Appear: ViewModifier {
    let index: Int
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduce

    func body(content: Content) -> some View {
        content
            .opacity(shown || reduce ? 1 : 0)
            .offset(y: shown || reduce ? 0 : 14)
            .scaleEffect(shown || reduce ? 1 : 0.98)
            .onAppear {
                guard !shown else { return }
                withAnimation(.spring(response: 0.45, dampingFraction: 0.85).delay(Double(min(index, 8)) * 0.045)) { shown = true }
            }
    }
}

/// Pozadí z rodiny Eternity: tenké vlnité linky, které pomalu plynou doleva. Na bílé jen náznak.
struct FlowBackground: View {
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduce)) { timeline in
            let t = reduce ? 0 : timeline.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                let gap: CGFloat = 26
                let rows = Int(size.height / gap) + 2
                let shift = CGFloat(t.truncatingRemainder(dividingBy: 40) / 40) * 400
                for r in 0..<rows {
                    let y0 = CGFloat(r) * gap
                    let amp = 7 + 6 * sin(Double(r) * 0.7)
                    let phase = Double(r) * 0.55
                    var path = Path()
                    var x: CGFloat = -8
                    var first = true
                    while x <= size.width + 8 {
                        let a = (Double(x + shift) / 200) * .pi + phase
                        let p = CGPoint(x: x, y: y0 + amp * sin(a) + 3 * sin(a * 0.5 + phase))
                        if first { path.move(to: p); first = false } else { path.addLine(to: p) }
                        x += 8
                    }
                    ctx.stroke(path, with: .color(.black.opacity(0.045)), lineWidth: 1)
                }
            }
        }
        .background(Theme.bg)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Řádkové zalamování (štítky stacku).
struct Flow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > width, x > 0 { x = 0; y += row + spacing; row = 0 }
            x += size.width + spacing
            row = max(row, size.height)
        }
        return CGSize(width: width, height: y + row)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, row: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX { x = bounds.minX; y += row + spacing; row = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            row = max(row, size.height)
        }
    }
}

/// Podpis Radaru: pás políček z JOB (70k · IČO · bez VŠ · junior · JS/TS).
/// Plné = splňuje, přeškrtnuté = nesplňuje, čárkované = inzerát neuvádí / hraniční plat.
struct FitStrip: View {
    let item: Opportunity

    private var cells: [(String, Int?)] {
        let pay: Int? = item.pay?.v == "nad" ? 1 : (item.pay?.v == "pod" ? 0 : nil)
        return [("70k", pay), ("IČO", item.fit?.ico), ("bez VŠ", item.fit?.vs), ("junior", item.fit?.jr), ("JS/TS", item.fit?.js)]
    }

    var body: some View {
        HStack(spacing: 5) {
            ForEach(cells, id: \.0) { label, value in
                Text(label)
                    .font(Theme.mono(10.5, .semibold))
                    .strikethrough(value == 0, color: Theme.muted)
                    .foregroundStyle(value == 1 ? Theme.onAccent : Theme.muted)
                    .padding(.horizontal, 8)
                    .frame(height: 23)
                    .background {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(value == 1 ? Theme.accent : (value == 0 ? Theme.fill : Color.clear))
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(value == nil ? Color.black.opacity(0.22) : Color.clear,
                                          style: StrokeStyle(lineWidth: 1, dash: [3, 2.5]))
                    }
                    .accessibilityLabel("\(label): \(value == 1 ? "splňuje" : value == 0 ? "nesplňuje" : "neuvedeno")")
            }
        }
    }
}
