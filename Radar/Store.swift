import SwiftUI

enum Filter: String, CaseIterable, Identifiable {
    case vse, sedi, nad70, remote, hvezdy, skryte
    var id: String { rawValue }
    var label: String {
        switch self {
        case .vse: return "Vše"
        case .sedi: return "Sedí"
        case .nad70: return "70k+"
        case .remote: return "Remote"
        case .hvezdy: return "Hvězdičky"
        case .skryte: return "Skryté"
        }
    }
}

enum SortOrder: String, CaseIterable, Identifiable {
    case fit, pay, company
    var id: String { rawValue }
    var label: String {
        switch self {
        case .fit: return "Podle políček"
        case .pay: return "Podle platu"
        case .company: return "Firma A–Z"
        }
    }
}

@MainActor
final class Store: ObservableObject {
    @Published var items: [Opportunity] = []
    @Published var journal: [JournalEntry] = []
    @Published var loading = false
    @Published var error: String?
    @Published var filter: Filter = .vse
    @Published var sort: SortOrder = .fit
    @Published var query = ""
    @Published var signedIn = API.shared.isSignedIn
    /// Detail příležitosti je otevřený: plovoucí lišta dole se schová.
    @Published var detailOpen = false

    /// Ukázková data pro screenshoty ze simulátoru (`-demo`), bez přihlášení a bez sítě.
    let demo = ProcessInfo.processInfo.arguments.contains("-demo")
    var demoScreen: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-screen"), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    var visible: [Opportunity] { list(for: filter) }

    func count(_ f: Filter) -> Int { list(for: f).count }

    func list(for filter: Filter) -> [Opportunity] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let filtered = items.filter { item in
            switch filter {
            case .skryte: if !item.hidden { return false }
            default: if item.hidden { return false }
            }
            switch filter {
            case .sedi: if item.fitScore < 3 { return false }
            case .nad70: if item.pay?.v != "nad" { return false }
            case .remote: if item.work_mode != "remote" { return false }
            case .hvezdy: if !item.starred { return false }
            default: break
            }
            guard !q.isEmpty else { return true }
            let hay = [item.company, item.title, item.location, item.summary, (item.stack ?? []).joined(separator: " ")]
                .compactMap { $0 }.joined(separator: " ").lowercased()
            return hay.contains(q)
        }
        switch sort {
        case .fit: return filtered.sorted { ($0.starred ? 1 : 0, $0.fitScore, $0.payHigh) > ($1.starred ? 1 : 0, $1.fitScore, $1.payHigh) }
        case .pay: return filtered.sorted { $0.payHigh > $1.payHigh }
        case .company: return filtered.sorted { ($0.company ?? "").localizedCompare($1.company ?? "") == .orderedAscending }
        }
    }

    var inbox: [JournalEntry] { journal.filter { ["ceka", "zpracovava", "chyba"].contains($0.ai_status ?? "") } }

    func load() async {
        if demo {
            switch demoScreen {
            case "empty": items = []; journal = []
            case "error": items = []; error = "Server neodpověděl. Zkontroluj připojení a stáhni seznam dolů."
            case "loading": items = []; loading = true
            case "inbox": items = DemoData.opportunities; journal = DemoData.journal + DemoData.inboxExtra
            default: items = DemoData.opportunities; journal = DemoData.journal
            }
            return
        }
        guard API.shared.isSignedIn else { signedIn = false; return }
        loading = true
        defer { loading = false }
        do {
            async let o = API.shared.opportunities()
            async let j = API.shared.journal()
            items = try await o
            journal = try await j
            error = nil
        } catch {
            self.error = error.localizedDescription
            signedIn = API.shared.isSignedIn
        }
    }

    func toggleStar(_ item: Opportunity) {
        mutate(item.id) { $0.starred.toggle() }
        sync(item.id) { ["starred": $0.starred] }
    }

    func toggleHidden(_ item: Opportunity) {
        mutate(item.id) { $0.hidden.toggle() }
        sync(item.id) { ["hidden": $0.hidden] }
    }

    func setStatus(_ item: Opportunity, _ status: OpportunityStatus) {
        mutate(item.id) { $0.status = status.rawValue }
        sync(item.id) { ["status": $0.status] }
    }

    /// Nahraje screenshoty, uloží záznam a čeká na AI. Vrací chybu jako text (nil = hotovo).
    func addJournal(text: String, link: String, images: [Data], opportunity: UUID?) async -> String? {
        let link = link.trimmingCharacters(in: .whitespacesAndNewlines)
        if demo {
            journal.insert(JournalEntry(id: UUID(), opportunity_id: opportunity, text: text, link: link, ai_status: "ceka", created_at: Date()), at: 0)
            return nil
        }
        do {
            var paths: [String] = []
            for data in images { paths.append(try await API.shared.uploadImage(data)) }
            try await API.shared.addJournal(text: text, link: link, images: paths, opportunityId: opportunity)
            journal = try await API.shared.journal()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    func deleteJournal(_ entry: JournalEntry) {
        withAnimation(.snappy) { journal.removeAll { $0.id == entry.id } }
        guard !demo else { return }
        Task {
            do { try await API.shared.deleteJournal(entry) } catch { self.error = "Záznam se nesmazal: \(error.localizedDescription)"; await load() }
        }
    }

    func retryJournal(_ entry: JournalEntry) {
        guard let i = journal.firstIndex(where: { $0.id == entry.id }) else { return }
        withAnimation(.snappy) { journal[i].ai_status = "ceka"; journal[i].ai_summary = nil }
        guard !demo else { return }
        Task { try? await API.shared.updateJournal(entry.id, ["ai_status": "ceka", "ai_summary": NSNull()]) }
    }

    func entries(for id: UUID) -> [JournalEntry] { journal.filter { $0.opportunity_id == id } }

    func opportunity(_ id: UUID?) -> Opportunity? { id.flatMap { id in items.first { $0.id == id } } }

    /// Dokud něco čeká na AI, obnovuj každých 20 s (watcher běží na PC).
    func pollWhileWaiting() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(20))
            if !demo, signedIn, !inbox.isEmpty { await load() }
        }
    }

    func signOut() {
        API.shared.signOut()
        signedIn = false
        items = []
        journal = []
    }

    private func mutate(_ id: UUID, _ change: (inout Opportunity) -> Void) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        withAnimation(.snappy) { change(&items[i]) }
    }

    /// Optimisticky v appce hned, do Leady na pozadí; při chybě hláška (stav se vrátí po obnovení).
    private func sync(_ id: UUID, _ fields: (Opportunity) -> [String: Any]) {
        guard !demo, let item = items.first(where: { $0.id == id }) else { return }
        let body = fields(item)
        Task {
            do { try await API.shared.update(id, body) } catch { self.error = "Změna se neuložila: \(error.localizedDescription)" }
        }
    }
}
