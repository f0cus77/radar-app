import SwiftUI
import PhotosUI

@main
struct RadarApp: App {
    @StateObject private var store = Store()

    init() { Theme.styleNavigationBar() }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .preferredColorScheme(.light)
                .tint(Theme.accent)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: Store
    @Environment(\.scenePhase) private var phase
    @State private var adding = false
    @State private var tab: Int = {
        let args = ProcessInfo.processInfo.arguments
        return args.contains("journal") ? 1 : args.contains("inbox") ? 2 : 0
    }()

    var body: some View {
        Group {
            if store.demoScreen == "share" {
                ShareView(model: DemoData.shareModel())
            } else if store.demoScreen == "login" || (!store.demo && !store.signedIn) {
                LoginView()
            } else {
                // Tři záložky žijou pořád (zachovají scroll i navigaci), lišta je vlastní plovoucí sklo.
                ZStack {
                    page(0) { OpportunitiesView() }
                    page(1) { JournalView() }
                    page(2) { InboxView() }
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if !store.detailOpen {
                        RadarBar(tab: $tab, inboxCount: store.inbox.count) { Haptics.tap(); adding = true }
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .animation(Theme.spring, value: store.detailOpen)
                .sheet(isPresented: $adding) { AddEntryView() }
                .sensoryFeedback(.selection, trigger: tab)
                .task { await store.load() }
                .task { await store.pollWhileWaiting() }
                .onChange(of: phase) { _, now in if now == .active { Task { await store.load() } } }
            }
        }
        .animation(.snappy, value: store.signedIn)
    }

    private func page<Content: View>(_ index: Int, @ViewBuilder _ content: () -> Content) -> some View {
        content()
            .opacity(tab == index ? 1 : 0)
            .scaleEffect(tab == index ? 1 : 0.985)
            .allowsHitTesting(tab == index)
            .accessibilityHidden(tab != index)
            .animation(.easeOut(duration: 0.18), value: tab)
    }
}

// MARK: - Plovoucí lišta (styl Claude: pilulka pro zápis nad záložkami, výběr = černý squircle)

struct RadarBar: View {
    @Binding var tab: Int
    let inboxCount: Int
    let compose: () -> Void
    @Namespace private var selection

    private struct Item: Identifiable { let id: Int; let icon: String; let iconOn: String; let label: String }
    private let items = [Item(id: 0, icon: "scope", iconOn: "scope", label: "Příležitosti"),
                         Item(id: 1, icon: "book.closed", iconOn: "book.closed.fill", label: "Deník"),
                         Item(id: 2, icon: "tray", iconOn: "tray.fill", label: "Doručené")]

    var body: some View {
        VStack(spacing: 10) {
            Button(action: compose) {
                HStack(spacing: 12) {
                    Image(systemName: "plus")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    Text("Zapsat do deníku")
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.muted)
                    Spacer(minLength: 8)
                    Image(systemName: "photo.on.rectangle")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                }
                .padding(.horizontal, 20)
                .frame(height: 54)
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .glassSurface(Capsule(), interactive: true)
            .accessibilityLabel("Nový záznam do deníku")

            HStack(spacing: 4) {
                ForEach(items) { item in
                    let value = item.id, icon = item.icon, iconOn = item.iconOn, label = item.label
                    let on = tab == value
                    Button {
                        guard !on else { return }
                        withAnimation(Theme.spring) { tab = value }
                    } label: {
                        ZStack(alignment: .topTrailing) {
                            ZStack {
                                if on {
                                    RoundedRectangle(cornerRadius: 17, style: .continuous)
                                        .fill(Theme.ink)
                                        .matchedGeometryEffect(id: "sel", in: selection)
                                }
                                Image(systemName: on ? iconOn : icon)
                                    .font(.system(size: 19, weight: .semibold))
                                    .foregroundStyle(on ? Color.white : Theme.ink)
                                    .contentTransition(.symbolEffect(.replace))
                            }
                            .frame(width: 66, height: 46)
                            if value == 2, inboxCount > 0 {
                                Text("\(inboxCount)")
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 5)
                                    .frame(minWidth: 18, minHeight: 18)
                                    .background(Theme.accent, in: Capsule())
                                    .offset(x: -6, y: 2)
                                    .transition(.scale.combined(with: .opacity))
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressScale())
                    .accessibilityLabel(label)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(5)
            .glassSurface(Capsule())
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 2)
        .background(alignment: .bottom) {
            // Jemný závoj pod lištou: karty pod ní nesoupeří s textem pilulky.
            LinearGradient(stops: [.init(color: Theme.bg.opacity(0), location: 0), .init(color: Theme.bg.opacity(0.92), location: 0.55)],
                           startPoint: .top, endPoint: .bottom)
                .padding(.top, -28)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
    }
}

/// Stisk = lehké zmenšení (ne okamžitá změna).
struct PressScale: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

// MARK: - Přihlášení

struct LoginView: View {
    @EnvironmentObject var store: Store
    @State private var email = ""
    @State private var password = ""
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Spacer()
            RadarMark()
                .frame(width: 64, height: 64)
            Text("Radar")
                .font(Theme.display(56, .heavy))
                .foregroundStyle(Theme.ink)
            Text("Práce, klienti a příležitosti na jednom místě. Přihlas se účtem z Leady.")
                .font(.system(size: 17, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.muted)
            VStack(spacing: 10) {
                TextField("E-mail", text: $email)
                    .textContentType(.username)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .card(18, padding: 16)
                SecureField("Heslo", text: $password)
                    .textContentType(.password)
                    .card(18, padding: 16)
            }
            if let error {
                Text(error).font(.footnote).foregroundStyle(Theme.warn)
            }
            Button {
                Task {
                    busy = true
                    defer { busy = false }
                    do {
                        try await API.shared.signIn(email: email.trimmingCharacters(in: .whitespaces), password: password)
                        Haptics.success()
                        store.signedIn = true
                    } catch {
                        Haptics.medium()
                        self.error = error.localizedDescription
                    }
                }
            } label: {
                Group {
                    if busy { ProgressView() } else { Text("Přihlásit").font(.headline) }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            }
            .glassButton(prominent: true)
            .controlSize(.large)
            .disabled(email.isEmpty || password.isEmpty || busy)
            Spacer()
            Spacer()
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { FlowBackground() }
    }
}

/// Značka Radaru (stejný tvar jako ikona appky): tučný kruh, rameno a bod.
struct RadarMark: View {
    var color: Color = Theme.ink

    var body: some View {
        Canvas { ctx, size in
            // Stejná geometrie jako ikona: střed, vnitřní kruh, vnější kruh přerušený „nalezeným“ bodem.
            let s = min(size.width, size.height)
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let u = s / 0.74                     // v ikoně zabírá značka ~74 % šířky
            let w = u * 0.072
            func dot(_ p: CGPoint, _ r: CGFloat) {
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)), with: .color(color))
            }
            let stroke = StrokeStyle(lineWidth: w, lineCap: .round)
            dot(c, w)
            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - u * 0.17, y: c.y - u * 0.17, width: u * 0.34, height: u * 0.34)), with: .color(color), style: stroke)
            var outer = Path()
            outer.addArc(center: c, radius: u * 0.31, startAngle: .degrees(-55 + 24), endAngle: .degrees(-55 - 24 + 360), clockwise: false)
            ctx.stroke(outer, with: .color(color), style: stroke)
            let a = -55.0 * .pi / 180
            dot(CGPoint(x: c.x + u * 0.31 * cos(a), y: c.y + u * 0.31 * sin(a)), w * 0.9)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Příležitosti

struct OpportunitiesView: View {
    @EnvironmentObject var store: Store
    @Namespace private var zoom
    @State private var path: [Opportunity] = []

    var body: some View {
        NavigationStack(path: $path) {
            List {
                ForEach(Array(store.visible.enumerated()), id: \.element.id) { index, item in
                    ZStack {
                        // Skrytý odkaz: celá karta je klikací, ale bez systémové šipky vpravo.
                        NavigationLink(value: item) { EmptyView() }.opacity(0)
                        OpportunityRow(item: item)
                            .card()
                            .matchedTransitionSource(id: item.id, in: zoom) { $0.clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)) }
                    }
                    .appear(index)
                    .listRowInsets(EdgeInsets(top: 7, leading: 16, bottom: 7, trailing: 16))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .contextMenu {
                        Button { Haptics.medium(); store.toggleStar(item) } label: {
                            Label(item.starred ? "Bez hvězdičky" : "Hvězdička", systemImage: item.starred ? "star.slash" : "star")
                        }
                        if let url = item.url.flatMap(URL.init(string:)) {
                            Link(destination: url) { Label("Otevřít inzerát", systemImage: "arrow.up.right") }
                        }
                        Button { Haptics.medium(); store.toggleHidden(item) } label: {
                            Label(item.hidden ? "Ukázat" : "Skrýt", systemImage: item.hidden ? "eye" : "eye.slash")
                        }
                    }
                    .swipeActions(edge: .leading) {
                        Button { Haptics.medium(); store.toggleStar(item) } label: {
                            Label(item.starred ? "Bez hvězdičky" : "Hvězdička", systemImage: item.starred ? "star.slash" : "star.fill")
                        }
                        .tint(Theme.accent)
                    }
                    .swipeActions(edge: .trailing) {
                        Button { Haptics.medium(); store.toggleHidden(item) } label: {
                            Label(item.hidden ? "Ukázat" : "Skrýt", systemImage: item.hidden ? "eye" : "eye.slash")
                        }
                        .tint(.gray)
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background { FlowBackground() }
            .overlay { stateOverlay }
            .safeAreaInset(edge: .top, spacing: 0) { if !store.items.isEmpty { filters } }
            .navigationTitle("Příležitosti")
            .searchable(text: $store.query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Firma, role, stack…")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker("Řazení", selection: $store.sort) {
                            ForEach(SortOrder.allCases) { Text($0.label).tag($0) }
                        }
                        if !store.demo {
                            Divider()
                            Button("Odhlásit", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) { store.signOut() }
                        }
                    } label: {
                        Image(systemName: "arrow.up.arrow.down")
                    }
                }
            }
            .refreshable { await store.load() }
            .navigationDestination(for: Opportunity.self) { item in
                DetailView(id: item.id)
                    .navigationTransition(.zoom(sourceID: item.id, in: zoom))
            }
            .sensoryFeedback(.selection, trigger: store.filter)
            .sensoryFeedback(.selection, trigger: store.sort)
            .task {
                if store.demoScreen == "detail", path.isEmpty {
                    try? await Task.sleep(for: .milliseconds(400))
                    if let first = store.visible.first { path = [first] }
                }
            }
        }
    }

    private var filters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Filter.allCases) { f in
                    let n = store.count(f)
                    if f == .vse || n > 0 || f == store.filter {
                        Button {
                            withAnimation(.snappy) { store.filter = f }
                        } label: {
                            HStack(spacing: 6) {
                                Text(f.label)
                                Text("\(n)").font(Theme.mono(12)).opacity(0.7)
                            }
                            .font(.subheadline.weight(.medium))
                        }
                        .glassButton(prominent: store.filter == f)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .scrollClipDisabled()
    }

    @ViewBuilder private var stateOverlay: some View {
        if store.loading && store.items.isEmpty {
            SkeletonList()
        } else if let error = store.error, store.items.isEmpty {
            ContentUnavailableView {
                Label("Nepovedlo se načíst", systemImage: "wifi.exclamationmark")
            } description: {
                Text(error)
            } actions: {
                Button("Zkusit znovu") { Task { await store.load() } }.glassButton()
            }
        } else if !store.loading && store.items.isEmpty {
            ContentUnavailableView {
                Label("Zatím žádné příležitosti", systemImage: "scope")
            } description: {
                Text("Sem se propíšou práce, klienti a nápady z Leady. Něco zajímavého jsi viděl? Zapiš to do Deníku a AI z toho udělá kartu.")
            }
        } else if !store.loading && store.visible.isEmpty {
            ContentUnavailableView {
                Label(store.query.isEmpty ? "Tady nic není" : "Nic nenašel", systemImage: "scope")
            } description: {
                Text(store.query.isEmpty ? "V tomhle filtru zatím nic. Nové věci přidáš v Deníku." : "Zkus jiné slovo nebo jiný filtr.")
            }
        }
    }
}

/// Načítání ve tvaru seznamu (ne kolečko uprostřed).
struct SkeletonList: View {
    @State private var dim = false

    var body: some View {
        VStack(spacing: 14) {
            ForEach(DemoData.opportunities.prefix(4)) { item in
                OpportunityRow(item: item).card()
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .redacted(reason: .placeholder)
        .opacity(dim ? 0.35 : 0.7)
        .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: dim)
        .onAppear { dim = true }
        .allowsHitTesting(false)
        .accessibilityLabel("Načítám příležitosti")
    }
}

struct OpportunityRow: View {
    let item: Opportunity

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text((item.company ?? "Bez firmy").uppercased())
                    .font(Theme.mono(11, .semibold))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                if item.starred {
                    Image(systemName: "star.fill").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.accent)
                        .transition(.scale.combined(with: .opacity))
                }
                Spacer(minLength: 8)
                Text(item.pay?.range ?? (item.kind == "prace" ? "plat neuveden" : ""))
                    .font(Theme.mono(13.5, .semibold))
                    .italic(item.pay?.kind == "odhad")
                    .foregroundStyle(item.pay?.range == nil || item.pay?.kind == "odhad" ? Theme.muted : Theme.ink)
            }
            Text(item.title)
                .font(Theme.display(20, .bold))
                .foregroundStyle(Theme.ink)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Text([item.location, item.workModeLabel].compactMap { $0 }.joined(separator: " · "))
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
            if item.kind == "prace" {
                FitStrip(item: item)
                    .padding(.top, 4)
            } else {
                Text(item.kind == "klient" ? "KLIENT" : "PŘÍLEŽITOST")
                    .font(Theme.mono(10.5, .semibold)).foregroundStyle(Theme.muted)
                    .padding(.horizontal, 8).frame(height: 23)
                    .background(Theme.fill, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .padding(.top, 4)
            }
        }
        .opacity(item.hidden ? 0.5 : 1)
    }
}

