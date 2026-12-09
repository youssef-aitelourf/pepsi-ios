import Foundation
import SwiftUI
import UIKit
import UserNotifications

struct ActionStep: Identifiable, Equatable {
    let id = UUID()
    let phase: String
    let title: String
    let detail: String
    var elapsed: Double?
    var done: Bool
}

struct ChatMessage: Identifiable {
    enum Role { case user, agent, trace, notice, error }
    let id = UUID()
    let role: Role
    let text: String
    let steps: [ActionStep]
    let totalSeconds: Double?

    init(role: Role, text: String, steps: [ActionStep] = [], totalSeconds: Double? = nil) {
        self.role = role
        self.text = text
        self.steps = steps
        self.totalSeconds = totalSeconds
    }
}

struct PendingApproval: Equatable {
    let text: String
    let call: String
}

struct EWeLinkDevice: Identifiable {
    let id: String
    let name: String
    let online: Bool
    let powerState: String
    let powerW: Double?
}

struct TVState {
    let power: String
    let volume: Int?
    let inputName: String?
    let inputId: String?
}

struct RoutineItem: Identifiable {
    let id: String
    let title: String
    let kind: String
    let nextRun: Date?
    let repeatSpec: String
}

@MainActor
final class PepsiClient: ObservableObject {
    static let shared = PepsiClient()

    @Published var serverURL: String {
        didSet { UserDefaults.standard.set(serverURL, forKey: "pepsi.serverURL") }
    }
    @Published var apiKey: String {
        didSet { KeychainStore.save(apiKey, account: "apiKey") }
    }
    @Published var speechLang: String {
        didSet { UserDefaults.standard.set(speechLang, forKey: "pepsi.speechLang") }
    }
    @Published var voiceEnabled: Bool {
        didSet { UserDefaults.standard.set(voiceEnabled, forKey: "pepsi.voiceEnabled") }
    }

    @Published var state = "offline"
    @Published var connectionLabel = "Non configuré"
    @Published var isRecording = false
    @Published var isSpeaking = false
    @Published var audioPower: Float = 0
    @Published var messages: [ChatMessage] = []
    @Published var sessionStartIndex: Int = 0
    @Published var activeSteps: [ActionStep] = []
    @Published var pendingApproval: PendingApproval?
    @Published var activeSheet: ActiveSheet?
    @Published var focusKeyboard: Bool = false

    enum ActiveSheet: Identifiable {
        case history, home, settings
        var id: Int { hashValue }
    }

    var currentTurnMessages: [ChatMessage] {
        guard sessionStartIndex < messages.count else { return [] }
        return Array(messages[sessionStartIndex...])
    }

    func startNewSession() {
        speaker.stop()
        pendingApproval = nil
        sessionStartIndex = messages.count
    }
    @Published var ewelinkDevices: [EWeLinkDevice] = []
    @Published var tvState: TVState?
    @Published var lists: [String: [String]] = [:]
    @Published var routines: [RoutineItem] = []
    @Published var scenes: [String] = []

    let recorder = IOSAudioRecorder()
    let speaker = IOSSpeaker()
    private var socket: URLSessionWebSocketTask?
    private var connectTask: Task<Void, Never>?

    private init() {
        serverURL = UserDefaults.standard.string(forKey: "pepsi.serverURL") ?? "https://pepsi.contabo.youssef-aitelourf.com"
        apiKey = KeychainStore.load(account: "apiKey") ?? ""
        speechLang = UserDefaults.standard.string(forKey: "pepsi.speechLang") ?? "auto"
        voiceEnabled = UserDefaults.standard.object(forKey: "pepsi.voiceEnabled") as? Bool ?? true

        recorder.onPower = { [weak self] p in self?.audioPower = p }
        recorder.onAutoStop = { [weak self] shouldSend in
            guard let self else { return }
            if shouldSend { self.stopAndSendRecording() } else { self.cancelRecording() }
        }
        speaker.onSpeakingChanged = { [weak self] spk in self?.isSpeaking = spk }
    }

    var baseHTTP: String {
        let t = serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.hasSuffix("/") ? String(t.dropLast()) : t
    }

    var baseWS: String {
        if baseHTTP.hasPrefix("https://") { return "wss://" + baseHTTP.dropFirst(8) }
        if baseHTTP.hasPrefix("http://") { return "ws://" + baseHTTP.dropFirst(7) }
        return "wss://" + baseHTTP
    }

