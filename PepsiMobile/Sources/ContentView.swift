import SwiftUI

struct ContentView: View {
    @ObservedObject var client: PepsiClient
    @State private var showKeyboardBar = false
    @State private var textInput = ""
    @FocusState private var textFocused: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            ambientBackground.ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                    .padding(.bottom, 6)

                centerStage
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                if let approval = client.pendingApproval {
                    approvalCard(approval)
                        .padding(.horizontal, 18)
                        .padding(.bottom, 12)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                bottomDock
                    .padding(.horizontal, 18)
                    .padding(.bottom, 14)
            }
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.85), value: client.isRecording)
        .animation(.spring(response: 0.32, dampingFraction: 0.85), value: showKeyboardBar)
        .animation(.easeInOut(duration: 0.25), value: client.state)
        .onChange(of: client.focusKeyboard) { _, want in
            if want {
                showKeyboardBar = true
                textFocused = true
                client.focusKeyboard = false
            }
        }
        .sheet(item: $client.activeSheet) { sheet in
            switch sheet {
            case .history:
                HistorySheet(client: client)
                    .presentationDetents([.medium, .large])
                    .presentationCornerRadius(28)
            case .home:
                HomeSheet(client: client)
                    .presentationDetents([.medium, .large])
                    .presentationCornerRadius(28)
            case .settings:
                SettingsSheet(client: client)
                    .presentationDetents([.medium, .large])
                    .presentationCornerRadius(28)
            }
        }
    }

    // MARK: - Ambient Background
    private var ambientColor: Color {
        if client.isRecording { return Color(red: 1.0, green: 0.28, blue: 0.34) }
        if client.state == "thinking" || client.state == "transcribing" { return Color(red: 0.56, green: 0.42, blue: 1.0) }
        if client.isSpeaking { return Color(red: 0.20, green: 0.78, blue: 0.72) }
        return Color(red: 0.29, green: 0.56, blue: 1.0)
    }

    private var ambientBackground: some View {
        ZStack {
            (colorScheme == .dark ? Color(red: 0.05, green: 0.06, blue: 0.09) : Color(red: 0.96, green: 0.97, blue: 0.99))
            RadialGradient(
                colors: [ambientColor.opacity(colorScheme == .dark ? 0.28 : 0.16), .clear],
                center: .bottom,
                startRadius: 20,
                endRadius: 420
            )
            RadialGradient(
                colors: [Color(red: 0.35, green: 0.55, blue: 1.0).opacity(colorScheme == .dark ? 0.12 : 0.08), .clear],
                center: .topTrailing,
                startRadius: 10,
                endRadius: 340
            )
        }
    }

    // MARK: - Top Bar
    private var topBar: some View {
        HStack(spacing: 10) {
            glassCircleButton(icon: "clock.arrow.circlepath") {
                client.activeSheet = .history
            }

            Spacer()

            HStack(spacing: 7) {
                Circle()
                    .fill(statusDotColor)
                    .frame(width: 7, height: 7)
                Text(statusTitle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.8))

            Spacer()

            HStack(spacing: 8) {
                glassCircleButton(icon: "house.fill") {
                    client.activeSheet = .home
                }
                glassCircleButton(icon: "gearshape.fill") {
                    client.activeSheet = .settings
                }
            }
        }
    }

    private var statusDotColor: Color {
        if client.isRecording { return .red }
        if client.state == "thinking" || client.state == "transcribing" { return .purple }
        if client.connectionLabel == "Connecté" { return .green }
        return .orange
    }

    private var statusTitle: String {
        if client.isRecording { return "Écoute…" }
        if client.state == "transcribing" { return "Transcription…" }
        if client.state == "thinking" { return "Réflexion…" }
        if client.isSpeaking { return "Pepsi parle…" }
        return client.connectionLabel == "Connecté" ? "Pepsi" : client.connectionLabel
    }

    private func glassCircleButton(icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 40, height: 40)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.8))
        }
    }

    // MARK: - Center Stage
    @ViewBuilder
    private var centerStage: some View {
        let turn = client.currentTurnMessages
        if turn.isEmpty && !client.isRecording && client.state != "thinking" && client.state != "transcribing" {
            welcomeView
        } else {
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(turn) { msg in
                            turnRow(msg).id(msg.id)
                        }
                        if client.isRecording {
                            liveListeningCard.id("listening")
                        } else if client.state == "transcribing" || client.state == "thinking" {
                            liveThinkingCard.id("thinking")
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 16)
                }
                .onChange(of: turn.count) { _, _ in
                    if let last = turn.last {
                        withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
            }
        }
    }

    private var welcomeView: some View {
        VStack(spacing: 22) {
            Spacer()

            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.80, green: 0.91, blue: 1.0), Color(red: 0.44, green: 0.67, blue: 1.0)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 78, height: 78)
                    .shadow(color: Color(red: 0.35, green: 0.60, blue: 1.0).opacity(0.35), radius: 18, y: 8)
                Image("PepsiAvatar")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 66, height: 66)
            }

            VStack(spacing: 6) {
                Text("Salut Youssef")
                    .font(.title2.weight(.bold))
                Text("Appuie sur le micro pour parler à Pepsi")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                quickChip(icon: "lightbulb.fill", title: "Lampe", prompt: "Éteins la lampe")
                quickChip(icon: "gamecontroller.fill", title: "PlayStation 5", prompt: "Passe sur la PlayStation")
                quickChip(icon: "tram.fill", title: "Prochain T2", prompt: "Prochain tram T2")
                quickChip(icon: "bolt.fill", title: "Conso lampe", prompt: "Combien consomme ma lampe ?")
            }
            .padding(.horizontal, 22)
            .padding(.top, 4)

            if client.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Button {
                    client.activeSheet = .settings
                } label: {
                    Label("Configurer la clé API", systemImage: "key.fill")
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Color.accentColor.opacity(0.15), in: Capsule())
                }
                .padding(.top, 4)
            }

            Spacer()
        }
    }

    private func quickChip(icon: String, title: String, prompt: String) -> some View {
        Button {
            client.say(prompt)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.subheadline)
                    .foregroundStyle(.blue)
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.8)
            )
        }
    }

    private var liveListeningCard: some View {
        HStack(spacing: 12) {
            waveformBars(count: 11, color: .red)
            Text("Je t’écoute…")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.red.opacity(0.35), lineWidth: 1)
        )
    }

    private var liveThinkingCard: some View {
        HStack(spacing: 10) {
            ProgressView().tint(.purple)
            Text(client.state == "transcribing" ? "Transcription Gemini…" : (client.activeSteps.last?.title ?? "Pepsi réfléchit…"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    @ViewBuilder
    private func turnRow(_ m: ChatMessage) -> some View {
        switch m.role {
        case .user:
            Text(m.text)
                .font(.body)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(
                    LinearGradient(
                        colors: [Color(red: 0.22, green: 0.50, blue: 1.0), Color(red: 0.34, green: 0.38, blue: 0.96)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    in: RoundedRectangle(cornerRadius: 22, style: .continuous)
                )
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .trailing)

        case .agent:
            HStack(alignment: .top, spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color(red: 0.65, green: 0.82, blue: 1.0))
                        .frame(width: 28, height: 28)
                    Image("PepsiAvatar")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 24, height: 24)
                }
                .padding(.top, 2)

                Text(m.text)
                    .font(.body)
                    .lineSpacing(3)
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 13)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.8)
                    )
            }
            .frame(maxWidth: .infinity, alignment: .leading)

        case .trace:
            let tools = m.steps.filter { $0.phase == "tool" }.map(\.title).joined(separator: ", ")
            let dur = m.totalSeconds.map { String(format: " · %.1fs", $0) } ?? ""
            Label(tools.isEmpty ? "\(m.steps.count) étapes\(dur)" : "\(tools)\(dur)", systemImage: "sparkles")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.ultraThinMaterial, in: Capsule())

        case .notice:
            Label(m.text, systemImage: "bell.fill")
                .font(.footnote)
                .foregroundStyle(.orange)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))

        case .error:
            Label(m.text, systemImage: "exclamationmark.triangle.fill")
                .font(.footnote)
                .foregroundStyle(.red)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    // MARK: - Approval Card
    private func approvalCard(_ approval: PendingApproval) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(approval.call.isEmpty ? approval.text : approval.call, systemImage: "lock.shield.fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.orange)
            HStack(spacing: 10) {
                Button {
                    client.resolveApproval(true)
                } label: {
                    Text("Oui, exécuter")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Color.orange, in: Capsule())
                        .foregroundStyle(.white)
                }
                Button {
                    client.resolveApproval(false)
                } label: {
                    Text("Annuler")
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                        .foregroundStyle(.primary)
                }
            }
        }
        .padding(14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.45), lineWidth: 1)
        )
    }

    // MARK: - Bottom Dock
    @ViewBuilder
    private var bottomDock: some View {
        if showKeyboardBar {
            HStack(spacing: 10) {
                Button {
                    textFocused = false
                    showKeyboardBar = false
                } label: {
                    Image(systemName: "mic.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 42, height: 42)
                        .background(.ultraThinMaterial, in: Circle())
                }

                TextField("Demander à Pepsi…", text: $textInput)
                    .focused($textFocused)
                    .submitLabel(.send)
                    .onSubmit(sendTyped)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.8))

                Button(action: sendTyped) {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 42, height: 42)
                        .background(
                            textInput.trimmingCharacters(in: .whitespaces).isEmpty
                                ? Color.gray.opacity(0.4)
                                : Color.blue,
                            in: Circle()
                        )
                }
                .disabled(textInput.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        } else {
            HStack(spacing: 28) {
                Button {
                    client.startNewSession()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 52, height: 52)
                        .background(.ultraThinMaterial, in: Circle())
                        .overlay(Circle().strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.8))
                }
                .accessibilityLabel("Nouvelle conversation")

                Button {
                    client.toggleRecording()
                } label: {
                    ZStack {
                        if client.isRecording {
                            Circle()
                                .fill(Color.red.opacity(0.22))
                                .frame(width: 96 + CGFloat(client.audioPower) * 22, height: 96 + CGFloat(client.audioPower) * 22)
                                .animation(.easeOut(duration: 0.08), value: client.audioPower)
                        }
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: client.isRecording
                                        ? [Color(red: 1.0, green: 0.26, blue: 0.34), Color(red: 0.85, green: 0.14, blue: 0.25)]
                                        : [Color(red: 0.24, green: 0.54, blue: 1.0), Color(red: 0.45, green: 0.36, blue: 0.98)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 78, height: 78)
                            .shadow(color: (client.isRecording ? Color.red : Color.blue).opacity(0.42), radius: 16, y: 6)

                        Image(systemName: client.isRecording ? "stop.fill" : "mic.fill")
                            .font(.system(size: 30, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: 96, height: 96)
                .accessibilityLabel(client.isRecording ? "Arrêter l’écoute" : "Parler à Pepsi")

                if client.isSpeaking {
                    Button {
                        client.speaker.stop()
                    } label: {
                        Image(systemName: "speaker.slash.fill")
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(.orange)
                            .frame(width: 52, height: 52)
                            .background(.ultraThinMaterial, in: Circle())
                            .overlay(Circle().strokeBorder(Color.orange.opacity(0.35), lineWidth: 1))
                    }
                } else {
                    Button {
                        showKeyboardBar = true
                        textFocused = true
                    } label: {
                        Image(systemName: "keyboard")
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(.primary)
                            .frame(width: 52, height: 52)
                            .background(.ultraThinMaterial, in: Circle())
                            .overlay(Circle().strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.8))
                    }
                    .accessibilityLabel("Écrire à Pepsi")
                }
            }
        }
    }

    private func waveformBars(count: Int, color: Color) -> some View {
        HStack(spacing: 3.5) {
            ForEach(0..<count, id: \.self) { idx in
                let mid = Double(count - 1) / 2.0
                let weight = max(0.3, 1.0 - abs(Double(idx) - mid) * 0.14)
                let h = max(5, min(26, 5 + Double(client.audioPower) * 24 * weight))
                Capsule()
                    .fill(color)
                    .frame(width: 3.5, height: h)
            }
        }
        .frame(height: 28)
        .animation(.easeOut(duration: 0.08), value: client.audioPower)
    }

    private func sendTyped() {
        let trimmed = textInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        client.say(trimmed)
        textInput = ""
        textFocused = false
        showKeyboardBar = false
    }
}

