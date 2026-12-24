import SwiftUI
import WebKit
import UIKit

struct PiRPCError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// Invisible WKWebView that runs the existing Web client logic (Scheme A).
/// The native SwiftUI tree observes RelayChatStore; this view only hosts the JS engine.
struct RelayEngineView: UIViewRepresentable {
    let store: RelayChatStore

    func makeCoordinator() -> RelayEngineController {
        RelayEngineController(store: store)
    }

    func makeUIView(context: Context) -> WKWebView {
        context.coordinator.makeWebView()
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    static func dismantleUIView(_ uiView: WKWebView, coordinator: RelayEngineController) {
        coordinator.teardown()
    }
}

final class RelayEngineController: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    private weak var store: RelayChatStore?
    private var webView: WKWebView?
    private var isReady = false
    private var pendingCommands: [[String: Any]] = []
    private var pendingRPC: [String: (Result<Any?, Error>) -> Void] = [:]

    init(store: RelayChatStore) {
        self.store = store
    }

    func makeWebView() -> WKWebView {
        let contentController = WKUserContentController()
        contentController.add(self, name: "piEngine")

        let configuration = WKWebViewConfiguration()
        configuration.userContentController = contentController
        configuration.websiteDataStore = .default()

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = self
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        self.webView = webView
        store?.engine = self
        loadEngine(into: webView)
        return webView
    }

    private func loadEngine(into webView: WKWebView) {
        if let url = Bundle.main.url(forResource: "native", withExtension: "html", subdirectory: "Web/native-engine") {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        } else if let url = Bundle.main.url(forResource: "native", withExtension: "html") {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        } else {
            webView.loadHTMLString(
                "<html><body style='background:#111;color:#fff;font-family:-apple-system;padding:24px'>Missing native-engine/native.html</body></html>",
                baseURL: nil
            )
        }
    }

    func teardown() {
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "piEngine")
        webView?.navigationDelegate = nil
        webView = nil
        store?.engine = nil
        let callbacks = pendingRPC
        pendingRPC.removeAll()
        for callback in callbacks.values {
            callback(.failure(PiRPCError(message: "Engine stopped")))
        }
    }

    func connect(url: String, token: String) {
        command(["type": "connect", "url": url, "token": token])
    }

    func selectRoom(_ roomId: String) {
        command(["type": "selectRoom", "roomId": roomId])
    }

    func send(_ text: String) {
        command(["type": "send", "text": text])
    }

    func setDraft(_ text: String) {
        command(["type": "setDraft", "text": text])
    }

    func abort() {
        command(["type": "abort"])
    }

    func reconnect() {
        command(["type": "reconnect"])
    }

    func loadEarlier() {
        command(["type": "loadEarlier"])
    }

    func refreshSessions() {
        command(["type": "refreshSessions"])
    }

    func logout() {
        command(["type": "logout"])
    }

    func enableIdentity(adminToken: String) {
        command(["type": "enableIdentity", "adminToken": adminToken])
    }

    func retryIdentity() {
        command(["type": "retryIdentity"])
    }

    func rpc(method: String, args: [String: Any] = [:], completion: @escaping (Result<Any?, Error>) -> Void) {
        let id = UUID().uuidString
        pendingRPC[id] = completion
        command(["type": "rpc", "id": id, "method": method, "args": args])
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in
            guard let self, let callback = self.pendingRPC.removeValue(forKey: id) else { return }
            callback(.failure(PiRPCError(message: "Request timed out")))
        }
    }

    private func completeRPC(id: String, result: Result<Any?, Error>) {
        guard let callback = pendingRPC.removeValue(forKey: id) else { return }
        callback(result)
    }

    func dialogAnswer(dialogId: String, answer: [String: Any]) {
        var cmd: [String: Any] = ["type": "dialogAnswer", "dialogId": dialogId]
        cmd["answer"] = answer
        command(cmd)
    }

    private func command(_ payload: [String: Any]) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if self.isReady {
                self.evaluate(payload)
            } else {
                self.pendingCommands.append(payload)
            }
        }
    }

    private func evaluate(_ payload: [String: Any]) {
        guard let webView else { return }
        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: []),
              let json = String(data: data, encoding: .utf8) else { return }
        let script = "window.__piNative && window.__piNative.command(\(json));"
        webView.evaluateJavaScript(script) { _, error in
            if let error {
                DispatchQueue.main.async { [weak self] in
                    self?.store?.connectionError = "Engine command failed: \(error.localizedDescription)"
                }
            }
        }
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any],
              let type = body["type"] as? String else { return }
        switch type {
        case "ready":
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.isReady = true
                let queued = self.pendingCommands
                self.pendingCommands = []
                for payload in queued {
                    self.evaluate(payload)
                }
                self.store?.engineDidBecomeReady()
            }
        case "state":
            guard let json = body["json"] as? String else { return }
            DispatchQueue.main.async { [weak self] in
                self?.store?.apply(json: json)
            }
        case "rpc_result":
            guard let id = body["id"] as? String else { return }
            let ok = body["ok"] as? Bool ?? false
            if ok {
                DispatchQueue.main.async { [weak self] in
                    self?.completeRPC(id: id, result: .success(body["data"]))
                }
            } else {
                let message = body["error"] as? String ?? "Request failed"
                DispatchQueue.main.async { [weak self] in
                    self?.completeRPC(id: id, result: .failure(PiRPCError(message: message)))
                }
            }
        case "command_ok":
            break
        case "command_error", "bridge_error":
            if let message = body["message"] as? String, !message.isEmpty {
                DispatchQueue.main.async { [weak self] in
                    self?.store?.connectionError = message
                }
            }
        default:
            break
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        DispatchQueue.main.async { [weak self] in
            self?.store?.connectionError = "Engine load failed: \(error.localizedDescription)"
        }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        DispatchQueue.main.async { [weak self] in
            self?.store?.connectionError = "Engine load failed: \(error.localizedDescription)"
        }
    }
}

