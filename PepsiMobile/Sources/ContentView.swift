import SwiftUI

struct ContentView: View {
    @ObservedObject var client: PepsiClient

    var body: some View {
        TabView {
            AssistantTab(client: client)
                .tabItem { Label("Pepsi", systemImage: "waveform.circle.fill") }

            HomeTab(client: client)
                .tabItem { Label("Maison", systemImage: "house.fill") }

            DailyTab(client: client)
                .tabItem { Label("Quotidien", systemImage: "checklist") }

            SettingsTab(client: client)
                .tabItem { Label("Réglages", systemImage: "gearshape.fill") }
        }
    }
}

private struct AssistantTab: View {
    @ObservedObject var client: PepsiClient
    @State private var input = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 10) {
                            ForEach(client.messages) { msg in
                                messageRow(msg).id(msg.id)
                            }
                            if client.state == "thinking" || client.state == "transcribing" {
                                HStack(spacing: 8) {
                                    ProgressView()
                                    Text(client.state == "transcribing" ? "Transcription…" : (client.activeSteps.last?.title ?? "Pepsi réfléchit…"))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                                .id("live")
                            }
                        }
                        .padding()
                    }
                    .onChange(of: client.messages.count) { _, _ in
                        if let last = client.messages.last { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }

                if let approval = client.pendingApproval {
                    VStack(alignment: .leading, spacing: 8) {
                        Label(approval.call.isEmpty ? approval.text : approval.call, systemImage: "lock.shield")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.orange)
                        HStack {
                            Button("Oui, exécuter") { client.resolveApproval(true) }
                                .buttonStyle(.borderedProminent)
                            Button("Annuler") { client.resolveApproval(false) }
                                .buttonStyle(.bordered)
                        }
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.orange.opacity(0.12))
                }

                Divider()

                VStack(spacing: 12) {
                    if client.isRecording {
                        HStack(spacing: 4) {
                            ForEach(0..<9, id: \.self) { idx in
                                let weight: CGFloat = 1.0 - abs(CGFloat(idx) - 4.0) * 0.14
                                let h = max(6, min(32, 6 + CGFloat(client.audioPower) * 28 * weight))
                                Capsule().fill(Color.red).frame(width: 4, height: h)
                            }
                        }
                        .frame(height: 34)
                        .animation(.easeOut(duration: 0.08), value: client.audioPower)
                    }

                    HStack(spacing: 10) {
                        TextField("Écrire à Pepsi…", text: $input)
                            .textFieldStyle(.roundedBorder)
                            .submitLabel(.send)
                            .onSubmit(sendText)

                        if !input.trimmingCharacters(in: .whitespaces).isEmpty {
                            Button(action: sendText) {
                                Image(systemName: "arrow.up.circle.fill").font(.title2)
                            }
                        } else {
                            Button { client.toggleRecording() } label: {
                                Image(systemName: client.isRecording ? "stop.circle.fill" : "mic.circle.fill")
                                    .font(.system(size: 44))
                                    .foregroundStyle(client.isRecording ? .red : .accentColor)
                            }
                        }
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 10)
                    .padding(.top, 8)
                }
                .background(.ultraThinMaterial)
            }
            .navigationTitle("Pepsi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(client.connectionLabel == "Connecté" ? .green : .orange)
                            .frame(width: 8, height: 8)
                        Text(client.connectionLabel).font(.caption).foregroundStyle(.secondary)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if client.isSpeaking {
                        Button { client.speaker.stop() } label: { Image(systemName: "speaker.slash.fill") }
                    }
                }
            }
        }
    }

    private func sendText() {
        client.say(input)
        input = ""
    }

    @ViewBuilder
    private func messageRow(_ m: ChatMessage) -> some View {
        switch m.role {
        case .user:
            Text(m.text)
                .padding(10)
                .background(Color.accentColor.opacity(0.16), in: RoundedRectangle(cornerRadius: 12))
                .frame(maxWidth: .infinity, alignment: .trailing)
        case .agent:
            Text(m.text)
                .padding(10)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
                .frame(maxWidth: .infinity, alignment: .leading)
        case .trace:
            let tools = m.steps.filter { $0.phase == "tool" }.map(\.title).joined(separator: ", ")
            let dur = m.totalSeconds.map { String(format: " · %.1fs", $0) } ?? ""
            Label(tools.isEmpty ? "\(m.steps.count) étapes\(dur)" : "\(tools)\(dur)", systemImage: "bolt.horizontal.circle")
                .font(.caption2)
                .foregroundStyle(.secondary)
        case .notice:
            Label(m.text, systemImage: "bell.fill").font(.caption).foregroundStyle(.orange)
        case .error:
            Label(m.text, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.red)
        }
    }
}