// MARK: - Detail

struct DetailView: View {
    @EnvironmentObject var store: Store
    let id: UUID
    @State private var addingNote = false

    private var item: Opportunity? { store.items.first { $0.id == id } }

    var body: some View {
        if let item {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text((item.company ?? "").uppercased()).font(Theme.mono(12, .semibold)).foregroundStyle(Theme.muted)
                        Text(item.title).font(Theme.display(32, .heavy)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                        Text([item.location, item.workModeLabel, item.portal].compactMap { $0 }.joined(separator: " · "))
                            .font(.system(size: 15, weight: .medium)).foregroundStyle(Theme.muted)
                    }
                    .padding(.horizontal, 4)
                    .padding(.bottom, 6)

                    if item.kind == "prace" || item.pay?.range != nil || item.salary != nil {
                        VStack(alignment: .leading, spacing: 12) {
                            if item.kind == "prace" || item.pay?.range != nil {
                                HStack(alignment: .firstTextBaseline) {
                                    Text(item.pay?.range ?? "neuvedeno").font(Theme.mono(26, .bold)).foregroundStyle(Theme.ink)
                                    Text(payKind(item)).font(.footnote.weight(.medium)).foregroundStyle(Theme.muted)
                                }
                            }
                            if let salary = item.salary, salary != "neuvedeno", salary != item.pay?.range {
                                Text("Inzerát: \(salary)").font(.footnote).foregroundStyle(Theme.muted)
                            }
                            if item.kind == "prace" { FitStrip(item: item) }
                        }
                        .card()
                    }

                    statusMenu(item)

                    if let next = item.ai_next, !next.isEmpty {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Image(systemName: "arrow.turn.down.right").foregroundStyle(Theme.accent)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("DALŠÍ KROK").font(Theme.mono(11, .semibold)).foregroundStyle(Theme.accent)
                                Text(next).font(.system(size: 17, weight: .semibold, design: .rounded)).foregroundStyle(Theme.ink)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(18)
                        .background(Theme.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                        .overlay { RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous).strokeBorder(Theme.accent.opacity(0.22)) }
                    }

                    if let summary = item.ai_summary ?? item.summary {
                        section("O čem to je") { Text(summary).font(.body) }
                    }
                    if let watch = item.watch, !watch.isEmpty {
                        section("Na co si dát pozor") {
                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(watch, id: \.self) { w in
                                    Label(w, systemImage: "exclamationmark.triangle").font(.subheadline).foregroundStyle(Theme.warn)
                                }
                            }
                        }
                    }
                    if let reqs = item.requirements, !reqs.isEmpty {
                        section("Co chtějí") {
                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(reqs, id: \.self) { r in
                                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                                        Text("–").foregroundStyle(Theme.muted)
                                        Text(r).font(.subheadline)
                                    }
                                }
                            }
                        }
                    }
                    if let stack = item.stack, !stack.isEmpty {
                        section("Stack") {
                            Flow {
                                ForEach(stack, id: \.self) { s in
                                    Text(s).font(Theme.mono(12, .semibold)).foregroundStyle(Theme.ink)
                                        .padding(.horizontal, 10).padding(.vertical, 6)
                                        .background(Theme.fill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                }
                            }
                        }
                    }

                    section("Deník") {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(store.entries(for: item.id)) { entry in
                                JournalRow(entry: entry, showOpportunity: false)
                                Divider().overlay(Theme.line)
                            }
                            Button { Haptics.tap(); addingNote = true } label: {
                                Label("Přidat poznámku nebo screenshot", systemImage: "plus").font(.subheadline.weight(.medium))
                            }
                            .glassButton()
                            .padding(.top, 4)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .sheet(isPresented: $addingNote) { AddEntryView(opportunity: item.id) }
            .background { FlowBackground() }
            .onAppear { store.detailOpen = true }
            .onDisappear { store.detailOpen = false }
            .safeAreaInset(edge: .bottom, spacing: 0) { actions(item) }
            .toolbar(.hidden, for: .tabBar)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { Haptics.medium(); store.toggleStar(item) } label: {
                        Image(systemName: item.starred ? "star.fill" : "star")
                            .contentTransition(.symbolEffect(.replace))
                            .symbolEffect(.bounce, value: item.starred)
                    }
                    .tint(item.starred ? Theme.accent : .primary)
                }
            }
        }
    }

    private func actions(_ item: Opportunity) -> some View {
        HStack(spacing: 10) {
            if let url = item.company_url.flatMap(URL.init(string:)) {
                Link(destination: url) {
                    Image(systemName: "globe").font(.headline).frame(width: 30).padding(.vertical, 6)
                }
                .glassButton()
                .accessibilityLabel("Web firmy")
                .simultaneousGesture(TapGesture().onEnded { Haptics.tap() })
            }
            if let url = item.url.flatMap(URL.init(string:)) {
                Link(destination: url) {
                    Label("Otevřít inzerát", systemImage: "arrow.up.right").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .glassButton(prominent: true)
                .simultaneousGesture(TapGesture().onEnded { Haptics.tap() })
            }
        }
        .controlSize(.large)
        .padding(.horizontal, 20)
        .padding(.top, 28)
        .padding(.bottom, 4)
        .background {
            LinearGradient(stops: [.init(color: Theme.bg.opacity(0), location: 0), .init(color: Theme.bg, location: 0.45)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
    }

    private func payKind(_ item: Opportunity) -> String {
        switch item.pay?.kind {
        case "uvedeno": return "z inzerátu"
        case "odhad": return "odhad" + (item.pay?.conf.map { ", jistota \($0)" } ?? "")
        case "prepocet": return "přepočet"
        default: return "plat neuveden"
        }
    }

    private func statusMenu(_ item: Opportunity) -> some View {
        Menu {
            ForEach(OpportunityStatus.allCases) { s in
                Button { Haptics.tap(); store.setStatus(item, s) } label: {
                    if s.rawValue == item.status { Label(s.label, systemImage: "checkmark") } else { Text(s.label) }
                }
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "circle.dashed")
                Text(OpportunityStatus(rawValue: item.status)?.label ?? item.status)
                Image(systemName: "chevron.up.chevron.down").font(.caption)
            }
            .font(.subheadline.weight(.medium))
        }
        .glassButton()
    }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.uppercased()).font(Theme.mono(11, .semibold)).foregroundStyle(Theme.muted)
            content()
        }
        .card()
    }
}

