import SwiftUI
import UIKit

struct SettingsSheetView: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var adminTokenInput = ""
    @State private var identityMessage = ""
    @State private var identityMessageIsError = false
    @State private var showDisableConfirm = false
    @State private var showPreferences = false

    @State private var exportPassphrase = ""
    @State private var exportConfirm = ""
    @State private var exportMessage = ""
    @State private var exportError = ""
    @State private var exporting = false
    @State private var exportedBackupJson = ""
    @State private var exportedBackupName = ""

    @State private var importJson = ""
    @State private var importPassphrase = ""
    @State private var importMessage = ""
    @State private var importError = ""
    @State private var importing = false

    @State private var viewerToRevoke: ChatViewerRow?
    @State private var viewerMessage = ""

    @State private var toolDraft: Set<String> = []
    @State private var scopeDraft = "workspace"
    @State private var allowlistText = ""

    private var colors: PiColorTokens { PiTokens.colors(for: colorScheme) }

    private var savedEnabledTools: Set<String> {
        Set(store.tools.filter { $0.enabled }.map { $0.name })
    }

    private var parsedAllowlist: [String] {
        var seen = Set<String>()
        var result: [String] = []
        for line in allowlistText.components(separatedBy: .newlines) {
            let value = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if value.isEmpty || seen.contains(value) { continue }
            seen.insert(value)
            result.append(value)
        }
        return result
    }

    private var approvalDirty: Bool {
        scopeDraft != store.approvalScope || parsedAllowlist != store.approvalAllowlist
    }

    var body: some View {
        let colors = self.colors
        VStack(spacing: 0) {
            PiSheetHeader(
                title: "Settings",
                trailingTitle: "Done",
                trailingIcon: "arrow.clockwise",
                onIcon: { if store.authed && !store.settingsLoading { refreshAll() } }
            ) { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !store.settingsError.isEmpty {
                        banner(text: store.settingsError, color: colors.danger, colors: colors)
                    }
                    if !store.settingsNotice.isEmpty {
                        banner(text: store.settingsNotice, color: colors.success, colors: colors)
                    }
                    connectionCard(colors)
                    appearanceCard(colors)
                    preferencesCard(colors)
                    identityCard(colors)
                    if store.identityAdmin {
                        viewersCard(colors)
                    }
                    modelCard(colors)
                    toolsCard(colors)
                    approvalCard(colors)
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 32)
            }
        }
        .piSheetBackdrop(colors)
        .sheet(isPresented: $showPreferences) {
            PiPreferencesSheet()
                .environmentObject(store)
                .preferredColorScheme(store.theme.colorScheme)
        }
        .onAppear {
            syncDrafts()
            refreshAll()
        }
        .onChange(of: store.roomId) { _ in
            syncDrafts()
            refreshAll()
        }
        .onChange(of: store.tools) { _ in
            toolDraft = savedEnabledTools
        }
        .onChange(of: store.approvalScope) { _ in
            scopeDraft = store.approvalScope
        }
        .onChange(of: store.approvalAllowlist) { _ in
            allowlistText = store.approvalAllowlist.joined(separator: "\n")
        }
        .alert("Disable encryption identity?", isPresented: $showDisableConfirm) {
            Button("Disable", role: .destructive) {
                store.disableIdentity { ok, message in
                    if ok {
                        identityMessage = "Identity disabled on this device"
                        identityMessageIsError = false
                    } else if let message {
                        identityMessage = message
                        identityMessageIsError = true
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes the local viewer identity and its content ACK from this device. Encrypted sessions will stay locked until you enable it again or import a backup.")
        }
        .alert(item: $viewerToRevoke) { viewer in
            Alert(
                title: Text("Revoke viewer?"),
                message: Text("\(viewer.name) will no longer be able to decrypt or answer in encrypted sessions."),
                primaryButton: .destructive(Text("Revoke")) {
                    store.revokeViewer(viewer) { ok, message in
                        if ok {
                            viewerMessage = "Revoked \(viewer.name)"
                        } else if let message {
                            viewerMessage = message
                        }
                    }
                },
                secondaryButton: .cancel()
            )
        }
    }

    private func syncDrafts() {
        toolDraft = savedEnabledTools
        scopeDraft = store.approvalScope
        allowlistText = store.approvalAllowlist.joined(separator: "\n")
    }

    private func refreshAll() {
        guard store.authed else { return }
        if !store.roomId.isEmpty {
            store.loadSettings()
        }
        if store.identityAdmin {
            store.refreshViewers()
        }
    }

    private func banner(text: String, color: Color, colors: PiColorTokens) -> some View {
        Text(text)
            .font(.system(size: PiTokens.fontSizeSm, weight: .medium))
            .foregroundColor(color)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .piSheetCard(colors, radius: PiTokens.radiusCard)
    }

    // MARK: - Connection

    @ViewBuilder
    private func connectionCard(_ colors: PiColorTokens) -> some View {
        SettingsCard(title: "Connection", colors: colors) {
            HStack(spacing: 8) {
                Circle()
                    .fill(store.authed ? colors.success : colors.muted)
                    .frame(width: 8, height: 8)
                Text(store.authed ? (store.status.isEmpty ? "Connected" : store.status) : "Not connected")
                    .font(.system(size: PiTokens.fontSizeMd, weight: .medium))
                    .foregroundColor(colors.ink)
                Spacer()
                if !store.serverName.isEmpty {
                    Text(store.serverName)
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.muted)
                        .lineLimit(1)
                }
            }
            Text(store.savedRelayURL)
                .font(.system(size: PiTokens.fontSizeSm, design: .monospaced))
                .foregroundColor(colors.ink2)
                .textSelection(.enabled)
            if !store.model.isEmpty {
                HStack(spacing: 6) {
                    Text("Model")
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.muted)
                    Text(store.model)
                        .font(.system(size: PiTokens.fontSizeSm, weight: .medium))
                        .foregroundColor(colors.ink2)
                    if !store.thinkingLevel.isEmpty {
                        Text("· thinking \(store.thinkingLevel)")
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.muted)
                    }
                }
            }
            if store.authed && store.roomCryptoStatus != "ready" {
                Text("Session encryption: \(store.roomCryptoStatus.isEmpty ? "unknown" : store.roomCryptoStatus)")
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.warning)
            }
            if !store.connectionError.isEmpty {
                Text(store.connectionError)
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.danger)
            }
            HStack(spacing: 8) {
                SettingsActionButton(title: store.trying ? "Connecting…" : "Reconnect", filled: true, colors: colors) {
                    store.reconnect()
                }
                .disabled(!store.hasSavedConnection || store.trying)
                if store.hasSavedAdminToken {
                    SettingsActionButton(title: "Clear saved admin token", filled: false, colors: colors) {
                        store.clearSavedAdminToken()
                    }
                }
            }
        }
    }

    // MARK: - Appearance

    @ViewBuilder
    private func appearanceCard(_ colors: PiColorTokens) -> some View {
        SettingsCard(title: "Appearance", colors: colors) {
            Text("Theme")
                .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                .foregroundColor(colors.muted)
            Picker("Theme", selection: Binding(
                get: { store.theme },
                set: { store.setTheme($0) }
            )) {
                ForEach(PiAppTheme.allCases) { theme in
                    Text(theme.label).tag(theme)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    // MARK: - Preferences

    @ViewBuilder
    private func preferencesCard(_ colors: PiColorTokens) -> some View {
        SettingsCard(title: "Preferences", colors: colors) {
            Text("General, appearance, notifications, privacy, keyboard shortcuts, extensions, and about pages.")
                .font(.system(size: PiTokens.fontSizeSm))
                .foregroundColor(colors.muted)
                .fixedSize(horizontal: false, vertical: true)
            SettingsActionButton(title: "Open preferences", filled: false, colors: colors) {
                showPreferences = true
            }
        }
    }

    // MARK: - Identity

    @ViewBuilder
    private func identityCard(_ colors: PiColorTokens) -> some View {
        SettingsCard(title: "Encryption identity", colors: colors) {
            if !store.authed {
                Text("Connect to a session first.")
                    .font(.system(size: PiTokens.fontSizeMd))
                    .foregroundColor(colors.muted)
            } else if !store.identityAvailable {
                Text("This relay does not expose viewer identity.")
                    .font(.system(size: PiTokens.fontSizeMd))
                    .foregroundColor(colors.muted)
            } else {
                HStack(spacing: 8) {
                    Image(systemName: identityIcon())
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(identityColor())
                    Text(identityStatusText())
                        .font(.system(size: PiTokens.fontSizeMd, weight: .medium))
                        .foregroundColor(colors.ink)
                    Spacer()
                    if store.identityAdmin {
                        Text("admin")
                            .font(.system(size: PiTokens.fontSizeXs, weight: .bold))
                            .foregroundColor(colors.accentText)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(colors.accentSoft)
                            .clipShape(Capsule())
                    }
                }
                if !store.keyFp.isEmpty {
                    infoLine("Key", store.keyFp, colors: colors)
                }
                if !store.ackFp.isEmpty {
                    infoLine("ACK", store.ackFp, colors: colors)
                }
                if !store.viewerId.isEmpty {
                    infoLine("Viewer", store.viewerId, colors: colors)
                }
                if !store.accountId.isEmpty {
                    infoLine("Account", store.accountId, colors: colors)
                }
                if !store.keyMismatch.isEmpty {
                    Text("Key mismatch: \(store.keyMismatch.joined(separator: ", "))")
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.danger)
                }
                if !store.identityLastError.isEmpty {
                    Text(store.identityLastError)
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !identityMessage.isEmpty {
                    Text(identityMessage)
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(identityMessageIsError ? colors.danger : colors.success)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if store.identityBusy {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("Working…")
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.muted)
                    }
                } else if !store.identityRegistered {
                    if store.hasSavedAdminToken {
                        SettingsActionButton(title: "Enable encryption identity", filled: true, colors: colors) {
                            identityMessage = ""
                            store.enableIdentityWithSavedAdmin { ok, message in
                                if ok {
                                    identityMessage = "Identity enabled and ACK received"
                                    identityMessageIsError = false
                                } else {
                                    identityMessage = message ?? "Could not enable identity"
                                    identityMessageIsError = true
                                }
                            }
                        }
                    } else {
                        SecureField("Admin token (needed to register identity)", text: $adminTokenInput)
                            .font(.system(size: PiTokens.fontSizeMd))
                            .textInputAutocapitalization(.never)
                            .disableAutocorrection(true)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 44)
                            .piSheetCard(colors, radius: PiTokens.radiusControl)
                        SettingsActionButton(title: "Enable identity", filled: true, colors: colors) {
                            let token = adminTokenInput.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !token.isEmpty else { return }
                            identityMessage = ""
                            store.enableIdentity(adminToken: token) { ok, message in
                                if ok {
                                    adminTokenInput = ""
                                    identityMessage = "Identity enabled and ACK received"
                                    identityMessageIsError = false
                                } else {
                                    identityMessage = message ?? "Could not enable identity"
                                    identityMessageIsError = true
                                }
                            }
                        }
                        .disabled(adminTokenInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                } else if !store.identityHasAck {
                    SettingsActionButton(title: "Retry ACK request", filled: true, colors: colors) {
                        store.retryIdentityAuth()
                    }
                }
                backupControls(colors)
                if store.identityRegistered {
                    HStack {
                        Spacer()
                        Button {
                            showDisableConfirm = true
                        } label: {
                            Text("Disable identity on this device")
                                .font(.system(size: PiTokens.fontSizeSm, weight: .medium))
                                .foregroundColor(colors.danger)
                        }
                        .buttonStyle(.plain)
                        .disabled(store.identityBusy)
                    }
                    .padding(.top, 2)
                }
            }
        }
    }

    private func identityIcon() -> String {
        if store.identityRegistered && store.identityHasAck { return "checkmark.shield.fill" }
        if store.identityRegistered { return "clock.fill" }
        return "shield.slash"
    }

    private func identityColor() -> Color {
        if store.identityRegistered && store.identityHasAck { return colors.success }
        if store.identityRegistered { return colors.warning }
        return colors.muted
    }

    private func identityStatusText() -> String {
        if store.identityRegistered && store.identityHasAck {
            return store.keyMismatch.isEmpty ? "Authorized on this device" : "Key mismatch on this device"
        }
        if store.identityRegistered { return "Registered · waiting for content key" }
        return "No identity on this device"
    }

    private func infoLine(_ label: String, _ value: String, colors: PiColorTokens) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label)
                .font(.system(size: PiTokens.fontSizeSm))
                .foregroundColor(colors.muted)
                .frame(width: 58, alignment: .leading)
            Text(value)
                .font(.system(size: PiTokens.fontSizeSm, design: .monospaced))
                .foregroundColor(colors.ink2)
                .textSelection(.enabled)
                .lineLimit(2)
                .truncationMode(.middle)
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private func backupControls(_ colors: PiColorTokens) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider().background(colors.strokeSoft)
            if store.identityHasAck {
                HStack(spacing: 6) {
                    Image(systemName: store.backedUp ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 12))
                        .foregroundColor(store.backedUp ? colors.success : colors.muted)
                    Text(store.backedUp ? "Encrypted backup recorded" : "No encrypted backup recorded yet")
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.muted)
                    Spacer()
                }
                Text("Back up the content ACK so you can restore this identity on another device. Use a long passphrase; it is not stored.")
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.muted)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Import a content-key backup, or enable this device's identity and wait for the key before exporting a backup.")
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if store.identityHasAck {
            SecureField("Backup passphrase", text: $exportPassphrase)
                .font(.system(size: PiTokens.fontSizeMd))
                .textInputAutocapitalization(.never)
                .disableAutocorrection(true)
                .padding(.horizontal, 12)
                .frame(minHeight: 42)
                .piSheetCard(colors, radius: PiTokens.radiusControl)
            SecureField("Confirm passphrase", text: $exportConfirm)
                .font(.system(size: PiTokens.fontSizeMd))
                .textInputAutocapitalization(.never)
                .disableAutocorrection(true)
                .padding(.horizontal, 12)
                .frame(minHeight: 42)
                .piSheetCard(colors, radius: PiTokens.radiusControl)
            if !exportMessage.isEmpty {
                Text(exportMessage)
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.success)
            }
            if !exportError.isEmpty {
                Text(exportError)
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.danger)
            }
            if !exportedBackupJson.isEmpty {
                HStack(spacing: 8) {
                    ShareLink(item: exportedBackupJson) {
                        Label("Share backup", systemImage: "square.and.arrow.up")
                            .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                            .foregroundColor(colors.canvas)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 38)
                            .background(colors.ink)
                            .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    SettingsActionButton(title: "Copy JSON", filled: false, colors: colors) {
                        UIPasteboard.general.string = exportedBackupJson
                        exportMessage = "Backup copied to clipboard"
                    }
                    Spacer(minLength: 0)
                }
                if !exportedBackupName.isEmpty {
                    Text(exportedBackupName)
                        .font(.system(size: PiTokens.fontSizeXs, design: .monospaced))
                        .foregroundColor(colors.muted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            SettingsActionButton(title: exporting ? "Exporting…" : "Export encrypted backup", filled: false, colors: colors) {
                exportError = ""
                exportMessage = ""
                let pass = exportPassphrase
                guard pass.count >= 8 else {
                    exportError = "Use at least 8 characters"
                    return
                }
                guard pass == exportConfirm else {
                    exportError = "Passphrases do not match"
                    return
                }
                exporting = true
                store.exportBackup(passphrase: pass) { result in
                    exporting = false
                    switch result {
                    case .success(let backup):
                        exportedBackupJson = backup.json
                        exportedBackupName = backup.filename
                        exportMessage = "Encrypted backup ready"
                        exportPassphrase = ""
                        exportConfirm = ""
                    case .failure(let error):
                        exportError = error.message
                    }
                }
            }
            .disabled(exporting || exportPassphrase.isEmpty || exportConfirm.isEmpty)
            }

            Divider().background(colors.strokeSoft).padding(.top, 2)
            Text("Import a backup")
                .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                .foregroundColor(colors.ink2)
            ZStack(alignment: .topLeading) {
                if importJson.isEmpty {
                    Text("Paste encrypted backup JSON here")
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.muted)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                }
                TextEditor(text: $importJson)
                    .font(.system(size: PiTokens.fontSizeSm, design: .monospaced))
                    .foregroundColor(colors.ink)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(minHeight: 96)
                    .opacity(importJson.isEmpty ? 0.02 : 1)
            }
            .piSheetCard(colors, radius: PiTokens.radiusControl)
            SecureField("Backup passphrase", text: $importPassphrase)
                .font(.system(size: PiTokens.fontSizeMd))
                .textInputAutocapitalization(.never)
                .disableAutocorrection(true)
                .padding(.horizontal, 12)
                .frame(minHeight: 42)
                .piSheetCard(colors, radius: PiTokens.radiusControl)
            if !importMessage.isEmpty {
                Text(importMessage)
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.success)
            }
            if !importError.isEmpty {
                Text(importError)
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.danger)
            }
            SettingsActionButton(title: importing ? "Importing…" : "Import encrypted backup", filled: false, colors: colors) {
                importError = ""
                importMessage = ""
                let json = importJson.trimmingCharacters(in: .whitespacesAndNewlines)
                let pass = importPassphrase
                importing = true
                store.importBackup(json: json, passphrase: pass) { result in
                    importing = false
                    switch result {
                    case .success:
                        importMessage = "Backup imported and identity activated"
                        importJson = ""
                        importPassphrase = ""
                    case .failure(let error):
                        importError = error.message
                    }
                }
            }
            .disabled(importing || importJson.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || importPassphrase.isEmpty)
        }
        .padding(.top, 4)
    }

    // MARK: - Viewers

    @ViewBuilder
    private func viewersCard(_ colors: PiColorTokens) -> some View {
        SettingsCard(title: "Authorized viewers", colors: colors) {
            if store.viewersLoading && store.viewers.isEmpty {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Loading viewers…")
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.muted)
                }
            } else if !store.viewersError.isEmpty {
                Text(store.viewersError)
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.danger)
            } else if store.viewers.isEmpty {
                Text("No authorized viewers found.")
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.muted)
            } else {
                VStack(spacing: 8) {
                    ForEach(Array(store.viewers.enumerated()), id: \.element.id) { index, viewer in
                        VStack(spacing: 0) {
                            if index > 0 {
                                Rectangle().fill(colors.strokeSoft).frame(height: 0.5)
                            }
                            HStack(alignment: .center, spacing: 10) {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(viewer.name)
                                            .font(.system(size: PiTokens.fontSizeMd, weight: .medium))
                                            .foregroundColor(viewer.revoked ? colors.muted : colors.ink)
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                        if viewer.admin {
                                            Text("admin")
                                                .font(.system(size: PiTokens.fontSizeXs, weight: .bold))
                                                .foregroundColor(colors.accentText)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(colors.accentSoft)
                                                .clipShape(Capsule())
                                        }
                                        if viewer.viewerId == store.viewerId {
                                            Text("this device")
                                                .font(.system(size: PiTokens.fontSizeXs, weight: .semibold))
                                                .foregroundColor(colors.muted)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .piGlassPill(colors, interactive: false)
                                        }
                                        if viewer.revoked {
                                            Text("revoked")
                                                .font(.system(size: PiTokens.fontSizeXs, weight: .semibold))
                                                .foregroundColor(colors.danger)
                                        }
                                    }
                                    Text(viewer.keyFp.isEmpty ? viewer.viewerId : viewer.keyFp)
                                        .font(.system(size: PiTokens.fontSizeXs, design: .monospaced))
                                        .foregroundColor(colors.muted)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }
                                Spacer(minLength: 4)
                                if !viewer.revoked && viewer.viewerId != store.viewerId {
                                    Button {
                                        viewerToRevoke = viewer
                                    } label: {
                                        Text("Revoke")
                                            .font(.system(size: PiTokens.fontSizeXs, weight: .semibold))
                                            .foregroundColor(colors.danger)
                                            .padding(.horizontal, 9)
                                            .frame(minHeight: 30)
                                    }
                                    .buttonStyle(.plain)
                                    .piGlassPill(colors)
                                }
                            }
                            .padding(.vertical, 8)
                        }
                    }
                }
                if !viewerMessage.isEmpty {
                    Text(viewerMessage)
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.muted)
                }
                SettingsActionButton(title: store.viewersLoading ? "Refreshing…" : "Refresh viewers", filled: false, colors: colors) {
                    viewerMessage = ""
                    store.refreshViewers()
                }
                .disabled(store.viewersLoading)
            }
        }
    }

    // MARK: - Model & thinking

    @ViewBuilder
    private func modelCard(_ colors: PiColorTokens) -> some View {
        SettingsCard(title: "Model & thinking", colors: colors) {
            if !store.authed {
                Text("Connect to a session first.")
                    .font(.system(size: PiTokens.fontSizeMd))
                    .foregroundColor(colors.muted)
            } else if store.roomId.isEmpty {
                Text("Open a session to manage its model and tools.")
                    .font(.system(size: PiTokens.fontSizeMd))
                    .foregroundColor(colors.muted)
            } else if store.settingsLoading && store.models.isEmpty {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Loading models…")
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.muted)
                }
            } else if store.models.isEmpty {
                Text("No models available for this session.")
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.muted)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(store.models) { model in
                        Button {
                            if !model.current { store.setModel(model) }
                        } label: {
                            HStack(spacing: 8) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(model.name)
                                        .font(.system(size: PiTokens.fontSizeMd, weight: model.current ? .semibold : .regular))
                                        .foregroundColor(colors.ink)
                                    if !model.spec.isEmpty {
                                        Text(model.spec)
                                            .font(.system(size: PiTokens.fontSizeXs, design: .monospaced))
                                            .foregroundColor(colors.muted)
                                            .lineLimit(2)
                                    }
                                }
                                Spacer(minLength: 4)
                                if model.current {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 16))
                                        .foregroundColor(colors.accent)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(model.current ? colors.accentSoft : colors.surfaceMuted)
                            .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                Divider().background(colors.strokeSoft)
                Text("Thinking level")
                    .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                    .foregroundColor(colors.ink2)
                if store.thinkingOptions.isEmpty {
                    Text("No thinking levels reported for this session.")
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.muted)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(store.thinkingOptions, id: \.self) { level in
                                let active = store.thinkingLevel == level
                                Button {
                                    if !active { store.setThinking(level) }
                                } label: {
                                    Text(level)
                                        .font(.system(size: PiTokens.fontSizeSm, weight: active ? .semibold : .regular))
                                        .foregroundColor(active ? colors.canvas : colors.ink)
                                        .padding(.horizontal, 12)
                                        .frame(minHeight: 36)
                                        .background(active ? colors.ink : colors.surfaceMuted)
                                        .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusSmall, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Tools

    @ViewBuilder
    private func toolsCard(_ colors: PiColorTokens) -> some View {
        SettingsCard(title: "Available tools", colors: colors) {
            if !store.authed || store.roomId.isEmpty {
                Text("Open a session to manage its available tools.")
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.muted)
            } else if store.tools.isEmpty {
                Text(store.settingsLoading ? "Loading tools…" : "No tools reported for this session.")
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.muted)
            } else {
                Text("Session-scoped. Changes apply to the active session and override the device default.")
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.muted)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(store.tools) { tool in
                        let on = toolDraft.contains(tool.name)
                        Button {
                            if on {
                                toolDraft.remove(tool.name)
                            } else {
                                toolDraft.insert(tool.name)
                            }
                        } label: {
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: on ? "checkmark.square.fill" : "square")
                                    .font(.system(size: 17, weight: .medium))
                                    .foregroundColor(on ? colors.accent : colors.muted)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(tool.name)
                                        .font(.system(size: PiTokens.fontSizeMd, weight: .medium))
                                        .foregroundColor(colors.ink)
                                    if !tool.description.isEmpty {
                                        Text(tool.description)
                                            .font(.system(size: PiTokens.fontSizeXs))
                                            .foregroundColor(colors.muted)
                                            .lineLimit(2)
                                            .multilineTextAlignment(.leading)
                                    }
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.vertical, 4)
                        }
                        .buttonStyle(.plain)
                    }
                }
                if toolDraft != savedEnabledTools {
                    SettingsActionButton(title: "Save available tools", filled: true, colors: colors) {
                        store.setTools(Array(toolDraft).sorted())
                    }
                }
            }
        }
    }

    // MARK: - Approval policy

    @ViewBuilder
    private func approvalCard(_ colors: PiColorTokens) -> some View {
        SettingsCard(title: "Approval policy", colors: colors) {
            if !store.authed || store.roomId.isEmpty {
                Text("Open a session to manage its approval policy.")
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.muted)
            } else {
                Picker("Execution scope", selection: $scopeDraft) {
                    Text("Read-only").tag("read-only")
                    Text("Workspace").tag("workspace")
                    Text("Full").tag("full")
                }
                .pickerStyle(.segmented)
                Text(scopeHint(scopeDraft))
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.muted)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Bash command allowlist")
                    .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                    .foregroundColor(colors.ink2)
                ZStack(alignment: .topLeading) {
                    if allowlistText.isEmpty {
                        Text("Commands that may run without asking (one pattern per line)")
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.muted)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                    }
                    TextEditor(text: $allowlistText)
                        .font(.system(size: PiTokens.fontSizeSm, design: .monospaced))
                        .foregroundColor(colors.ink)
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .frame(minHeight: 88)
                        .opacity(allowlistText.isEmpty ? 0.02 : 1)
                }
                .piSheetCard(colors, radius: PiTokens.radiusControl)
                Text("\(parsedAllowlist.count) pattern\(parsedAllowlist.count == 1 ? "" : "s") · matched commands are auto-approved when the approval gate would otherwise ask")
                    .font(.system(size: PiTokens.fontSizeXs))
                    .foregroundColor(colors.muted)
                    .fixedSize(horizontal: false, vertical: true)
                if approvalDirty {
                    SettingsActionButton(title: "Save approval policy", filled: true, colors: colors) {
                        store.saveApprovalPolicy(scope: scopeDraft, allowlist: parsedAllowlist)
                    }
                }
            }
        }
    }

    private func scopeHint(_ scope: String) -> String {
        switch scope {
        case "read-only":
            return "Blocks tools that modify files or execute commands."
        case "workspace":
            return "Allows workspace-scoped operation; writes outside the workspace need approval."
        default:
            return "No workspace restriction; only the approval gate can require approval."
        }
    }
}

