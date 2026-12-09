import SwiftUI

@main
struct RadarApp: App {
    @StateObject private var store = Store()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: Store
    @State private var tab = ProcessInfo.processInfo.arguments.contains("journal") ? 1 : 0

    var body: some View {
        Group {
            if store.demoScreen == "login" || (!store.demo && !store.signedIn) {
                LoginView()
            } else {
                TabView(selection: $tab) {
                    Tab("Příležitosti", systemImage: "scope", value: 0) { OpportunitiesView() }
                    Tab("Deník", systemImage: "book.closed", value: 1) { JournalView() }
                    Tab("Doručené", systemImage: "tray", value: 2) { InboxView() }
                        .badge(store.inbox.count)
                }
                .sensoryFeedback(.selection, trigger: tab)
                .task { await store.load() }
            }
        }
        .animation(.snappy, value: store.signedIn)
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
            Text("Radar")
                .font(.system(size: 46, weight: .bold))
            Text("Práce, klienti a příležitosti na jednom místě. Přihlas se účtem z Leady.")
                .font(.callout)
                .foregroundStyle(.secondary)
            VStack(spacing: 10) {
                TextField("E-mail", text: $email)
                    .textContentType(.username)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(14)
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                SecureField("Heslo", text: $password)
                    .textContentType(.password)
                    .padding(14)
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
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
        .background(Theme.bg)
    }
}

// MARK: - Příležitosti

struct OpportunitiesView: View {
    @EnvironmentObject var store: Store
    @State private var path: [Opportunity] = []

    var body: some View {
        NavigationStack(path: $path) {
            List {
                ForEach(store.visible) { item in
                    NavigationLink(value: item) {
                        OpportunityRow(item: item)
                    }
                    .listRowBackground(Color.clear)
                    .listRowSeparatorTint(Theme.line)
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
            .background(Theme.bg)
            .overlay { stateOverlay }
            .safeAreaInset(edge: .top, spacing: 0) { if !store.items.isEmpty { filters } }
            .navigationTitle("Příležitosti")
            .searchable(text: $store.query, prompt: "Firma, role, stack…")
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
            ProgressView().controlSize(.large)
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

struct OpportunityRow: View {
    let item: Opportunity

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text((item.company ?? "Bez firmy").uppercased())
                    .font(Theme.mono(11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if item.starred {
                    Image(systemName: "star.fill").font(.system(size: 10)).foregroundStyle(Theme.accent)
                        .transition(.scale.combined(with: .opacity))
                }
                Spacer(minLength: 8)
                Text(item.pay?.range ?? "plat neuveden")
                    .font(Theme.mono(13))
                    .italic(item.pay?.kind == "odhad")
                    .foregroundStyle(item.pay?.range == nil || item.pay?.kind == "odhad" ? Color.secondary : Color.primary)
            }
            Text(item.title)
                .font(.system(size: 17, weight: .semibold))
                .lineLimit(2)
            Text([item.location, item.workModeLabel].compactMap { $0 }.joined(separator: " · "))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            FitStrip(item: item)
                .padding(.top, 2)
        }
        .padding(.vertical, 8)
        .opacity(item.hidden ? 0.55 : 1)
    }
}

// MARK: - Detail

struct DetailView: View {
    @EnvironmentObject var store: Store
    let id: UUID
    @State private var copied = false

    private var item: Opportunity? { store.items.first { $0.id == id } }

    var body: some View {
        if let item {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text((item.company ?? "").uppercased()).font(Theme.mono(12)).foregroundStyle(.secondary)
                        Text(item.title).font(.system(size: 28, weight: .bold)).fixedSize(horizontal: false, vertical: true)
                        Text([item.location, item.workModeLabel, item.portal].compactMap { $0 }.joined(separator: " · "))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(item.pay?.range ?? "neuvedeno").font(Theme.mono(22, .semibold))
                            Text(payKind(item)).font(.footnote).foregroundStyle(.secondary)
                        }
                        if let salary = item.salary, salary != "neuvedeno", salary != item.pay?.range {
                            Text("Inzerát: \(salary)").font(.footnote).foregroundStyle(.secondary)
                        }
                        FitStrip(item: item)
                    }

                    statusMenu(item)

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
                                        Text("–").foregroundStyle(.secondary)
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
                                    Text(s).font(Theme.mono(12))
                                        .padding(.horizontal, 9).padding(.vertical, 5)
                                        .background(Color.white.opacity(0.06), in: Capsule())
                                }
                            }
                        }
                    }

                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
            .background(Theme.bg)
            .safeAreaInset(edge: .bottom, spacing: 0) { actions(item) }
            .toolbar(.hidden, for: .tabBar)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { Haptics.medium(); store.toggleStar(item) } label: {
                        Image(systemName: item.starred ? "star.fill" : "star")
                            .contentTransition(.symbolEffect(.replace))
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
        .padding(.top, 8)
        .padding(.bottom, 4)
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
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased()).font(Theme.mono(11)).foregroundStyle(.secondary)
            content()
        }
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
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(entry.created_at.map { $0.formatted(.dateTime.day().month(.wide).hour().minute().locale(Locale(identifier: "cs_CZ"))) } ?? "")
                                .font(Theme.mono(11)).foregroundStyle(.secondary)
                            Spacer()
                            aiBadge(entry.ai_status)
                        }
                        if let text = entry.text, !text.isEmpty { Text(text).font(.body) }
                        if let link = entry.link, let url = URL(string: link) {
                            Link(link, destination: url).font(.footnote).lineLimit(1)
                        }
                        if let ai = entry.ai_summary {
                            Text(ai).font(.subheadline).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(10)
                                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                    .padding(.vertical, 6)
                    .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
                    .listRowBackground(Color.clear)
                    .listRowSeparatorTint(Theme.line)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .overlay {
                if store.journal.isEmpty {
                    ContentUnavailableView {
                        Label("Deník je prázdný", systemImage: "book.closed")
                    } description: {
                        Text("Zapiš sem odkaz, nápad nebo firmu, kterou jsi viděl. AI to pak projde.")
                    } actions: {
                        Button("Přidat záznam") { adding = true }.glassButton(prominent: true)
                    }
                }
            }
            .navigationTitle("Deník")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { Haptics.tap(); adding = true } label: { Image(systemName: "plus") }
                }
            }
            .sheet(isPresented: $adding) { AddEntryView() }
            .refreshable { await store.load() }
        }
    }
}