    func start() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        reconnect()
    }

    func reconnect() {
        connectTask?.cancel()
        socket?.cancel(with: .goingAway, reason: nil)
        socket = nil
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            state = "offline"
            connectionLabel = "Entre ta clé API dans Réglages"
            return
        }
        connectTask = Task { await connectLoop() }
    }

    private func connectLoop() async {
        while !Task.isCancelled {
            let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty, let url = URL(string: baseWS + "/events") else {
                connectionLabel = "URL ou clé invalide"
                return
            }
            var req = URLRequest(url: url)
            req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
            req.setValue("iphone", forHTTPHeaderField: "X-Pepsi-Client")
            let ws = URLSession.shared.webSocketTask(with: req)
            socket = ws
            ws.resume()
            connectionLabel = "Connexion…"
            do {
                while !Task.isCancelled {
                    let msg = try await ws.receive()
                    if case .string(let s) = msg { handleEvent(s) }
                    if connectionLabel != "Connecté" {
                        connectionLabel = "Connecté"
                        Task { await syncAll() }
                        Task { await refreshDevices() }
                    }
                }
            } catch {
                if Task.isCancelled { break }
                state = "offline"
                connectionLabel = "Reconnexion…"
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
    }

    private func handleEvent(_ json: String) {
        guard let data = json.data(using: .utf8),
              let e = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = e["type"] as? String else { return }
        switch type {
        case "state":
            state = e["state"] as? String ?? state
            if state == "thinking" { activeSteps.removeAll() }
        case "activity":
            handleActivity(e)
        case "transcript":
            let text = e["text"] as? String ?? ""
            let role: ChatMessage.Role = (e["role"] as? String) == "user" ? .user : .agent
            if role == .agent {
                commitTrace(seconds: e["seconds"] as? Double)
                pendingApproval = nil
                if voiceEnabled { speaker.speak(text, lang: e["lang"] as? String) }
                Task { await syncAll() }
            }
            messages.append(ChatMessage(role: role, text: text))
        case "notice":
            let txt = e["text"] as? String ?? ""
            messages.append(ChatMessage(role: .notice, text: txt))
            if !txt.isEmpty && !txt.hasPrefix("(") {
                postLocalNotification(title: "Pepsi", body: txt)
                if voiceEnabled { speaker.speak(txt, lang: e["lang"] as? String) }
            }
        case "approval":
            commitTrace(seconds: nil)
            let txt = e["text"] as? String ?? ""
            let call = e["call"] as? String ?? ""
            pendingApproval = PendingApproval(text: txt, call: call)
            messages.append(ChatMessage(role: .notice, text: "🔒 \(txt)"))
            if voiceEnabled { speaker.speak(txt, lang: e["lang"] as? String) }
        case "error":
            commitTrace(seconds: nil)
            messages.append(ChatMessage(role: .error, text: e["text"] as? String ?? "Erreur"))
        default:
            break
        }
        if messages.count > 150 { messages.removeFirst(messages.count - 150) }
    }

    private func handleActivity(_ e: [String: Any]) {
        let phase = e["phase"] as? String ?? ""
        switch phase {
        case "llm":
            let detail = e["detail"] as? String ?? "Réflexion…"
            activeSteps.append(ActionStep(phase: "llm", title: detail, detail: "", elapsed: nil, done: false))
        case "llm_done":
            if let i = activeSteps.lastIndex(where: { $0.phase == "llm" && !$0.done }) {
                activeSteps[i].done = true
                activeSteps[i].elapsed = e["elapsed"] as? Double
            }
        case "tool_start":
            activeSteps.append(ActionStep(phase: "tool", title: e["name"] as? String ?? "tool", detail: e["detail"] as? String ?? "", elapsed: nil, done: false))
        case "tool_done":
            let n = e["name"] as? String ?? ""
            if let i = activeSteps.lastIndex(where: { $0.phase == "tool" && $0.title == n && !$0.done }) {
                activeSteps[i].done = true
                activeSteps[i].elapsed = e["elapsed"] as? Double
            }
        default:
            break
        }
    }

    private func commitTrace(seconds: Double?) {
        guard !activeSteps.isEmpty else { return }
        let done = activeSteps.map { var s = $0; s.done = true; return s }
        messages.append(ChatMessage(role: .trace, text: "", steps: done, totalSeconds: seconds))
        activeSteps.removeAll()
    }

    // MARK: Voice capture
    func toggleRecording() {
        if isRecording {
            stopAndSendRecording()
        } else {
            Task { await startRecording() }
        }
    }

    func startRecording() async {
        speaker.stop()
        let ok = await recorder.requestPermission()
        guard ok else {
            messages.append(ChatMessage(role: .error, text: "Permission micro refusée dans Réglages iOS."))
            return
        }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        do {
            try recorder.start(autoStop: true)
            isRecording = true
        } catch {
            messages.append(ChatMessage(role: .error, text: "Erreur micro : \(error.localizedDescription)"))
        }
    }

    func stopAndSendRecording() {
        guard isRecording else { return }
        isRecording = false
        let (wav, hasSpeech, _) = recorder.stop()
        guard hasSpeech, !wav.isEmpty else {
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            return
        }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        var payload: [String: Any] = [
            "cmd": "say_audio",
            "source": "voice",
            "audio_b64": wav.base64EncodedString(),
        ]
        if speechLang == "fr" || speechLang == "en" { payload["lang"] = speechLang }
        sendWS(payload)
    }

    func cancelRecording() {
        recorder.cancel()
        isRecording = false
    }

    // MARK: Commands & REST API
    func say(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        speaker.stop()
        var payload: [String: Any] = ["cmd": "say", "text": t]
        if speechLang == "fr" || speechLang == "en" { payload["lang"] = speechLang }
        sendWS(payload)
    }

    func resolveApproval(_ approve: Bool) {
        pendingApproval = nil
        sendWS(["cmd": "approve", "approve": approve, "lang": speechLang == "en" ? "en" : "fr"])
    }

    func sendWS(_ obj: [String: Any]) {
        guard let d = try? JSONSerialization.data(withJSONObject: obj),
              let s = String(data: d, encoding: .utf8) else { return }
        socket?.send(.string(s)) { _ in }
    }

    private func api(_ path: String, method: String = "GET", body: [String: Any]? = nil) async -> [String: Any]? {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, let url = URL(string: baseHTTP + path) else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 15)
        req.httpMethod = method
        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        }
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    func syncAll() async {
        guard let d = await api("/sync?n=25") else { return }
        if messages.isEmpty, let hist = d["history"] as? [[String: Any]] {
            var out: [ChatMessage] = []
            for rec in hist {
                if let u = rec["user"] as? String, !u.isEmpty { out.append(ChatMessage(role: .user, text: u)) }
                if let a = rec["answer"] as? String, !a.isEmpty { out.append(ChatMessage(role: .agent, text: a)) }
            }
            messages = out
            sessionStartIndex = out.count
        }
        if let p = d["pending"] as? [String: Any], let call = p["call"] as? String, !call.isEmpty {
            pendingApproval = PendingApproval(text: "Confirmation : \(call)", call: call)
        }
        if let rawLists = d["lists"] as? [String: [String]] {
            lists = rawLists
        }
        if let rawRoutines = d["routines"] as? [[String: Any]] {
            routines = rawRoutines.map { r in
                let ts = r["next_run"] as? Double
                return RoutineItem(
                    id: r["id"] as? String ?? UUID().uuidString,
                    title: r["title"] as? String ?? "Routine",
                    kind: r["kind"] as? String ?? "reminder",
                    nextRun: ts.map { Date(timeIntervalSince1970: $0) },
                    repeatSpec: r["repeat"] as? String ?? ""
                )
            }
            scheduleLocalNotifications(for: routines)
        }
        if let rawScenes = d["scenes"] as? [String: Any] {
            scenes = rawScenes.keys.sorted()
        }
    }

    func refreshDevices() async {
        guard let d = await api("/devices") else { return }
        if let ew = d["ewelink"] as? [String: Any], let arr = ew["devices"] as? [[String: Any]] {
            ewelinkDevices = arr.map { item in
                EWeLinkDevice(
                    id: item["id"] as? String ?? UUID().uuidString,
                    name: item["name"] as? String ?? "Prise",
                    online: item["online"] as? Bool ?? false,
                    powerState: item["power_state"] as? String ?? "off",
                    powerW: item["power_w"] as? Double
                )
            }
        }
        if let st = d["smartthings"] as? [String: Any], let tv = st["tv"] as? [String: Any] {
            tvState = TVState(
                power: tv["power"] as? String ?? "off",
                volume: tv["volume"] as? Int,
                inputName: tv["input_name"] as? String,
                inputId: tv["input_id"] as? String
            )
        }
    }

    func controlDevice(device: String, action: String, value: String = "") async {
        _ = await api("/devices/control", method: "POST", body: ["device": device, "action": action, "value": value])
        try? await Task.sleep(nanoseconds: 500_000_000)
        await refreshDevices()
    }

    func testConnection() async -> String {
        guard let d = await api("/state") else { return "Échec : vérifie l’URL ou ta clé API." }
        return "Connecté (état : \(d["state"] as? String ?? "ok"))"
    }

    private func postLocalNotification(title: String, body: String) {
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        c.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil))
    }

    private func scheduleLocalNotifications(for items: [RoutineItem]) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        let now = Date()
        for r in items {
            guard let due = r.nextRun, due > now, due.timeIntervalSince(now) < 86400 * 7 else { continue }
            let c = UNMutableNotificationContent()
            c.title = "Pepsi — Rappel"
            c.body = r.title
            c.sound = .default
            let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: due)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            center.add(UNNotificationRequest(identifier: "pepsi-routine-\(r.id)", content: c, trigger: trigger))
        }
    }
}
