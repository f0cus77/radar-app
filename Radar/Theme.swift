import SwiftUI

/// Radar – tichý tmavý deník příležitostí. Jeden akcent (studená modrá z JOB) jen na tom, co „sedí“.
enum Theme {
    static let bg = Color(red: 0.043, green: 0.043, blue: 0.051)
    static let accent = Color(red: 0.439, green: 0.565, blue: 1.0)
    static let onAccent = Color(red: 0.047, green: 0.059, blue: 0.082)
    static let line = Color.white.opacity(0.08)
    static let warn = Color(red: 0.902, green: 0.678, blue: 0.333)
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font { .system(size: size, weight: weight, design: .monospaced) }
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
        HStack(spacing: 4) {
            ForEach(cells, id: \.0) { label, value in
                Text(label)
                    .font(Theme.mono(10.5))
                    .strikethrough(value == 0, color: .secondary)
                    .foregroundStyle(value == 1 ? Theme.onAccent : Color.secondary)
                    .padding(.horizontal, 7)
                    .frame(height: 21)
                    .background {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(value == 1 ? Theme.accent : Color.clear)
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(value == 1 ? Color.clear : Color.white.opacity(0.18),
                                          style: StrokeStyle(lineWidth: 1, dash: value == nil ? [3, 2.5] : []))
                    }
                    .accessibilityLabel("\(label): \(value == 1 ? "splňuje" : value == 0 ? "nesplňuje" : "neuvedeno")")
            }
        }
    }
}