private struct SettingsCard<Content: View>: View {
    let title: String
    let colors: PiColorTokens
    let content: () -> Content

    init(title: String, colors: PiColorTokens, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.colors = colors
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.uppercased())
                .font(.system(size: PiTokens.fontSizeXs, weight: .semibold))
                .foregroundColor(colors.muted)
                .kerning(0.4)
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .piSheetCard(colors, radius: PiTokens.radiusCard)
    }
}

private struct SettingsActionButton: View {
    let title: String
    let filled: Bool
    let colors: PiColorTokens
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if filled {
                    Text(title)
                        .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                        .foregroundColor(colors.canvas)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 38)
                        .background(colors.ink)
                        .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                } else {
                    Text(title)
                        .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                        .foregroundColor(colors.ink)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 38)
                        .piSheetCard(colors, radius: PiTokens.radiusControl, interactive: true)
                }
            }
        }
        .buttonStyle(.plain)
    }
}


// MARK: - Preferences pages (General / Appearance / Notifications / Privacy / Extensions / About / Shortcuts)

enum PiPrefPage: String, CaseIterable, Identifiable {
    case general = "General"
    case appearance = "Appearance"
    case notifications = "Notifications"
    case privacy = "Privacy"
    case extensions = "Extensions"
    case about = "About"
    case shortcuts = "Shortcuts"
    var id: String { rawValue }
}

