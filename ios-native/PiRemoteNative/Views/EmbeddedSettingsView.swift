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
        NavigationView {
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
                    identityCard(colors)
                    if store.identityAdmin {
                        viewersCard(colors)
                    }
                    modelCard(colors)
                    toolsCard(colors)
                    approvalCard(colors)
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 32)
            }
            .background(colors.canvas.ignoresSafeArea())
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        refreshAll()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(!store.authed || store.settingsLoading)
                }
            }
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
            .background(colors.surface)
            .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusCard, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: PiTokens.radiusCard, style: .continuous)
                    .stroke(colors.strokeSoft, lineWidth: 0.5)
            )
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
                            .background(colors.canvas)
                            .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous).stroke(colors.strokeSoft, lineWidth: 0.5))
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
                .background(colors.canvas)
                .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous).stroke(colors.strokeSoft, lineWidth: 0.5))
            SecureField("Confirm passphrase", text: $exportConfirm)
                .font(.system(size: PiTokens.fontSizeMd))
                .textInputAutocapitalization(.never)
                .disableAutocorrection(true)
                .padding(.horizontal, 12)
                .frame(minHeight: 42)
                .background(colors.canvas)
                .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous).stroke(colors.strokeSoft, lineWidth: 0.5))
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
            .background(colors.canvas)
            .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous).stroke(colors.strokeSoft, lineWidth: 0.5))
            SecureField("Backup passphrase", text: $importPassphrase)
                .font(.system(size: PiTokens.fontSizeMd))
                .textInputAutocapitalization(.never)
                .disableAutocorrection(true)
                .padding(.horizontal, 12)
                .frame(minHeight: 42)
                .background(colors.canvas)
                .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous).stroke(colors.strokeSoft, lineWidth: 0.5))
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
                    ForEach(store.viewers) { viewer in
                        HStack(alignment: .top, spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(viewer.name)
                                        .font(.system(size: PiTokens.fontSizeMd, weight: .medium))
                                        .foregroundColor(viewer.revoked ? colors.muted : colors.ink)
                                        .lineLimit(1)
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
                                        .font(.system(size: PiTokens.fontSizeSm, weight: .medium))
                                        .foregroundColor(colors.danger)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 2)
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
                .background(colors.canvas)
                .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous).stroke(colors.strokeSoft, lineWidth: 0.5))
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
        .background(colors.surface)
        .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusCard, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: PiTokens.radiusCard, style: .continuous)
                .stroke(colors.strokeSoft, lineWidth: 0.5)
        )
    }
}

private struct SettingsActionButton: View {
    let title: String
    let filled: Bool
    let colors: PiColorTokens
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                .foregroundColor(filled ? colors.canvas : colors.ink)
                .padding(.horizontal, 12)
                .frame(minHeight: 38)
                .background(filled ? colors.ink : colors.surfaceMuted)
                .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous)
                        .stroke(filled ? Color.clear : colors.strokeSoft, lineWidth: 0.5)
                )
        }
        .buttonStyle(.plain)
    }
}
