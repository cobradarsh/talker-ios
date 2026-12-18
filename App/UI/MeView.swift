import SwiftUI

/// About him (what the lines are built from) and the Claude settings.
struct MeView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @State private var keyDraft = ""
    @State private var keyNote = ""
    @State private var checking = false
    @State private var model = Pref.d.string(forKey: Pref.model) ?? ClaudeModel.default
    @State private var webSearch = Pref.d.bool(forKey: Pref.webSearch)
    @State private var workspace = Pref.d.string(forKey: Pref.workspace) ?? ""
    @State private var confirmRemove = false

    private func field(_ label: String, _ prompt: String, _ text: Binding<String>, lines: ClosedRange<Int> = 1...1, caps: TextInputAutocapitalization = .sentences) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label.uppercased()).font(.system(size: 11, weight: .bold)).foregroundColor(Theme.faint).tracking(0.5)
            TextField(prompt, text: text, axis: .vertical)
                .lineLimit(lines)
                .textInputAutocapitalization(caps)
                .font(.system(size: 16))
        }
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        about.id("top")
                        voice
                        claude.id("claude")
                        privacy.id("privacy")
                        Text("Talker \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                            .font(.caption).foregroundColor(Theme.faint).frame(maxWidth: .infinity)
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 28)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: router.scrollTarget) { target in
                    if let t = target { proxy.scrollTo(t, anchor: .top) }
                }
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Me")
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { hideKeyboard() }
                }
            }
            .onChange(of: store.state.me) { _ in store.save() }
            .onChange(of: model) { Pref.d.set($0, forKey: Pref.model) }
            .onChange(of: webSearch) { Pref.d.set($0, forKey: Pref.webSearch) }
            .onChange(of: workspace) { Pref.d.set($0.trimmed, forKey: Pref.workspace) }
        }
    }

    private var about: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("About you").font(.system(size: 20, weight: .bold, design: .rounded))
            Text("Lines are written only from what is here, so nothing is invented for you. Real details make better lines.")
                .font(.subheadline).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 14) {
                field("Name", "First name", $store.state.me.name, caps: .words)
                field("Age", "Age", $store.state.me.age).frame(width: 70).keyboardType(.numberPad)
            }
            field("City", "Where you live", $store.state.me.city, caps: .words)
            field("Work", "What you do, in your own words", $store.state.me.work, lines: 1...3)
            field("Interests", "What you actually spend time on", $store.state.me.interests, lines: 1...5)
            field("Stories", "Trips, quirks, opinions, the dish you cook, the show you rewatch, what you're learning", $store.state.me.stories, lines: 2...10)
            field("Looking for", "What you hope to find", $store.state.me.lookingFor, lines: 1...3)
            field("Rather not talk about", "Optional", $store.state.me.avoid, lines: 1...3)
        }
        .card()
    }

    private var voice: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("How you like to sound").font(.system(size: 16, weight: .bold))
            Flow(spacing: 8) {
                ForEach(Me.styles, id: \.self) { style in
                    let on = store.state.me.style == style
                    Button {
                        store.state.me.style = style
                        Haptic.tap()
                    } label: {
                        Text(style).font(.system(size: 15, weight: .semibold)).foregroundColor(on ? .white : Theme.dim)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(Capsule().fill(on ? AnyShapeStyle(Theme.grad) : AnyShapeStyle(Theme.raised)))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .card()
    }

    private var claude: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Claude").font(.system(size: 20, weight: .bold, design: .rounded))
                Spacer()
                Chip(text: store.hasKey ? "Key saved" : "No key", color: store.hasKey ? Theme.mint : Theme.gold,
                     icon: store.hasKey ? "checkmark" : nil)
            }
            Text("With your own Anthropic API key, Claude reads her messages and screenshots and writes lines for her exact words, looking things up on the web when that helps. Without a key the app uses its built-in library.")
                .font(.subheadline).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)

            if store.hasKey {
                HStack(spacing: 10) {
                    QuietButton(title: checking ? "Checking…" : "Check key", icon: "checkmark.shield") {
                        guard !checking else { return }
                        checking = true
                        Task { @MainActor in
                            keyNote = await store.checkKey()
                            checking = false
                        }
                    }
                    QuietButton(title: "Remove", icon: "trash", color: Theme.ember) { confirmRemove = true }
                }
            } else {
                HStack(spacing: 8) {
                    SecureField("sk-ant-…", text: $keyDraft)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .font(.system(size: 16, design: .monospaced))
                        .padding(.horizontal, 12).padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.raised))
                    PasteButton(payloadType: String.self) { strings in
                        let text = strings.joined()
                        DispatchQueue.main.async { keyDraft = text }
                    }
                    .labelStyle(.iconOnly)
                    .buttonBorderShape(.capsule)
                    .tint(Theme.raised)
                }
                GradientButton(title: "Save key", icon: "key.fill") {
                    if store.setKey(keyDraft) {
                        keyDraft = ""
                        keyNote = Secrets.place(Keychain.claudeKey) == "keychain" ? "Saved in this iPhone's Keychain."
                            : "Saved inside Talker on this iPhone (locked with the phone, left out of backups)."
                        Haptic.success()
                        hideKeyboard()
                    } else {
                        keyNote = ClaudeKey.clean(keyDraft) == nil ? "That does not look like an Anthropic key. They start with sk-ant-."
                            : "The key could not be saved on this iPhone. Free up some storage and try again."
                        Haptic.warn()
                    }
                }
                Link(destination: URL(string: "https://platform.claude.com/settings/keys")!) {
                    Label("Create a key at platform.claude.com", systemImage: "arrow.up.right.square").font(.footnote)
                        .foregroundColor(Theme.sky)
                }
            }
            if !keyNote.isEmpty {
                Text(keyNote).font(.footnote).foregroundColor(.white.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
            }

            Divider().overlay(Theme.line)

            HStack {
                Text("Writer").font(.system(size: 16, weight: .semibold))
                Spacer()
                Menu {
                    ForEach(ClaudeModel.all, id: \.id) { m in
                        Button { model = m.id } label: {
                            if m.id == model { Label("\(m.name) · \(m.note)", systemImage: "checkmark") } else { Text("\(m.name) · \(m.note)") }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(ClaudeModel.named(model).name)
                        Image(systemName: "chevron.up.chevron.down").font(.system(size: 11, weight: .bold))
                    }
                    .font(.system(size: 15, weight: .semibold)).foregroundColor(Theme.ember)
                }
            }
            Toggle(isOn: $webSearch) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Look things up").font(.system(size: 16, weight: .semibold))
                    Text("A band, a show, a place for a date. Never her.").font(.footnote).foregroundColor(Theme.faint)
                }
            }
            .tint(Theme.ember)
            VStack(alignment: .leading, spacing: 5) {
                Text("WORKSPACE ID (OPTIONAL)").font(.system(size: 11, weight: .bold)).foregroundColor(Theme.faint).tracking(0.5)
                TextField("wrkspc_… only if Check key asks for it", text: $workspace)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().font(.system(size: 15, design: .monospaced))
            }
            if store.spentThisMonth > 0 {
                Text(String(format: "About $%.2f used this month (estimate from token counts).", store.spentThisMonth))
                    .font(.footnote).foregroundColor(Theme.faint)
            }
        }
        .card()
        .confirmationDialog("Remove the key from this iPhone?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Remove key", role: .destructive) {
                store.removeKey()
                keyNote = "Key removed."
            }
        }
    }

    private var privacy: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("What leaves this iPhone", systemImage: "lock.shield.fill").font(.system(size: 16, weight: .bold))
            Text("When you ask for lines with a key saved, this goes to Anthropic's API under your own key: About you, the notes on her profile, the chat you logged and any screenshots you attach. Nothing goes anywhere else, and Talker never searches for her as a person. Everything is stored only in this app on this iPhone; deleting a chat removes it.")
                .font(.footnote).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
            Text("She is a real person on the other side. The lines are a starting point: send the ones that sound like you, and change the rest.")
                .font(.footnote).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
        }
        .card()
    }
}