private struct PiShortcutItem: Identifiable {
    let id: String
    let group: String
    let label: String
    let defaultKeys: [String]
}

private let piShortcutItems: [PiShortcutItem] = [
    PiShortcutItem(id: "newSession", group: "Session", label: "New session", defaultKeys: ["⌘", "N"]),
    PiShortcutItem(id: "globalSearch", group: "Session", label: "Global search", defaultKeys: ["⌘", "K"]),
    PiShortcutItem(id: "archiveSession", group: "Session", label: "Archive session", defaultKeys: ["⇧", "⌘", "A"]),
    PiShortcutItem(id: "pinSession", group: "Session", label: "Pin session", defaultKeys: ["⌥", "⌘", "P"]),
    PiShortcutItem(id: "previousSession", group: "Navigation", label: "Previous session", defaultKeys: ["⌘", "["]),
    PiShortcutItem(id: "nextSession", group: "Navigation", label: "Next session", defaultKeys: ["⌘", "]"]),
    PiShortcutItem(id: "toggleSidebar", group: "Navigation", label: "Toggle sidebar", defaultKeys: ["⌘", "B"]),
    PiShortcutItem(id: "openSettings", group: "Navigation", label: "Open settings", defaultKeys: ["⌘", ","]),
    PiShortcutItem(id: "sendMessage", group: "Send", label: "Send messages", defaultKeys: ["Enter"]),
    PiShortcutItem(id: "insertNewline", group: "Send", label: "New line", defaultKeys: ["⇧", "Enter"]),
    PiShortcutItem(id: "stopGeneration", group: "Send", label: "Stop generating", defaultKeys: ["Esc"]),
    PiShortcutItem(id: "switchModel", group: "Model", label: "Switch model", defaultKeys: ["Ctrl", "L"]),
    PiShortcutItem(id: "cycleThinkingLevel", group: "Model", label: "Cycle thinking mode", defaultKeys: ["⇧", "Tab"]),
    PiShortcutItem(id: "toggleThinkingBlock", group: "Model", label: "Expand or collapse thinking block", defaultKeys: ["Ctrl", "O"]),
    PiShortcutItem(id: "queueSend", group: "Queue", label: "Queue message", defaultKeys: ["⌥", "Enter"]),
    PiShortcutItem(id: "steerSend", group: "Queue", label: "Send with steering", defaultKeys: ["⌥", "⇧", "Enter"]),
]