// MARK: - Deník

struct JournalView: View {
    @EnvironmentObject var store: Store
    @State private var adding = false

    var body: some View {
        NavigationStack {
            List {
                ForEach(store.journal) { entry in
                    JournalRow(entry: entry)
                        .card()
                        .listRowInsets(EdgeInsets(top: 7, leading: 16, bottom: 7, trailing: 16))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) { Haptics.medium(); store.deleteJournal(entry) } label: {
                                Label("Smazat", systemImage: "trash")
                            }
                        }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background { FlowBackground() }
            .overlay {
                if store.journal.isEmpty && !store.loading {
                    ContentUnavailableView {
                        Label("Deník je prázdný", systemImage: "book.closed")
                    } description: {
                        Text("Zapiš sem odkaz, screenshot nebo firmu, kterou jsi viděl. Z jiné appky to pošleš přes Sdílet → Radar.")
                    } actions: {
                        Button("Přidat záznam") { Haptics.tap(); adding = true }.glassButton(prominent: true)
                    }
                }
            }
            .navigationTitle("Deník")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { Haptics.tap(); adding = true } label: { Image(systemName: "plus") }
                        .accessibilityLabel("Nový záznam")
                }
            }
            .sheet(isPresented: $adding) { AddEntryView() }
            .refreshable { await store.load() }
        }
    }
}

