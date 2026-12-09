import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class ShareModel: ObservableObject {
    @Published var link = ""
    @Published var text = ""
    @Published var images: [Data] = []
    @Published var reading = true
    @Published var saving = false
    @Published var saved = false
    @Published var error: String?
    @Published var signedIn = API.shared.isSignedIn
    let finish: () -> Void
    let cancel: () -> Void
    var demo = false

    init(finish: @escaping () -> Void, cancel: @escaping () -> Void) {
        self.finish = finish
        self.cancel = cancel
    }

    /// Z toho, co appka sdílí, vytáhne odkaz, text a obrázky (screenshoty se hned zmenší kvůli paměti rozšíření).
    func extract(from items: [NSExtensionItem]) async {
        defer { reading = false }
        for item in items {
            if let title = item.attributedContentText?.string.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty, text.isEmpty {
                text = title
            }
            for provider in item.attachments ?? [] {
                if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier), images.count < 4 {
                    let value = try? await provider.loadItem(forTypeIdentifier: UTType.image.identifier)
                    var raw: Data?
                    if let url = value as? URL { raw = try? Data(contentsOf: url) }
                    else if let image = value as? UIImage { raw = image.jpegData(compressionQuality: 0.9) }
                    else if let data = value as? Data { raw = data }
                    if let raw, let small = ImageTools.jpeg(raw, maxSide: 1600) { images.append(small) }
                } else if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                    if let url = try? await provider.loadItem(forTypeIdentifier: UTType.url.identifier) as? URL, !url.isFileURL {
                        link = url.absoluteString
                    }
                } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                    if let s = (try? await provider.loadItem(forTypeIdentifier: UTType.plainText.identifier)) as? String {
                        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
                        if link.isEmpty, t.hasPrefix("http"), !t.contains(" ") { link = t }
                        else if text.isEmpty || text == link { text = t }
                    }
                }
            }
        }
        if text == link { text = "" }
    }

    var canSave: Bool { !saving && !saved && (!link.isEmpty || !images.isEmpty || !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }

    func save() async {
        saving = true
        error = nil
        defer { saving = false }
        do {
            if !demo {
                var paths: [String] = []
                for data in images { paths.append(try await API.shared.uploadImage(data)) }
                try await API.shared.addJournal(text: text.trimmingCharacters(in: .whitespacesAndNewlines), link: link, images: paths, opportunityId: nil)
            }
            Haptics.success()
            withAnimation(.snappy) { saved = true }
            try? await Task.sleep(for: .milliseconds(700))
            finish()
        } catch {
            Haptics.medium()
            self.error = error.localizedDescription
        }
    }
}

struct ShareView: View {
    @ObservedObject var model: ShareModel
    @State private var email = ""
    @State private var password = ""
    @State private var signingIn = false

    var body: some View {
        NavigationStack {
            Group {
                if model.signedIn { compose } else { login }
            }
            .background(Theme.bg)
            .navigationTitle("Do Radaru")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Zrušit", systemImage: "xmark") { model.cancel() }
                }
                if model.signedIn {
                    ToolbarItem(placement: .confirmationAction) {
                        Button { Task { await model.save() } } label: {
                            if model.saving { ProgressView() }
                            else if model.saved { Image(systemName: "checkmark.circle.fill").symbolEffect(.bounce, value: model.saved) }
                            else { Image(systemName: "checkmark") }
                        }
                        .accessibilityLabel("Uložit do Deníku")
                        .disabled(!model.canSave)
                    }
                }
            }
        }
    }

    private var compose: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if model.reading {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 30)
                }
                if !model.images.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(model.images.indices, id: \.self) { i in
                                if let ui = UIImage(data: model.images[i]) {
                                    Image(uiImage: ui).resizable().scaledToFill()
                                        .frame(width: 104, height: 160)
                                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                        .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.line) }
                                }
                            }
                        }
                    }
                    .scrollClipDisabled()
                }
                if !model.link.isEmpty {
                    Label(URL(string: model.link)?.host() ?? model.link, systemImage: "link")
                        .font(.subheadline).lineLimit(1)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                TextField("Proč tě to zaujalo? (nepovinné)", text: $model.text, axis: .vertical)
                    .lineLimit(3...8)
                    .padding(12)
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                if let error = model.error {
                    Text("Neuložilo se: \(error)").font(.footnote).foregroundStyle(Theme.warn)
                }
                Text("Uloží se do Deníku jako „čeká na AI“. Watcher na PC to projde a u nové práce nebo klienta založí kartu.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .padding(20)
        }
    }

    private var login: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Sdílení má vlastní přihlášení. Stačí jednou, pak už se jen ukládá.")
                .font(.callout).foregroundStyle(.secondary)
            TextField("E-mail", text: $email)
                .textContentType(.username).keyboardType(.emailAddress)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .padding(14)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            SecureField("Heslo", text: $password)
                .textContentType(.password)
                .padding(14)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            if let error = model.error { Text(error).font(.footnote).foregroundStyle(Theme.warn) }
            Button {
                Task {
                    signingIn = true
                    defer { signingIn = false }
                    do {
                        try await API.shared.signIn(email: email.trimmingCharacters(in: .whitespaces), password: password)
                        Haptics.success()
                        model.error = nil
                        withAnimation(.snappy) { model.signedIn = true }
                    } catch {
                        Haptics.medium()
                        model.error = error.localizedDescription
                    }
                }
            } label: {
                Group { if signingIn { ProgressView() } else { Text("Přihlásit").font(.headline) } }
                    .frame(maxWidth: .infinity).padding(.vertical, 6)
            }
            .glassButton(prominent: true)
            .controlSize(.large)
            .disabled(email.isEmpty || password.isEmpty || signingIn)
            Spacer()
        }
        .padding(20)
    }
}