struct ConnectionSheetView: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var url: String = ""
    @State private var token: String = ""
    @State private var adminToken: String = ""
    @State private var localError: String = ""

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .center) {
                    Text("Connection")
                        .font(.system(size: PiTokens.fontSizeXl, weight: .bold))
                        .foregroundColor(colors.ink)
                    Spacer()
                    Button("Done") { dismiss() }
                        .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                        .foregroundColor(colors.ink)
                }
                .padding(.top, 8)

                Text("The native views are rendered by SwiftUI; connection, rooms, transcript and tools are driven by the existing Pi-Remote Web logic running in the hidden WKWebView.")
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.muted)
                    .lineSpacing(3)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Relay URL")
                        .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                        .foregroundColor(colors.muted)
                    TextField("wss://relay.example.com/", text: $url)
                        .font(.system(size: PiTokens.fontSizeMd))
                        .foregroundColor(colors.ink)
                        .textInputAutocapitalization(.never)
                        .disableAutocorrection(true)
                        .keyboardType(.URL)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .background(colors.surface)
                        .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Viewer token")
                        .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                        .foregroundColor(colors.muted)
                    SecureField(store.hasSavedConnection ? "Leave empty to reuse saved token" : "Viewer token", text: $token)
                        .font(.system(size: PiTokens.fontSizeMd))
                        .foregroundColor(colors.ink)
                        .textInputAutocapitalization(.never)
                        .disableAutocorrection(true)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .background(colors.surface)
                        .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                    if store.hasSavedConnection {
                        Text("Saved token is kept in this iPhone's Keychain.")
                            .font(.system(size: PiTokens.fontSizeXs))
                            .foregroundColor(colors.muted)
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Admin token (optional)")
                        .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                        .foregroundColor(colors.muted)
                    SecureField("Needed once to enable viewer identity", text: $adminToken)
                        .font(.system(size: PiTokens.fontSizeMd))
                        .foregroundColor(colors.ink)
                        .textInputAutocapitalization(.never)
                        .disableAutocorrection(true)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .background(colors.surface)
                        .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                    Text("Only needed once on this iPhone to register a viewer identity for encrypted sessions. Leave empty if already enabled or if the relay has no encryption.")
                        .font(.system(size: PiTokens.fontSizeXs))
                        .foregroundColor(colors.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !errorText.isEmpty {
                    Text(errorText)
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !store.status.isEmpty && store.authed {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(colors.success)
                                .frame(width: 7, height: 7)
                            Text(store.status)
                                .font(.system(size: PiTokens.fontSizeSm))
                                .foregroundColor(colors.muted)
                        }
                        Text(store.identityRegistered ? (store.identityHasAck ? "Viewer identity active · content key available" : "Viewer identity active · waiting for content key") : "Viewer identity not enabled · encrypted sessions need the admin token once")
                            .font(.system(size: PiTokens.fontSizeXs))
                            .foregroundColor(colors.muted)
                            .fixedSize(horizontal: false, vertical: true)
                        if !store.identityLastError.isEmpty {
                            Text("Identity error: \(store.identityLastError)")
                                .font(.system(size: PiTokens.fontSizeXs))
                                .foregroundColor(colors.danger)
                        }
                    }
                }

                Button {
                    let cleanURL = url.trimmingCharacters(in: .whitespacesAndNewlines)
                    let cleanToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
                    if cleanURL.isEmpty {
                        localError = "Enter relay URL"
                        return
                    }
                    if cleanToken.isEmpty && !store.hasSavedConnection {
                        localError = "Enter viewer token"
                        return
                    }
                    localError = ""
                    store.connect(url: cleanURL, token: cleanToken, adminToken: adminToken)
                    dismiss()
                } label: {
                    Text("Connect")
                        .font(.system(size: PiTokens.fontSizeBase, weight: .semibold))
                        .foregroundColor(colors.canvas)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(colors.ink)
                        .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                }
                .buttonStyle(.plain)

                if !store.connectionError.isEmpty || !store.authError.isEmpty {
                    Text(store.authError.isEmpty ? store.connectionError : store.authError)
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 24)
        }
        .background(colors.canvas.ignoresSafeArea())
        .onAppear {
            if url.isEmpty { url = store.savedRelayURL }
        }
    }

    private var errorText: String {
        if !localError.isEmpty { return localError }
        if !store.authError.isEmpty { return store.authError }
        return store.connectionError
    }
}