// MARK: - Sheets (Historique + Quotidien, Maison, Réglages)
private struct HistorySheet: View {
    @ObservedObject var client: PepsiClient
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if !client.routines.isEmpty {
                    Section("Routines & Rappels") {
                        ForEach(client.routines) { r in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(r.title).font(.subheadline.weight(.semibold))
                                if let d = r.nextRun {
                                    Text(d.formatted(date: .abbreviated, time: .shortened))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }

                ForEach(client.lists.keys.sorted(), id: \.self) { name in
                    if let items = client.lists[name], !items.isEmpty {
                        Section("Liste · \(name)") {
                            ForEach(items, id: \.self) { Text($0) }
                        }
                    }
                }

                Section("Historique synchronisé") {
                    if client.messages.isEmpty {
                        Text("Aucun échange enregistré").foregroundStyle(.secondary)
                    }
                    ForEach(client.messages.filter { $0.role == .user || $0.role == .agent }) { m in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(m.role == .user ? "Moi" : "Pepsi")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(m.role == .user ? .blue : .secondary)
                            Text(m.text).font(.subheadline)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            .navigationTitle("Historique")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fermer") { dismiss() }
                }
            }
            .refreshable { await client.syncAll() }
            .task { await client.syncAll() }
        }
    }
}

private struct HomeSheet: View {
    @ObservedObject var client: PepsiClient
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Prises & Interrupteurs (eWeLink)") {
                    if client.ewelinkDevices.isEmpty {
                        Text("Aucun appareil détecté").foregroundStyle(.secondary)
                    }
                    ForEach(client.ewelinkDevices) { dev in
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(dev.name).font(.headline)
                                HStack(spacing: 8) {
                                    Text(dev.online ? (dev.powerState == "on" ? "Allumé" : "Éteint") : "Hors ligne")
                                        .font(.caption)
                                        .foregroundStyle(dev.powerState == "on" ? .green : .secondary)
                                    if let w = dev.powerW {
                                        Text(String(format: "%.1f W", w))
                                            .font(.caption.monospacedDigit())
                                            .foregroundStyle(.orange)
                                    }
                                }
                            }
                            Spacer()
                            Button(dev.powerState == "on" ? "Éteindre" : "Allumer") {
                                Task { await client.controlDevice(device: dev.name, action: dev.powerState == "on" ? "off" : "on") }
                            }
                            .buttonStyle(.borderedProminent)
                            .buttonBorderShape(.capsule)
                            .tint(dev.powerState == "on" ? .gray : .green)
                            .controlSize(.small)
                        }
                    }
                }

                Section("TV Samsung & PlayStation 5") {
                    if let tv = client.tvState {
                        LabeledContent("État", value: tv.power == "on" ? "Allumée" : "Éteinte")
                        if let inp = tv.inputName ?? tv.inputId {
                            LabeledContent("Entrée active", value: inp)
                        }
                        if let vol = tv.volume {
                            LabeledContent("Volume", value: "\(vol) %")
                        }
                    }
                    HStack(spacing: 8) {
                        Button("TV On") { Task { await client.controlDevice(device: "tv", action: "on") } }
                        Button("TV Off") { Task { await client.controlDevice(device: "tv", action: "off") } }
                        Button("PS5") { Task { await client.controlDevice(device: "playstation", action: "on") } }
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)

                    HStack(spacing: 8) {
                        Button("Vol -") { Task { await client.controlDevice(device: "tv", action: "volume_down") } }
                        Button("Mute") { Task { await client.controlDevice(device: "tv", action: "mute") } }
                        Button("Vol +") { Task { await client.controlDevice(device: "tv", action: "volume_up") } }
                        Button("Netflix") { Task { await client.controlDevice(device: "tv", action: "launch_app", value: "netflix") } }
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
                }

                if !client.scenes.isEmpty {
                    Section("Scènes") {
                        HStack(spacing: 8) {
                            ForEach(client.scenes, id: \.self) { sc in
                                Button(sc.capitalized) {
                                    client.say("Lance la scène \(sc)")
                                    dismiss()
                                }
                                .buttonStyle(.borderedProminent)
                                .buttonBorderShape(.capsule)
                                .controlSize(.small)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Maison")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fermer") { dismiss() }
                }
            }
            .refreshable { await client.refreshDevices() }
            .task { await client.refreshDevices() }
        }
    }
}