private struct HomeTab: View {
    @ObservedObject var client: PepsiClient

    var body: some View {
        NavigationStack {
            List {
                Section("Prises & Interrupteurs (eWeLink)") {
                    if client.ewelinkDevices.isEmpty {
                        Text("Aucun appareil détecté").foregroundStyle(.secondary)
                    }
                    ForEach(client.ewelinkDevices) { dev in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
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
                            .tint(dev.powerState == "on" ? .gray : .green)
                            .controlSize(.small)
                        }
                    }
                }

                Section("TV Samsung & PlayStation 5 (SmartThings)") {
                    if let tv = client.tvState {
                        LabeledContent("État", value: tv.power == "on" ? "Allumée" : "Éteinte")
                        if let inp = tv.inputName ?? tv.inputId {
                            LabeledContent("Entrée active", value: inp)
                        }
                        if let vol = tv.volume {
                            LabeledContent("Volume", value: "\(vol) %")
                        }
                    }
                    HStack(spacing: 10) {
                        Button("TV On") { Task { await client.controlDevice(device: "tv", action: "on") } }
                        Button("TV Off") { Task { await client.controlDevice(device: "tv", action: "off") } }
                        Button("PS5 (HDMI1)") { Task { await client.controlDevice(device: "playstation", action: "on") } }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    HStack(spacing: 10) {
                        Button("Vol -") { Task { await client.controlDevice(device: "tv", action: "volume_down") } }
                        Button("Mute") { Task { await client.controlDevice(device: "tv", action: "mute") } }
                        Button("Vol +") { Task { await client.controlDevice(device: "tv", action: "volume_up") } }
                        Button("Netflix") { Task { await client.controlDevice(device: "tv", action: "launch_app", value: "netflix") } }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                if !client.scenes.isEmpty {
                    Section("Scènes rapides") {
                        HStack(spacing: 10) {
                            ForEach(client.scenes, id: \.self) { sc in
                                Button(sc.capitalized) { client.say("Lance la scène \(sc)") }
                                    .buttonStyle(.borderedProminent)
                                    .controlSize(.small)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Maison")
            .refreshable { await client.refreshDevices() }
            .task { await client.refreshDevices() }
        }
    }
}

private struct DailyTab: View {
    @ObservedObject var client: PepsiClient

    var body: some View {
        NavigationStack {
            List {
                Section("Routines & Rappels") {
                    if client.routines.isEmpty {
                        Text("Aucune routine planifiée").foregroundStyle(.secondary)
                    }
                    ForEach(client.routines) { r in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.title).font(.headline)
                            HStack {
                                Text(r.kind).font(.caption).foregroundStyle(.secondary)
                                if let d = r.nextRun {
                                    Text("· \(d.formatted(date: .abbreviated, time: .shortened))")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }

                ForEach(client.lists.keys.sorted(), id: \.self) { name in
                    Section("Liste : \(name)") {
                        ForEach(client.lists[name] ?? [], id: \.self) { item in
                            Text(item)
                        }
                    }
                }
            }
            .navigationTitle("Quotidien")
            .refreshable { await client.syncAll() }
            .task { await client.syncAll() }
        }
    }
}

private struct SettingsTab: View {
    @ObservedObject var client: PepsiClient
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
                    Toggle("Répondre à voix haute (voix iOS)", isOn: $client.voiceEnabled)
                    Button("Tester la voix") {
                        client.speaker.speak("Salut, je suis Pepsi sur ton iPhone.", lang: "fr")
                    }
                }
            }
            .navigationTitle("Réglages")
            .onAppear {
                urlDraft = client.serverURL
                keyDraft = client.apiKey
            }
        }
    }
}