@ViewBuilder func aiBadge(_ status: String?) -> some View {
    switch status {
    case "ceka": Label("čeká na AI", systemImage: "clock").font(Theme.mono(10)).foregroundStyle(.secondary)
    case "zpracovava": Label("AI pracuje", systemImage: "sparkles").font(Theme.mono(10)).foregroundStyle(Theme.accent)
    case "chyba": Label("AI chyba", systemImage: "exclamationmark.triangle").font(Theme.mono(10)).foregroundStyle(Theme.warn)
    default: EmptyView()
    }
}

struct AddEntryView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var link = ""
    @State private var saving = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Co jsi viděl nebo co tě napadlo?", text: $text, axis: .vertical).lineLimit(4...10)
                }
                Section {
                    TextField("Odkaz (nepovinné)", text: $link)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                } footer: {
                    Text("Watcher na PC záznam projde: shrne ho, ohodnotí a navrhne další krok.")
                }
            }
            .navigationTitle("Nový záznam")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Zrušit", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Uložit", systemImage: "checkmark") {
                        Task {
                            saving = true
                            if await store.addJournal(text: text, link: link, opportunity: nil) { Haptics.success(); dismiss() }
                            saving = false
                        }
                    }
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || saving)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Doručené

struct InboxView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        NavigationStack {
            List {
                ForEach(store.inbox) { entry in
                    VStack(alignment: .leading, spacing: 4) {
                        aiBadge(entry.ai_status)
                        Text(entry.text ?? entry.link ?? "").font(.body).lineLimit(3)
                    }
                    .padding(.vertical, 6)
                    .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
                    .listRowBackground(Color.clear)
                    .listRowSeparatorTint(Theme.line)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .overlay {
                if store.inbox.isEmpty {
                    ContentUnavailableView("Nic nečeká", systemImage: "tray", description: Text("Všechno, co jsi zapsal, už AI prošla."))
                }
            }
            .navigationTitle("Doručené")
        }
    }
}