private struct SettingsSheet: View {
    @ObservedObject var client: PepsiClient
    @Environment(\.dismiss) private var dismiss
    @State private var urlDraft = ""
    @State private var keyDraft = ""
    @State private var testStatus = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Serveur Pepsi (VPS)") {
                    TextField("URL", text: $urlDraft)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    SecureField("Clé API iPhone (Keychain)", text: $keyDraft)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    Button("Enregistrer & reconnecter") {
                        client.serverURL = urlDraft
                        client.apiKey = keyDraft
                        client.reconnect()
                    }
                    Button("Tester la connexion") {
                        Task { testStatus = await client.testConnection() }
                    }
                    if !testStatus.isEmpty {
                        Text(testStatus).font(.caption).foregroundStyle(.secondary)
                    }
                }

                Section("Voix & Langue") {
                    Picker("Langue", selection: $client.speechLang) {
                        Text("Auto (FR / EN)").tag("auto")
                        Text("Français").tag("fr")
                        Text("English").tag("en")
                    }
                    Toggle("Répondre à voix haute (iOS)", isOn: $client.voiceEnabled)
                    Button("Tester la voix") {
                        client.speaker.speak("Salut, je suis Pepsi sur ton iPhone.", lang: "fr")
                    }
                }
            }
            .navigationTitle("Réglages")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fermer") { dismiss() }
                }
            }
            .onAppear {
                urlDraft = client.serverURL
                keyDraft = client.apiKey
            }
        }
    }
}