struct JournalRow: View {
    @EnvironmentObject var store: Store
    let entry: JournalEntry
    var showOpportunity = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(entry.created_at.map(relative) ?? "")
                    .font(Theme.mono(11)).foregroundStyle(Theme.muted)
                Spacer()
                aiBadge(entry.ai_status)
            }
            if let text = entry.text, !text.isEmpty { Text(text).font(.system(size: 17, weight: .medium, design: .rounded)).foregroundStyle(Theme.ink) }
            if let link = entry.link, !link.isEmpty, let url = URL(string: link) {
                Link(destination: url) {
                    HStack(spacing: 6) {
                        Image(systemName: "link")
                        Text(url.host() ?? link).lineLimit(1)
                    }
                    .font(.footnote)
                }
                .simultaneousGesture(TapGesture().onEnded { Haptics.tap() })
            }
            if let images = entry.images, !images.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(images, id: \.self) { RemoteThumb(path: $0) }
                    }
                }
                .scrollClipDisabled()
            }
            if let ai = entry.ai_summary, !ai.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: entry.ai_status == "chyba" ? "exclamationmark.triangle" : "sparkle")
                        .font(.caption)
                        .foregroundStyle(entry.ai_status == "chyba" ? Theme.warn : Theme.accent)
                    Text(ai).font(.subheadline).foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Theme.fill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            if showOpportunity, let o = store.opportunity(entry.opportunity_id) {
                Label("\(o.company ?? "") · \(o.title)", systemImage: "scope")
                    .font(.caption).foregroundStyle(Theme.muted).lineLimit(1)
            }
            if entry.ai_status == "chyba" {
                Button("Zkusit znovu") { Haptics.tap(); store.retryJournal(entry) }
                    .glassButton()
                    .controlSize(.small)
            }
        }
        .padding(.vertical, showOpportunity ? 0 : 6)
    }

    private func relative(_ date: Date) -> String {
        if Date().timeIntervalSince(date) < 60 * 60 * 20 {
            return date.formatted(.relative(presentation: .named).locale(Locale(identifier: "cs_CZ")))
        }
        return date.formatted(.dateTime.day().month(.wide).hour().minute().locale(Locale(identifier: "cs_CZ")))
    }
}