struct PiPreferencesSheet: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var page: PiPrefPage = .general
    @State private var editingShortcut: PiShortcutItem?
    @State private var shortcutDraft = ""
    @State private var refreshTick = 0

    private var colors: PiColorTokens { PiTokens.colors(for: colorScheme) }

    var body: some View {
        let colors = self.colors
        VStack(spacing: 0) {
            PiSheetHeader(
                title: "Preferences",
                trailingTitle: "Done",
                trailingIcon: "arrow.clockwise",
                onIcon: {
                    if page == .extensions { store.loadExtensions() } else { store.loadSettingsPrefs() }
                    refreshTick += 1
                },
                onTrailing: { dismiss() }
            )
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(PiPrefPage.allCases) { item in
                        let active = item == page
                        Button {
                            page = item
                        } label: {
                            Text(item.rawValue)
                                .font(.system(size: PiTokens.fontSizeSm, weight: active ? .semibold : .regular))
                                .foregroundColor(active ? colors.canvas : colors.ink2)
                                .padding(.horizontal, 12)
                                .frame(height: 32)
                                .background(active ? colors.ink : colors.surfaceMuted)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if page == .extensions {
                        extensionsPage(colors)
                    } else if page == .about {
                        aboutPage(colors)
                    } else if store.settingsPrefs == nil {
                        if store.settingsPrefsLoading {
                            HStack(spacing: 8) {
                                ProgressView().controlSize(.small)
                                Text("Loading preferences…")
                                    .font(.system(size: PiTokens.fontSizeSm))
                                    .foregroundColor(colors.muted)
                            }
                        } else {
                            Text(store.settingsPrefsError.isEmpty ? "Preferences are unavailable" : store.settingsPrefsError)
                                .font(.system(size: PiTokens.fontSizeSm))
                                .foregroundColor(store.settingsPrefsError.isEmpty ? colors.muted : colors.danger)
                        }
                    } else if let prefs = store.settingsPrefs {
                        switch page {
                        case .general: generalPage(prefs, colors)
                        case .appearance: appearancePage(prefs, colors)
                        case .notifications: notificationsPage(prefs, colors)
                        case .privacy: privacyPage(prefs, colors)
                        case .shortcuts: shortcutsPage(prefs, colors)
                        default: EmptyView()
                        }
                        if !store.settingsPrefsError.isEmpty {
                            Text(store.settingsPrefsError)
                                .font(.system(size: PiTokens.fontSizeSm))
                                .foregroundColor(colors.danger)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 32)
            }
        }
        .piSheetBackdrop(colors)
        .onAppear { store.loadSettingsPrefs() }
        .onChange(of: page) { next in
            if next == .extensions { store.loadExtensions() }
        }
        .alert("Edit keyboard shortcut", isPresented: Binding(
            get: { editingShortcut != nil },
            set: { if !$0 { editingShortcut = nil } }
        )) {
            TextField("Keys separated by spaces", text: $shortcutDraft)
                .textInputAutocapitalization(.never)
                .disableAutocorrection(true)
            Button("Save") { saveShortcut() }
            Button("Reset") { resetShortcut() }
            Button("Cancel", role: .cancel) { editingShortcut = nil }
        } message: {
            if let item = editingShortcut {
                Text("Enter up to 4 key names separated by spaces (for example: ⌘ K). Applies to the web engine shortcuts.")
            }
        }
    }

    // MARK: - Page headers and pref controls

    private func pageIntro(_ title: String, _ subtitle: String, _ colors: PiColorTokens) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: PiTokens.fontSizeLg, weight: .bold))
                .foregroundColor(colors.ink)
            if !subtitle.isEmpty {
                Text(subtitle)
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func prefCard<Content: View>(_ title: String, _ colors: PiColorTokens, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.uppercased())
                .font(.system(size: PiTokens.fontSizeXs, weight: .semibold))
                .foregroundColor(colors.muted)
                .kerning(0.4)
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .piSheetCard(colors, radius: PiTokens.radiusCard)
    }

    private func prefToggle(_ title: String, _ subtitle: String, _ key: String, _ value: Bool, _ colors: PiColorTokens) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle(isOn: Binding(
                get: { self.prefBool(key) ?? value },
                set: { store.setSettingsPref(key: key, value: $0) }
            )) {
                Text(title)
                    .font(.system(size: PiTokens.fontSizeMd))
                    .foregroundColor(colors.ink)
            }
            .tint(colors.accent)
            if !subtitle.isEmpty {
                Text(subtitle)
                    .font(.system(size: PiTokens.fontSizeXs))
                    .foregroundColor(colors.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func prefMenu(_ title: String, _ key: String, _ options: [(String, String)], _ current: String, _ colors: PiColorTokens) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.system(size: PiTokens.fontSizeMd))
                .foregroundColor(colors.ink)
            Spacer(minLength: 8)
            Picker(title, selection: Binding(
                get: { self.prefString(key) ?? current },
                set: { store.setSettingsPref(key: key, value: $0) }
            )) {
                ForEach(options, id: \.0) { option in
                    Text(option.1).tag(option.0)
                }
            }
            .pickerStyle(.menu)
            .tint(colors.ink2)
        }
    }

    private func prefBool(_ key: String) -> Bool? {
        guard let p = store.settingsPrefs else { return nil }
        switch key {
        case "sidebarPersistentSearch": return p.sidebarPersistentSearch
        case "autoScroll": return p.autoScroll
        case "speechToText": return p.speechToText
        case "newSessionAutoTitle": return p.newSessionAutoTitle
        case "syncDeleteSession": return p.syncDeleteSession
        case "reducedMotion": return p.reducedMotion
        case "notifyWaiting": return p.notifyWaiting
        case "notifyError": return p.notifyError
        case "notifyComplete": return p.notifyComplete
        case "notifyOnlyWhenAway": return p.notifyOnlyWhenAway
        case "notifySound": return p.notifySound
        case "notifyBadge": return p.notifyBadge
        case "notifySystem": return p.notifySystem
        case "privacyMode": return p.privacyMode
        case "autoConnectDevice": return p.autoConnectDevice
        default: return nil
        }
    }

    private func prefString(_ key: String) -> String? {
        guard let p = store.settingsPrefs else { return nil }
        switch key {
        case "startView": return p.startView
        case "language": return p.language
        case "sendKey": return p.sendKey
        case "autoArchive": return p.autoArchive
        case "newSessionMode": return p.newSessionMode
        case "appearanceTheme": return p.appearanceTheme
        case "accent": return p.accent
        case "fontSize": return p.fontSize
        case "density": return p.density
        case "uiFont": return p.uiFont
        case "monoFont": return p.monoFont
        case "retention": return p.retention
        default: return nil
        }
    }

    // MARK: - General

    @ViewBuilder
    private func generalPage(_ p: BridgeSettingsPrefs, _ colors: PiColorTokens) -> some View {
        pageIntro("General", "Local interface preferences for this device and the web engine.", colors)
        prefCard("Startup and navigation", colors) {
            prefMenu("Open on launch", "startView", [
                ("last", "Last session"),
                ("list", "New session page"),
                ("hub", "Device selection page"),
            ], p.startView, colors)
            Divider().background(colors.strokeSoft)
            prefToggle("Keep search box visible in sidebar", "", "sidebarPersistentSearch", p.sidebarPersistentSearch, colors)
            Divider().background(colors.strokeSoft)
            prefMenu("Interface language", "language", [
                ("en", "English"),
                ("zh-CN", "简体中文"),
                ("ja", "日本語"),
                ("ko", "한국어"),
                ("es", "Español"),
                ("fr", "Français"),
            ], p.language, colors)
        }
        prefCard("Sending and sessions", colors) {
            prefMenu("Send messages", "sendKey", [
                ("enter", "Enter to send"),
                ("ctrl-enter", "Ctrl + Enter to send"),
            ], p.sendKey, colors)
            Divider().background(colors.strokeSoft)
            prefToggle("Automatically scroll to bottom while generating", "", "autoScroll", p.autoScroll, colors)
            Divider().background(colors.strokeSoft)
            prefMenu("Automatically archive completed sessions", "autoArchive", [
                ("never", "Never"),
                ("7d", "After 7 days"),
                ("30d", "After 30 days"),
            ], p.autoArchive, colors)
        }
        prefCard("New sessions & voice", colors) {
            prefMenu("New session mode", "newSessionMode", [
                ("agent", "Agent"),
                ("ask", "Ask"),
            ], p.newSessionMode, colors)
            Divider().background(colors.strokeSoft)
            prefToggle("Automatically name new sessions", "", "newSessionAutoTitle", p.newSessionAutoTitle, colors)
            Divider().background(colors.strokeSoft)
            prefToggle("Speech to text", "", "speechToText", p.speechToText, colors)
            Divider().background(colors.strokeSoft)
            prefToggle("Delete remote session records with local history", "", "syncDeleteSession", p.syncDeleteSession, colors)
        }
    }

    // MARK: - Appearance

    @ViewBuilder
    private func appearancePage(_ p: BridgeSettingsPrefs, _ colors: PiColorTokens) -> some View {
        pageIntro("Appearance", "Theme, accent, typography, and layout. The native app applies theme selection immediately.", colors)
        prefCard("Theme", colors) {
            HStack(spacing: 6) {
                ForEach([("system", "System"), ("light", "Light"), ("dark", "Dark")], id: \.0) { item in
                    let active = p.appearanceTheme == item.0
                    Button {
                        store.setSettingsPref(key: "appearanceTheme", value: item.0)
                    } label: {
                        Text(item.1)
                            .font(.system(size: PiTokens.fontSizeSm, weight: active ? .semibold : .regular))
                            .foregroundColor(active ? colors.canvas : colors.ink2)
                            .frame(maxWidth: .infinity)
                            .frame(height: 34)
                            .background(active ? colors.ink : colors.surfaceMuted)
                            .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusSmall, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            if p.appearanceTheme != store.theme.rawValue {
                Text("Native theme follows Appearance only when changed here; the engine theme may differ until reloaded.")
                    .font(.system(size: PiTokens.fontSizeXs))
                    .foregroundColor(colors.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        prefCard("Accent", colors) {
            HStack(spacing: 10) {
                ForEach([("violet", "Purple", Color(red: 0.55, green: 0.42, blue: 0.95)),
                         ("blue", "Blue", Color(red: 0.22, green: 0.5, blue: 0.95)),
                         ("clay", "Terracotta", Color(red: 0.78, green: 0.44, blue: 0.30)),
                         ("green", "Green", Color(red: 0.25, green: 0.62, blue: 0.42)),
                         ("graphite", "Graphite", Color(red: 0.38, green: 0.40, blue: 0.43))], id: \.0) { item in
                    Button {
                        store.setSettingsPref(key: "accent", value: item.0)
                    } label: {
                        Circle()
                            .fill(item.2)
                            .frame(width: 28, height: 28)
                            .overlay(
                                Circle()
                                    .stroke(colors.ink, lineWidth: p.accent == item.0 ? 2 : 0)
                                    .padding(-3)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(item.1)
                }
                Spacer(minLength: 0)
            }
        }
        prefCard("Typography & layout", colors) {
            prefMenu("Font size", "fontSize", [
                ("small", "Small"),
                ("standard", "Standard"),
                ("large", "Large"),
            ], p.fontSize, colors)
            Divider().background(colors.strokeSoft)
            prefMenu("Density", "density", [
                ("compact", "Compact"),
                ("standard", "Standard"),
                ("relaxed", "Relaxed"),
            ], p.density, colors)
            Divider().background(colors.strokeSoft)
            prefMenu("Interface font", "uiFont", [
                ("system", "System"),
                ("inter", "Inter"),
                ("geist", "Geist"),
            ], p.uiFont, colors)
            Divider().background(colors.strokeSoft)
            prefMenu("Monospace font", "monoFont", [
                ("jetbrains-mono", "JetBrains Mono"),
                ("system", "System Mono"),
            ], p.monoFont, colors)
            Divider().background(colors.strokeSoft)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Content width")
                        .font(.system(size: PiTokens.fontSizeMd))
                        .foregroundColor(colors.ink)
                    Spacer()
                    Text("\(p.contentWidth) px")
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.muted)
                        .monospacedDigit()
                }
                Slider(
                    value: Binding(
                        get: { Double(self.prefInt("contentWidth") ?? p.contentWidth) },
                        set: { store.setSettingsPref(key: "contentWidth", value: Int($0.rounded())) }
                    ),
                    in: 520...900,
                    step: 20
                )
                .tint(colors.accent)
                .padding(.horizontal, 12)
                .frame(height: 38)
                .piGlassSurface(AnyShape(Capsule()), fallbackFill: colors.surface, fallbackStroke: colors.stroke, interactive: true)
            }
            Divider().background(colors.strokeSoft)
            prefToggle("Reduce motion", "", "reducedMotion", p.reducedMotion, colors)
        }
    }

    private func prefInt(_ key: String) -> Int? {
        guard let p = store.settingsPrefs else { return nil }
        switch key {
        case "contentWidth": return p.contentWidth
        default: return nil
        }
    }

    // MARK: - Notifications

    @ViewBuilder
    private func notificationsPage(_ p: BridgeSettingsPrefs, _ colors: PiColorTokens) -> some View {
        pageIntro("Notifications", "In-app reminders and notification preferences for the web engine. System desktop notifications are controlled by the browser.", colors)
        prefCard("When to remind", colors) {
            prefToggle("When waiting for your response", "", "notifyWaiting", p.notifyWaiting, colors)
            Divider().background(colors.strokeSoft)
            prefToggle("On error", "", "notifyError", p.notifyError, colors)
            Divider().background(colors.strokeSoft)
            prefToggle("When task is complete", "", "notifyComplete", p.notifyComplete, colors)
        }
        prefCard("Reminder conditions", colors) {
            prefToggle("Only when I'm away from the page", "Turn off to receive reminders even while the page is visible.", "notifyOnlyWhenAway", p.notifyOnlyWhenAway, colors)
            Divider().background(colors.strokeSoft)
            prefToggle("Notification sound", "", "notifySound", p.notifySound, colors)
        }
        prefCard("Method", colors) {
            HStack {
                Text("Current method")
                    .font(.system(size: PiTokens.fontSizeMd))
                    .foregroundColor(colors.ink)
                Spacer()
                Text(p.notifySystem ? "In-app reminders + system notifications" : "In-app reminders")
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.muted)
                    .multilineTextAlignment(.trailing)
            }
            Divider().background(colors.strokeSoft)
            prefToggle("Unread tab badge", "", "notifyBadge", p.notifyBadge, colors)
            Divider().background(colors.strokeSoft)
            prefToggle("System desktop notification", "The web engine requests browser notification permission when enabled.", "notifySystem", p.notifySystem, colors)
        }
    }

    // MARK: - Privacy

    @ViewBuilder
    private func privacyPage(_ p: BridgeSettingsPrefs, _ colors: PiColorTokens) -> some View {
        pageIntro("Data & privacy", "Pi-Remote only mirrors device sessions to this client; the relay server does not store session content.", colors)
        prefCard("Privacy", colors) {
            prefToggle("Privacy mode", "Hides session titles, summaries, and header text; omits session text from notifications. Does not mutate data.", "privacyMode", p.privacyMode, colors)
        }
        prefCard("Local history & devices", colors) {
            prefMenu("Local history retention", "retention", [
                ("forever", "Forever"),
                ("180d", "180 days"),
                ("90d", "90 days"),
                ("30d", "30 days"),
            ], p.retention, colors)
            Divider().background(colors.strokeSoft)
            prefToggle("Automatically connect to last device", "", "autoConnectDevice", p.autoConnectDevice, colors)
        }
        prefCard("Notes", colors) {
            Text("Data location, deleting device records, anonymous install telemetry, and image blocking are host or relay controls outside this local preferences page.")
                .font(.system(size: PiTokens.fontSizeSm))
                .foregroundColor(colors.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Shortcuts

    @ViewBuilder
    private func shortcutsPage(_ p: BridgeSettingsPrefs, _ colors: PiColorTokens) -> some View {
        pageIntro("Keyboard shortcuts", "Click the keybinding on the right of any row to change it.", colors)
        let groups = ["Session", "Navigation", "Send", "Model", "Queue"]
        ForEach(groups, id: \.self) { group in
            prefCard(group, colors) {
                let items = piShortcutItems.filter { $0.group == group }
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    if index > 0 { Divider().background(colors.strokeSoft) }
                    HStack(spacing: 10) {
                        Text(item.label)
                            .font(.system(size: PiTokens.fontSizeMd))
                            .foregroundColor(colors.ink)
                        Spacer(minLength: 6)
                        Button {
                            editingShortcut = item
                            shortcutDraft = (p.shortcuts[item.id] ?? item.defaultKeys).joined(separator: " ")
                        } label: {
                            HStack(spacing: 4) {
                                ForEach(Array((p.shortcuts[item.id] ?? item.defaultKeys).enumerated()), id: \.offset) { _, key in
                                    Text(key)
                                        .font(.system(size: PiTokens.fontSizeXs, weight: .medium, design: .monospaced))
                                        .foregroundColor(colors.ink2)
                                        .padding(.horizontal, 6)
                                        .frame(minHeight: 24)
                                        .background(colors.surfaceMuted)
                                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                        .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).stroke(colors.strokeSoft, lineWidth: 0.5))
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 3)
                }
            }
        }
    }

    private func saveShortcut() {
        guard let item = editingShortcut, let p = store.settingsPrefs else { return }
        let keys = shortcutDraft.split(whereSeparator: { $0 == " " || $0 == "," }).map { String($0) }.filter { !$0.isEmpty }
        guard !keys.isEmpty else { return }
        var map = p.shortcuts
        map[item.id] = Array(keys.prefix(4))
        store.setSettingsPref(key: "shortcuts", value: map)
        editingShortcut = nil
    }

    private func resetShortcut() {
        guard let item = editingShortcut, let p = store.settingsPrefs else { return }
        var map = p.shortcuts
        map[item.id] = item.defaultKeys
        store.setSettingsPref(key: "shortcuts", value: map)
        editingShortcut = nil
    }

    // MARK: - Extensions

    @ViewBuilder
    private func extensionsPage(_ colors: PiColorTokens) -> some View {
        pageIntro("Extensions", "Session resources from get_commands and MCP servers from get_mcp_servers on the active device. Read-only here.", colors)
        if store.extensionsLoading && store.extensionsInfo == nil {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Loading extensions…")
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.muted)
            }
        }
        if !store.extensionsError.isEmpty {
            Text(store.extensionsError)
                .font(.system(size: PiTokens.fontSizeSm))
                .foregroundColor(colors.danger)
        }
        if let info = store.extensionsInfo {
            prefCard("Session resources", colors) {
                if let error = info.resourcesError, !error.isEmpty {
                    Text(error)
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.danger)
                } else if info.resources.isEmpty {
                    Text("No skills, prompt templates, or extension commands reported for this session.")
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.muted)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    ForEach(Array(info.resources.enumerated()), id: \.element.id) { index, row in
                        if index > 0 { Divider().background(colors.strokeSoft) }
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text("/\(row.name)")
                                    .font(.system(size: PiTokens.fontSizeSm, weight: .semibold, design: .monospaced))
                                    .foregroundColor(colors.ink)
                                Text(row.source)
                                    .font(.system(size: PiTokens.fontSizeXs))
                                    .foregroundColor(colors.muted)
                                if row.manualOnly {
                                    Text("manual only")
                                        .font(.system(size: PiTokens.fontSizeXs, weight: .semibold))
                                        .foregroundColor(colors.warning)
                                }
                                Spacer(minLength: 0)
                            }
                            if !row.description.isEmpty {
                                Text(row.description)
                                    .font(.system(size: PiTokens.fontSizeXs))
                                    .foregroundColor(colors.muted)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(.vertical, 3)
                    }
                }
            }
            prefCard("MCP servers", colors) {
                if let error = info.mcpError, !error.isEmpty {
                    Text(error)
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.danger)
                } else if info.mcp.isEmpty {
                    Text("No MCP servers configured on this device.")
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.muted)
                } else {
                    ForEach(Array(info.mcp.enumerated()), id: \.element.id) { index, server in
                        if index > 0 { Divider().background(colors.strokeSoft) }
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(server.connected ? colors.success : colors.muted)
                                    .frame(width: 7, height: 7)
                                Text(server.name)
                                    .font(.system(size: PiTokens.fontSizeMd, weight: .medium))
                                    .foregroundColor(colors.ink)
                                Spacer(minLength: 0)
                                Text(server.connected ? "Connected" : "Not connected")
                                    .font(.system(size: PiTokens.fontSizeXs))
                                    .foregroundColor(server.connected ? colors.success : colors.muted)
                            }
                            Text("\(server.transport.isEmpty ? "—" : server.transport) · exposure \(server.exposure.isEmpty ? "—" : server.exposure)\(server.toolCount.map { " · \($0) tools" } ?? "")")
                                .font(.system(size: PiTokens.fontSizeXs))
                                .foregroundColor(colors.muted)
                            if !server.error.isEmpty {
                                Text(server.error)
                                    .font(.system(size: PiTokens.fontSizeXs))
                                    .foregroundColor(colors.danger)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(.vertical, 3)
                    }
                }
            }
        }
    }

    // MARK: - About

    @ViewBuilder
    private func aboutPage(_ colors: PiColorTokens) -> some View {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "—"
        pageIntro("About", "Pi Remote native client.", colors)
        prefCard("App", colors) {
            aboutRow("Application", "Pi Remote Native", colors)
            Divider().background(colors.strokeSoft)
            aboutRow("Version", "\(version) (\(build))", colors)
            Divider().background(colors.strokeSoft)
            aboutRow("Bundle", Bundle.main.bundleIdentifier ?? "com.yifan.piremote.native", colors)
        }
        prefCard("Connection", colors) {
            aboutRow("Relay server", store.serverName.isEmpty ? store.savedRelayURL : store.serverName, colors)
            Divider().background(colors.strokeSoft)
            aboutRow("Relay URL", store.savedRelayURL, colors)
            Divider().background(colors.strokeSoft)
            aboutRow("Status", store.status, colors)
            Divider().background(colors.strokeSoft)
            aboutRow("Session", store.currentTitle.isEmpty ? (store.roomId.isEmpty ? "—" : "Session") : store.currentTitle, colors)
            Divider().background(colors.strokeSoft)
            aboutRow("Device", store.currentDeviceName.isEmpty ? "—" : "\(store.currentDeviceName)\(store.currentDevicePlatform.isEmpty ? "" : " · \(store.currentDevicePlatform)")", colors)
        }
        prefCard("Open source", colors) {
            Text("Pi Remote is distributed under its repository license. This native client embeds the Pi Remote web engine for protocol, encryption, and session logic while rendering its interface in SwiftUI.")
                .font(.system(size: PiTokens.fontSizeSm))
                .foregroundColor(colors.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func aboutRow(_ label: String, _ value: String, _ colors: PiColorTokens) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(label)
                .font(.system(size: PiTokens.fontSizeSm))
                .foregroundColor(colors.muted)
                .frame(width: 96, alignment: .leading)
            Text(value)
                .font(.system(size: PiTokens.fontSizeSm))
                .foregroundColor(colors.ink)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}