/// Náhled screenshotu ze soukromého bucketu; klepnutím na celou obrazovku.
struct RemoteThumb: View {
    let path: String
    @State private var image: UIImage?
    @State private var failed = false
    @State private var open = false

    var body: some View {
        Button { if image != nil { Haptics.tap(); open = true } } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.fill)
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                        .transition(.opacity)
                } else if failed {
                    Image(systemName: "photo.badge.exclamationmark").foregroundStyle(Theme.muted)
                }
            }
            .frame(width: 92, height: 140)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.line) }
        }
        .buttonStyle(.plain)
        .task(id: path) {
            guard image == nil else { return }
            do {
                let data = try await API.shared.image(path)
                withAnimation(.easeOut(duration: 0.2)) { image = UIImage(data: data) }
            } catch { failed = true }
        }
        .fullScreenCover(isPresented: $open) {
            ZStack(alignment: .topTrailing) {
                Color.black.ignoresSafeArea()
                if let image { Image(uiImage: image).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: .infinity) }
                Button { open = false } label: { Image(systemName: "xmark").font(.headline).padding(6) }
                    .glassButton()
                    .padding()
            }
        }
    }
}

@ViewBuilder func aiBadge(_ status: String?) -> some View {
    switch status {
    case "ceka": Label("čeká na AI", systemImage: "clock").font(Theme.mono(10)).foregroundStyle(Theme.muted)
    case "zpracovava": Label("AI pracuje", systemImage: "sparkles").font(Theme.mono(10)).foregroundStyle(Theme.accent)
        .symbolEffect(.pulse)
    case "chyba": Label("AI chyba", systemImage: "exclamationmark.triangle").font(Theme.mono(10)).foregroundStyle(Theme.warn)
    default: EmptyView()
    }
}

struct AddEntryView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    var opportunity: UUID? = nil
    @State private var text = ""
    @State private var link = ""
    @State private var picks: [PhotosPickerItem] = []
    @State private var photos: [Data] = []
    @State private var linked: UUID?
    @State private var saving = false
    @State private var error: String?

    private var canSave: Bool {
        !saving && (!text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !link.isEmpty || !photos.isEmpty)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Co jsi viděl nebo co tě napadlo?", text: $text, axis: .vertical).lineLimit(3...10)
                    TextField("Odkaz", text: $link)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                }
                Section {
                    PhotosPicker(selection: $picks, maxSelectionCount: 4, matching: .screenshots) {
                        Label(photos.isEmpty ? "Přidat screenshot" : "Screenshoty: \(photos.count)", systemImage: "photo.on.rectangle")
                    }
                    if !photos.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(photos.indices, id: \.self) { i in
                                    if let ui = UIImage(data: photos[i]) {
                                        Image(uiImage: ui).resizable().scaledToFill()
                                            .frame(width: 70, height: 106)
                                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    }
                                }
                            }
                        }
                    }
                }
                Section {
                    Picker("Patří k", selection: $linked) {
                        Text("Nová věc").tag(UUID?.none)
                        ForEach(store.items.filter { !$0.hidden }) { o in
                            Text("\(o.company ?? "") · \(o.title)").tag(UUID?.some(o.id))
                        }
                    }
                } footer: {
                    Text("Watcher na PC záznam projde: shrne ho, navrhne další krok a u nové práce nebo klienta založí kartu v Příležitostech.")
                }
                if let error {
                    Section { Text(error).font(.footnote).foregroundStyle(Theme.warn) }
                }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("Nový záznam")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Zrušit", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button { save() } label: {
                        if saving { ProgressView() } else { Image(systemName: "checkmark") }
                    }
                    .accessibilityLabel("Uložit")
                    .disabled(!canSave)
                }
            }
            .onChange(of: picks) { _, items in
                Task {
                    var out: [Data] = []
                    for item in items { if let d = try? await item.loadTransferable(type: Data.self) { out.append(d) } }
                    withAnimation(.snappy) { photos = out }
                    Haptics.tap()
                }
            }
            .onAppear { linked = opportunity }
            .interactiveDismissDisabled(saving)
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        Task {
            saving = true
            error = nil
            if let message = await store.addJournal(text: text.trimmingCharacters(in: .whitespacesAndNewlines), link: link, images: photos, opportunity: linked) {
                Haptics.medium()
                error = "Neuložilo se: \(message)"
            } else {
                Haptics.success()
                dismiss()
            }
            saving = false
        }
    }
}

// MARK: - Doručené

struct InboxView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        NavigationStack {
            List {
                ForEach(store.inbox) { entry in
                    JournalRow(entry: entry)
                        .card()
                        .listRowInsets(EdgeInsets(top: 7, leading: 16, bottom: 7, trailing: 16))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background { FlowBackground() }
            .overlay {
                if store.inbox.isEmpty {
                    ContentUnavailableView("Nic nečeká", systemImage: "tray", description: Text("Všechno, co jsi zapsal, už AI prošla."))
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                if !store.inbox.isEmpty {
                    Text("Zpracovává watcher na PC. Když PC neběží, záznamy tu počkají.")
                        .font(.footnote).foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20).padding(.vertical, 6)
                }
            }
            .navigationTitle("Doručené")
            .refreshable { await store.load() }
        }
    }
}
