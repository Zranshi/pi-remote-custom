import SwiftUI
import Foundation
import UIKit
import PhotosUI
import UniformTypeIdentifiers

struct RootView: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.colorScheme) private var colorScheme
    @State private var showSidebar = false
    @State private var showSettings = false
    @State private var showConnection = false
    @State private var showSearch = false
    @State private var showInbox = false
    @State private var showScheduled = false
    @State private var showDevices = false
    @State private var showUsage = false
    @State private var showNewChat = false
    @State private var showSessionMenu = false
    @State private var showSessionInfo = false
    @State private var showPalette = false

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        ZStack(alignment: .leading) {
            ChatScreen(
                onOpenSidebar: { withAnimation(.easeInOut(duration: 0.2)) { showSidebar = true } },
                onOpenSessionMenu: { showSessionMenu = true },
                onOpenSessionInfo: { showSessionInfo = true },
                onOpenPalette: { showPalette = true }
            )

            if showSidebar {
                Color.black.opacity(0.38)
                    .ignoresSafeArea()
                    .onTapGesture { withAnimation(.easeInOut(duration: 0.2)) { showSidebar = false } }

                SidebarView(
                    onClose: { withAnimation(.easeInOut(duration: 0.2)) { showSidebar = false } },
                    onOpenSearch: {
                        withAnimation(.easeInOut(duration: 0.2)) { showSidebar = false }
                        showSearch = true
                    },
                    onOpenInbox: {
                        withAnimation(.easeInOut(duration: 0.2)) { showSidebar = false }
                        showInbox = true
                    },
                    onOpenScheduled: {
                        withAnimation(.easeInOut(duration: 0.2)) { showSidebar = false }
                        showScheduled = true
                    },
                    onOpenDevices: {
                        withAnimation(.easeInOut(duration: 0.2)) { showSidebar = false }
                        showDevices = true
                    },
                    onOpenUsage: {
                        withAnimation(.easeInOut(duration: 0.2)) { showSidebar = false }
                        showUsage = true
                    },
                    onOpenNewChat: {
                        withAnimation(.easeInOut(duration: 0.2)) { showSidebar = false }
                        showNewChat = true
                    },
                    onOpenSessionMenu: {
                        withAnimation(.easeInOut(duration: 0.2)) { showSidebar = false }
                        showSessionMenu = true
                    },
                    onSettings: {
                        withAnimation(.easeInOut(duration: 0.2)) { showSidebar = false }
                        showSettings = true
                    },
                    onConnection: {
                        withAnimation(.easeInOut(duration: 0.2)) { showSidebar = false }
                        showConnection = true
                    }
                )
                .frame(width: 320)
                .frame(maxHeight: .infinity, alignment: .top)
                .background(colors.canvas.ignoresSafeArea())
                .transition(.move(edge: .leading))
            }

            VStack {
                if let toast = store.toastMessage {
                    PiToastView(message: toast)
                        .padding(.top, 6)
                        .onTapGesture { store.clearToast() }
                }
                Spacer()
            }
            .frame(maxWidth: .infinity)
            .animation(.easeInOut(duration: 0.18), value: store.toastMessage)
            .allowsHitTesting(store.toastMessage != nil)
        }
        .sheet(isPresented: $showSettings) {
            SettingsSheetView()
                .environmentObject(store)
                .preferredColorScheme(store.theme.colorScheme)
        }
        .sheet(isPresented: $showConnection) {
            ConnectionSheetView()
                .environmentObject(store)
                .preferredColorScheme(store.theme.colorScheme)
        }
        .sheet(isPresented: $showSearch) {
            PiSearchView().environmentObject(store).preferredColorScheme(store.theme.colorScheme)
        }
        .sheet(isPresented: $showInbox) {
            PiInboxView().environmentObject(store).preferredColorScheme(store.theme.colorScheme)
        }
        .sheet(isPresented: $showScheduled) {
            PiScheduledView().environmentObject(store).preferredColorScheme(store.theme.colorScheme)
        }
        .sheet(isPresented: $showDevices) {
            PiDevicesView().environmentObject(store).preferredColorScheme(store.theme.colorScheme)
        }
        .sheet(isPresented: $showUsage) {
            PiUsageView().environmentObject(store).preferredColorScheme(store.theme.colorScheme)
        }
        .sheet(isPresented: $showNewChat) {
            PiNewChatView().environmentObject(store).preferredColorScheme(store.theme.colorScheme)
        }
        .sheet(isPresented: $showSessionMenu) {
            PiSessionMenuView().environmentObject(store).preferredColorScheme(store.theme.colorScheme)
        }
        .sheet(isPresented: $showSessionInfo) {
            PiSessionInfoView().environmentObject(store).preferredColorScheme(store.theme.colorScheme)
        }
        .sheet(isPresented: $showPalette) {
            PiCommandPaletteView(onOpenSidebar: { withAnimation(.easeInOut(duration: 0.2)) { showSidebar = true } })
                .environmentObject(store)
                .preferredColorScheme(store.theme.colorScheme)
        }
        .preferredColorScheme(store.theme.colorScheme)
        .background(
            RelayEngineView(store: store)
                .frame(width: 2, height: 2)
                .opacity(0.01)
                .allowsHitTesting(false)
        )
        .onAppear {
            if !store.hasSavedConnection {
                showConnection = true
            }
        }
    }
}

struct ChatScreen: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.colorScheme) private var colorScheme
    let onOpenSidebar: () -> Void
    var onOpenSessionMenu: () -> Void = {}
    var onOpenSessionInfo: () -> Void = {}
    var onOpenPalette: () -> Void = {}
    @State private var showChanges = false

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        ZStack {
            transcript(colors: colors)
                .ignoresSafeArea(.container, edges: .bottom)

            VStack(spacing: 0) {
                header(colors: colors)
                Spacer(minLength: 0)
            }

            VStack(spacing: 0) {
                Spacer(minLength: 0)
                if let dialog = store.dialogs.first(where: { $0.answerable }) ?? store.dialogs.first {
                    ApprovalCardView(dialog: dialog)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 8)
                } else if let prompt = store.uiPrompt {
                    PiPromptSignalView(prompt: prompt)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 8)
                }
                ComposerView(onOpenPalette: onOpenPalette)
                    .disabled(store.dialogs.contains(where: { $0.answerable }))
            }
        }
        .background(colors.canvas.ignoresSafeArea())
        .sheet(isPresented: $showChanges) {
            PiPanelsSheet()
                .environmentObject(store)
                .preferredColorScheme(store.theme.colorScheme)
        }
    }

    private var headerTitle: String {
        if store.currentTitle.isEmpty {
            return store.roomId.isEmpty ? "Pi-Remote" : "Session"
        }
        return store.currentTitle
    }

    private var headerSubtitle: String {
        guard !store.roomId.isEmpty else { return "" }
        var parts: [String] = []
        if !store.currentDeviceName.isEmpty { parts.append(store.currentDeviceName) }
        if store.isStreaming { parts.append("working") }
        else if store.online { parts.append("online") }
        else { parts.append("not connected") }
        if store.currentEnc == false { parts.append("Unencrypted") }
        return parts.joined(separator: " · ")
    }

    private func header(colors: PiColorTokens) -> some View {
        HStack(spacing: 8) {
            Button(action: onOpenSidebar) {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundColor(colors.ink)
                    .frame(width: 40, height: 40)
                    .piGlassSurface(AnyShape(Circle()), fallbackFill: colors.surface, fallbackStroke: colors.stroke, interactive: true)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open sidebar")

            Spacer(minLength: 4)

            Button(action: onOpenSessionInfo) {
                VStack(spacing: 1) {
                    Text(headerTitle)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(colors.ink)
                        .lineLimit(1)
                    if !headerSubtitle.isEmpty {
                        Text(headerSubtitle)
                            .font(.system(size: PiTokens.fontSizeXs))
                            .foregroundColor(colors.muted)
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .frame(maxWidth: 236)
                .piGlassSurface(
                    AnyShape(Capsule()),
                    fallbackFill: colors.canvas.opacity(0.9),
                    fallbackStroke: colors.strokeSoft,
                    interactive: false
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(store.roomId.isEmpty)
            .accessibilityLabel("Session info")

            Spacer(minLength: 4)

            HStack(spacing: 6) {
                Button {
                    showChanges = true
                } label: {
                    Image(systemName: "square.split.2x1")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(store.roomId.isEmpty ? colors.muted : colors.ink)
                        .frame(width: 40, height: 40)
                        .piGlassSurface(AnyShape(Circle()), fallbackFill: colors.surface, fallbackStroke: colors.stroke, interactive: true)
                }
                .buttonStyle(.plain)
                .disabled(store.roomId.isEmpty)
                .accessibilityLabel("Panels & tools")

                Button(action: onOpenSessionMenu) {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(store.roomId.isEmpty ? colors.muted : colors.ink)
                        .frame(width: 40, height: 40)
                        .piGlassSurface(AnyShape(Circle()), fallbackFill: colors.surface, fallbackStroke: colors.stroke, interactive: true)
                }
                .buttonStyle(.plain)
                .disabled(store.roomId.isEmpty)
                .accessibilityLabel("Session menu")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private func emptyState(colors: PiColorTokens) -> some View {
        if !store.authed {
            VStack(alignment: .leading, spacing: 8) {
                Text(store.trying ? "Connecting…" : store.status)
                    .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                    .foregroundColor(colors.ink)
                let errorText = store.authError.isEmpty ? store.connectionError : store.authError
                if !errorText.isEmpty {
                    Text(errorText)
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("Open Connection from the sidebar to enter the relay URL and viewer token.")
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if store.roomCryptoStatus == "crypto-required" {
            VStack(alignment: .leading, spacing: 8) {
                Text("This session is encrypted.")
                    .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                    .foregroundColor(colors.ink)
                Text(store.identityRegistered
                     ? "Waiting for the relay to accept this viewer's identity. Try reconnecting."
                     : "Open Connection from the sidebar and add the admin token once to enable this iPhone's viewer identity.")
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if store.roomCryptoStatus == "waiting-ack" {
            VStack(alignment: .leading, spacing: 8) {
                Text("Waiting for the content key…")
                    .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                    .foregroundColor(colors.ink)
                Text("Another trusted device with the content key needs to be online to hand it to this iPhone.")
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if store.roomCryptoStatus == "mismatch" || store.roomCryptoStatus == "failed" {
            VStack(alignment: .leading, spacing: 8) {
                Text("This session could not be decrypted.")
                    .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                    .foregroundColor(colors.danger)
                Text("The content key on this iPhone does not match the other devices. Restore the backup in Settings or check the other devices.")
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if store.roomId.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("Choose a chat")
                    .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                    .foregroundColor(colors.ink)
                Text("Open a session from the sidebar, or start a new chat.")
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.muted)
                if !store.notice.isEmpty {
                    Text(store.notice)
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if !store.roomId.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(store.isStreaming ? "Working…" : "No messages in this session yet.")
                    .font(.system(size: PiTokens.fontSizeMd))
                    .foregroundColor(colors.muted)
                if !store.notice.isEmpty {
                    Text(store.notice)
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func transcript(colors: PiColorTokens) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 22) {
                    if store.roomId.isEmpty {
                        emptyState(colors: colors)
                    } else if store.history.status == "more" {
                        Button {
                            store.loadEarlier()
                        } label: {
                            Text("Load earlier messages")
                                .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                                .foregroundColor(colors.ink)
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: 38)
                                .background(colors.surfaceMuted)
                                .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    } else if store.history.status == "loading" {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("Loading earlier messages…")
                                .font(.system(size: PiTokens.fontSizeSm))
                                .foregroundColor(colors.muted)
                        }
                        .frame(maxWidth: .infinity)
                    } else if store.history.status == "error" {
                        VStack(spacing: 6) {
                            Text(store.history.error.isEmpty ? "Could not load earlier messages" : store.history.error)
                                .font(.system(size: PiTokens.fontSizeSm))
                                .foregroundColor(colors.danger)
                                .multilineTextAlignment(.center)
                            Button("Retry") { store.loadEarlier() }
                                .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                                .foregroundColor(colors.ink)
                                .buttonStyle(.plain)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    if !store.roomId.isEmpty && (store.history.truncated || store.history.historyIncomplete) {
                        Text("This long session's earlier history may be incomplete.")
                            .font(.system(size: PiTokens.fontSizeXs))
                            .foregroundColor(colors.muted)
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                    if !store.notice.isEmpty && !store.messages.isEmpty {
                        Text(store.notice)
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 2)
                    }
                    if store.messages.isEmpty && !store.roomId.isEmpty {
                        emptyState(colors: colors)
                    }
                    ForEach(store.messages) { message in
                        MessageRow(
                            message: message,
                            showsActions: message.role == .assistant && !message.isRunning
                        )
                        .id(message.id)
                    }
                    if store.isStreaming {
                        HStack(spacing: 8) {
                            ProgressView()
                                .controlSize(.small)
                                .tint(colors.muted)
                            Text("正在生成…")
                                .font(.system(size: PiTokens.fontSizeSm))
                                .foregroundStyle(colors.muted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Color.clear
                        .frame(height: 104)
                        .id("transcript-bottom")
                }
                .padding(.horizontal, 16)
                .padding(.top, 70)
                .padding(.bottom, 8)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: store.messages.count) { _ in
                scrollToLast(proxy)
            }
            .onChange(of: store.messages.last?.text) { _ in
                scrollToLast(proxy)
            }
            .onChange(of: store.messages.last?.process.count) { _ in
                scrollToLast(proxy)
            }
            .onChange(of: store.isStreaming) { _ in
                scrollToLast(proxy)
            }
        }
    }

    private func scrollToLast(_ proxy: ScrollViewProxy) {
        DispatchQueue.main.async {
            withAnimation(.easeOut(duration: 0.15)) {
                proxy.scrollTo("transcript-bottom", anchor: .bottom)
            }
        }
    }
}

struct MessageRow: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.colorScheme) private var colorScheme
    let message: ChatMessage
    var showsActions: Bool = false

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        switch message.role {
        case .user:
            VStack(alignment: .trailing, spacing: 5) {
                HStack {
                    Spacer(minLength: 42)
                    VStack(alignment: .leading, spacing: message.text.isEmpty || message.images.isEmpty ? 0 : 8) {
                        if !message.text.isEmpty {
                            Text(message.text)
                                .font(.system(size: PiTokens.fontSizeBase))
                                .foregroundColor(colors.ink)
                                .lineSpacing(4)
                        }
                        if !message.images.isEmpty {
                            PiImageGridView(images: message.images, height: 140)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(colors.userBubble)
                    .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusBubble, style: .continuous))
                }
                if let failed = message.failed, !failed.isEmpty {
                    HStack(spacing: 8) {
                        Text(failed)
                            .font(.system(size: PiTokens.fontSizeXs))
                            .foregroundColor(colors.danger)
                            .lineLimit(2)
                            .multilineTextAlignment(.trailing)
                        Button("Retry") {
                            store.retryUser(key: message.bridgeKey, text: message.text)
                        }
                        .font(.system(size: PiTokens.fontSizeXs, weight: .semibold))
                        .foregroundColor(colors.danger)
                        .buttonStyle(.plain)
                    }
                    .padding(.trailing, 4)
                }
            }
        case .assistant:
            VStack(alignment: .leading, spacing: 12) {
                if !message.process.isEmpty {
                    AssistantProcessView(message: message)
                }
                if !message.text.isEmpty {
                    MarkdownText(text: message.text, color: colors.ink)
                }
                if showsActions {
                    MessageActionsRow(message: message)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct MessageActionsRow: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.colorScheme) private var colorScheme
    let message: ChatMessage
    @State private var showRegenerateConfirm = false

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        HStack(spacing: 18) {
            Button {
                UIPasteboard.general.string = message.text
                store.flash("Copied")
            } label: {
                Image(systemName: "doc.on.doc")
            }
            .accessibilityLabel("Copy")

            Button {
                store.forkReply(key: message.bridgeKey) { ok, error in
                    if !ok { store.flash(error ?? "Branching failed") }
                }
            } label: {
                Image(systemName: "arrow.triangle.branch")
            }
            .accessibilityLabel("Fork from here")

            if message.isLastAssistant && !message.text.isEmpty {
                Button {
                    showRegenerateConfirm = true
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .accessibilityLabel("Regenerate")
            }

            Menu {
                Button {
                    UIPasteboard.general.string = message.text
                    store.flash("Copied")
                } label: {
                    Label("Copy", systemImage: "doc.on.doc")
                }
                Button {
                    store.forkReply(key: message.bridgeKey) { ok, error in
                        if !ok { store.flash(error ?? "Branching failed") }
                    }
                } label: {
                    Label("Fork from here", systemImage: "arrow.triangle.branch")
                }
                Button {
                    store.appendToDraft(message.text)
                    store.flash("Quoted in composer")
                } label: {
                    Label("Quote in reply", systemImage: "quote.opening")
                }
                if message.isLastAssistant && !message.text.isEmpty {
                    Divider()
                    Button {
                        showRegenerateConfirm = true
                    } label: {
                        Label("Regenerate answer", systemImage: "arrow.clockwise")
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
            }
            .accessibilityLabel("More")
        }
        .font(.system(size: 13, weight: .medium))
        .foregroundColor(colors.muted)
        .buttonStyle(.plain)
        .padding(.top, 2)
        .alert("Regenerate answer?", isPresented: $showRegenerateConfirm) {
            Button("Regenerate") {
                store.regenerate { ok, error in
                    if !ok { store.flash(error ?? "Regenerate answer failed") }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Pi will answer the last message again. This replaces the current reply.")
        }
    }
}

private struct MarkdownListItem: Equatable {
    let text: String
    let level: Int
    let marker: String
}

private enum MarkdownBlock {
    case paragraph(String)
    case heading(Int, String)
    case code(String, String)
    case quote(String)
    case list([MarkdownListItem])
    case table(MarkdownTable)
    case rule
}

private struct MarkdownTable: Equatable {
    let headers: [String]
    let rows: [[String]]
}

private enum MarkdownBlockParser {
    static func parse(_ input: String) -> [MarkdownBlock] {
        let normalized = input
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let lines = normalized.components(separatedBy: "\n")
        var blocks: [MarkdownBlock] = []
        var index = 0
        while index < lines.count {
            let raw = lines[index]
            let trimmed = raw.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                index += 1
                continue
            }
            if trimmed.hasPrefix("```") {
                let language = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                var codeLines: [String] = []
                index += 1
                while index < lines.count && !lines[index].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                    codeLines.append(lines[index])
                    index += 1
                }
                if index < lines.count { index += 1 }
                blocks.append(.code(language, codeLines.joined(separator: "\n")))
                continue
            }
            if trimmed.hasPrefix("|"),
               index + 1 < lines.count,
               isTableSeparator(lines[index + 1]) {
                let headers = tableCells(raw)
                index += 2
                var rows: [[String]] = []
                while index < lines.count {
                    let candidate = lines[index].trimmingCharacters(in: .whitespaces)
                    if candidate.isEmpty || !candidate.contains("|") { break }
                    rows.append(tableCells(lines[index]))
                    index += 1
                }
                blocks.append(.table(MarkdownTable(headers: headers, rows: rows)))
                continue
            }
            if let heading = headingOf(trimmed) {
                blocks.append(.heading(heading.0, heading.1))
                index += 1
                continue
            }
            if trimmed == "---" || trimmed == "***" || trimmed == "___" {
                blocks.append(.rule)
                index += 1
                continue
            }
            if trimmed.hasPrefix(">") {
                var quoteLines: [String] = []
                while index < lines.count {
                    let candidate = lines[index].trimmingCharacters(in: .whitespaces)
                    if !candidate.hasPrefix(">") { break }
                    var value = String(candidate.dropFirst())
                    if value.hasPrefix(" ") { value.removeFirst() }
                    quoteLines.append(value)
                    index += 1
                }
                blocks.append(.quote(quoteLines.joined(separator: "\n")))
                continue
            }
            if bulletItem(trimmed) != nil || orderedItem(trimmed) != nil {
                var items: [MarkdownListItem] = []
                var counters: [Int: Int] = [:]
                var lastLevel = 0
                while index < lines.count {
                    let candidateRaw = lines[index]
                    let candidate = candidateRaw.trimmingCharacters(in: .whitespaces)
                    let level = listLevel(candidateRaw)
                    if let item = bulletItem(candidate) {
                        if level < lastLevel {
                            for key in counters.keys where key > level { counters.removeValue(forKey: key) }
                        }
                        lastLevel = level
                        let marker: String
                        switch level % 3 {
                        case 1: marker = "◦"
                        case 2: marker = "▪"
                        default: marker = "•"
                        }
                        items.append(MarkdownListItem(text: item, level: level, marker: marker))
                        index += 1
                        continue
                    }
                    if let item = orderedItem(candidate) {
                        if level < lastLevel {
                            for key in counters.keys where key > level { counters.removeValue(forKey: key) }
                        }
                        lastLevel = level
                        let next = (counters[level] ?? 0) + 1
                        counters[level] = next
                        items.append(MarkdownListItem(text: item, level: level, marker: "\(next)."))
                        index += 1
                        continue
                    }
                    break
                }
                blocks.append(.list(items))
                continue
            }
            var paragraphLines: [String] = []
            while index < lines.count {
                let candidate = lines[index].trimmingCharacters(in: .whitespaces)
                if candidate.isEmpty { break }
                if !paragraphLines.isEmpty && startsBlock(lines: lines, index: index, trimmed: candidate) { break }
                paragraphLines.append(candidate)
                index += 1
            }
            if !paragraphLines.isEmpty {
                blocks.append(.paragraph(paragraphLines.joined(separator: "\n")))
            }
        }
        return blocks
    }

    private static func startsBlock(lines: [String], index: Int, trimmed: String) -> Bool {
        if trimmed.hasPrefix("```") || trimmed.hasPrefix("#") || trimmed.hasPrefix(">") { return true }
        if trimmed == "---" || trimmed == "***" || trimmed == "___" { return true }
        if bulletItem(trimmed) != nil || orderedItem(trimmed) != nil { return true }
        if trimmed.hasPrefix("|"), index + 1 < lines.count, isTableSeparator(lines[index + 1]) { return true }
        return false
    }

    private static func headingOf(_ line: String) -> (Int, String)? {
        var count = 0
        for character in line {
            if character == "#" { count += 1 } else { break }
        }
        guard count > 0, count <= 6, line.count > count else { return nil }
        let after = line.dropFirst(count)
        guard after.first == " " else { return nil }
        var content = after.trimmingCharacters(in: .whitespaces)
        while content.hasSuffix("#") { content.removeLast() }
        content = content.trimmingCharacters(in: .whitespaces)
        return (count, content)
    }

    private static func listLevel(_ line: String) -> Int {
        var width = 0
        for character in line {
            if character == " " { width += 1 }
            else if character == "\t" { width += 2 }
            else { break }
        }
        return max(0, width / 2)
    }

    private static func bulletItem(_ line: String) -> String? {
        for prefix in ["- ", "* ", "+ "] {
            if line.hasPrefix(prefix) {
                return String(line.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
            }
        }
        return nil
    }

    private static func orderedItem(_ line: String) -> String? {
        let characters = Array(line)
        var index = 0
        while index < characters.count && characters[index].isNumber { index += 1 }
        guard index > 0, index + 1 < characters.count else { return nil }
        guard characters[index] == ".", characters[index + 1] == " " else { return nil }
        return String(characters[(index + 2)...]).trimmingCharacters(in: .whitespaces)
    }

    private static func isTableSeparator(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.contains("-"), trimmed.contains("|") else { return false }
        let cells = tableCells(trimmed)
        guard !cells.isEmpty else { return false }
        return cells.allSatisfy { cell in
            var value = cell
            if value.hasPrefix(":") { value.removeFirst() }
            if value.hasSuffix(":") { value.removeLast() }
            return !value.isEmpty && value.allSatisfy { $0 == "-" }
        }
    }

    private static func tableCells(_ line: String) -> [String] {
        var value = line.trimmingCharacters(in: .whitespaces)
        if value.hasPrefix("|") { value.removeFirst() }
        if value.hasSuffix("|") { value.removeLast() }
        return value.split(separator: "|", omittingEmptySubsequences: false).map {
            String($0).trimmingCharacters(in: .whitespaces)
        }
    }
}

func piInlineMarkdown(_ value: String) -> Text {
    let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
    if let attributed = try? AttributedString(markdown: value, options: options) {
        return Text(attributed)
    }
    return Text(value)
}

struct MarkdownText: View {
    @Environment(\.colorScheme) private var colorScheme
    let text: String
    let color: Color
    let fontSize: CGFloat

    init(text: String, color: Color, fontSize: CGFloat = PiTokens.fontSizeBase) {
        self.text = text
        self.color = color
        self.fontSize = fontSize
    }

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        let blocks = MarkdownBlockParser.parse(text)
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                blockView(block, colors: colors)
            }
        }
    }

    @ViewBuilder
    private func blockView(_ block: MarkdownBlock, colors: PiColorTokens) -> some View {
        switch block {
        case .paragraph(let value):
            piInlineMarkdown(value)
                .font(.system(size: fontSize))
                .foregroundColor(color)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
        case .heading(let level, let value):
            let size: CGFloat = level <= 1 ? PiTokens.fontSizeLg : level == 2 ? 17 : fontSize
            piInlineMarkdown(value)
                .font(.system(size: size, weight: .semibold))
                .foregroundColor(color)
                .fixedSize(horizontal: false, vertical: true)
        case .code(let language, let value):
            VStack(alignment: .leading, spacing: 0) {
                if !language.isEmpty {
                    Text(language)
                        .font(.system(size: PiTokens.fontSizeXs, weight: .medium))
                        .foregroundColor(colors.muted)
                        .padding(.horizontal, 12)
                        .padding(.top, 8)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(value)
                        .font(.system(size: PiTokens.fontSizeSm, design: .monospaced))
                        .foregroundColor(colors.ink2)
                        .lineSpacing(3)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .background(colors.codeBg)
            .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusSmall, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: PiTokens.radiusSmall, style: .continuous)
                    .stroke(colors.strokeSoft, lineWidth: 0.5)
            )
        case .quote(let value):
            HStack(alignment: .top, spacing: 10) {
                RoundedRectangle(cornerRadius: 1)
                    .fill(colors.stroke)
                    .frame(width: 2)
                piInlineMarkdown(value)
                    .font(.system(size: fontSize))
                    .foregroundColor(colors.muted)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .fixedSize(horizontal: false, vertical: true)
        case .list(let items):
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(item.marker)
                            .font(.system(size: item.marker.count > 1 ? fontSize - 1 : fontSize))
                            .foregroundColor(colors.muted)
                            .frame(minWidth: item.marker.count > 1 ? 22 : 10, alignment: .trailing)
                        piInlineMarkdown(item.text)
                            .font(.system(size: fontSize))
                            .foregroundColor(color)
                            .lineSpacing(4)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.leading, CGFloat(item.level) * 18)
                }
            }
        case .table(let table):
            MarkdownTableView(table: table, colors: colors, fontSize: fontSize)
        case .rule:
            Rectangle()
                .fill(colors.strokeSoft)
                .frame(height: 0.5)
                .padding(.vertical, 2)
        }
    }
}

private struct MarkdownTableView: View {
    let table: MarkdownTable
    let colors: PiColorTokens
    let fontSize: CGFloat

    var body: some View {
        let widths = columnWidths()
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 0) {
                        ForEach(Array(table.headers.enumerated()), id: \.offset) { index, header in
                            cell(header, width: widths.indices.contains(index) ? widths[index] : 120, header: true)
                        }
                    }
                    .id("table-leading")
                    Rectangle()
                        .fill(colors.stroke)
                        .frame(height: 0.5)
                    ForEach(Array(table.rows.enumerated()), id: \.offset) { _, row in
                        HStack(spacing: 0) {
                            ForEach(Array(widths.enumerated()), id: \.offset) { column, width in
                                cell(column < row.count ? row[column] : "", width: width, header: false)
                            }
                        }
                        Rectangle()
                            .fill(colors.strokeSoft)
                            .frame(height: 0.5)
                    }
                }
            }
            .onAppear {
                DispatchQueue.main.async {
                    proxy.scrollTo("table-leading", anchor: .leading)
                }
            }
        }
    }

    private func cell(_ value: String, width: CGFloat, header: Bool) -> some View {
        piInlineMarkdown(value)
            .font(.system(size: fontSize, weight: header ? .semibold : .regular))
            .foregroundColor(colors.ink)
            .lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: max(24, width - 20), alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.vertical, 10)
    }

    private func columnWidths() -> [CGFloat] {
        let columnCount = max(table.headers.count, table.rows.map(\.count).max() ?? 0)
        guard columnCount > 0 else { return [] }
        let bodyFont = UIFont.systemFont(ofSize: fontSize, weight: .regular)
        let headerFont = UIFont.systemFont(ofSize: fontSize, weight: .semibold)
        var widths = Array(repeating: CGFloat(56), count: columnCount)
        for column in 0..<columnCount {
            var longest: CGFloat = 0
            if column < table.headers.count {
                longest = max(longest, textWidth(table.headers[column], font: headerFont))
            }
            for row in table.rows where column < row.count {
                longest = max(longest, textWidth(row[column], font: bodyFont))
            }
            widths[column] = max(56, min(220, ceil(longest) + 20))
        }
        return widths
    }

    private func textWidth(_ value: String, font: UIFont) -> CGFloat {
        (value as NSString).size(withAttributes: [.font: font]).width
    }
}

/// One settled assistant turn with a Codex-style double-layer fold:
/// outer row = turn duration; inner row = contiguous tool group summary; tool rows render below.
struct AssistantProcessView: View {
    let message: ChatMessage
    @State private var expanded = false

    private var needsFold: Bool {
        if message.process.count == 1, case .tools = message.process[0].content {
            return false
        }
        return true
    }

    private var foldLabel: String {
        if let durationText = message.durationText, !durationText.isEmpty {
            return "took \(durationText)"
        }
        return "completed"
    }

    @ViewBuilder
    var body: some View {
        if message.isRunning || !needsFold {
            ProcessSegmentsView(segments: message.process, running: message.isRunning)
        } else {
            PiFoldRow(open: $expanded, label: foldLabel, detail: nil, running: false) {
                ProcessSegmentsView(segments: message.process, running: false)
            }
        }
    }
}

struct ProcessSegmentsView: View {
    @Environment(\.colorScheme) private var colorScheme
    let segments: [ProcessSegment]
    let running: Bool

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        VStack(alignment: .leading, spacing: 4) {
            ForEach(segments) { segment in
                switch segment.content {
                case .text(let text):
                    if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        MarkdownText(text: text, color: colors.ink, fontSize: PiTokens.fontSizeMd)
                    }
                case .tools(let tools):
                    if tools.count > 1 {
                        ToolGroupFold(tools: tools, running: running)
                    } else if let tool = tools.first {
                        VStack(alignment: .leading, spacing: 6) {
                            ToolRowView(tool: tool)
                            if !tool.images.isEmpty {
                                PiImageGridView(images: tool.images, height: 150)
                            }
                        }
                    }
                }
            }
        }
    }
}

struct ToolGroupFold: View {
    @State private var open = false
    let tools: [ToolCall]
    let running: Bool

    private var info: ToolGroupInfo {
        ToolGroupInfo(tools: tools)
    }

    var body: some View {
        let active = running && info.running > 0
        PiFoldRow(
            open: $open,
            label: active ? "running" : "took",
            detail: info.detail,
            running: active
        ) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(tools) { tool in
                    VStack(alignment: .leading, spacing: 6) {
                        ToolRowView(tool: tool)
                        if !tool.images.isEmpty {
                            PiImageGridView(images: tool.images, height: 150)
                        }
                    }
                }
            }
        }
    }
}

/// Shared fold row (Codex double-layer style): same clickable-row styling at outer turn and inner tool-group level.
struct PiFoldRow<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    @Binding var open: Bool
    let label: String
    let detail: String?
    let running: Bool
    private let content: () -> Content

    init(
        open: Binding<Bool>,
        label: String,
        detail: String? = nil,
        running: Bool = false,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self._open = open
        self.label = label
        self.detail = detail
        self.running = running
        self.content = content
    }

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) { open.toggle() }
            } label: {
                HStack(alignment: .center, spacing: 6) {
                    Text(label)
                        .foregroundColor(running ? colors.ink2 : colors.muted)
                    if let detail, !detail.isEmpty {
                        Text(detail)
                            .foregroundColor(colors.muted)
                            .lineLimit(2)
                    }
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(colors.muted)
                        .rotationEffect(.degrees(open ? 90 : 0))
                }
                .font(.system(size: PiTokens.fontSizeMd))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 5)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if open {
                content()
                    .padding(.leading, 17)
                    .padding(.top, 2)
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(colors.strokeSoft)
                            .frame(width: 1)
                            .padding(.leading, 4)
                    }
            }
        }
    }
}

struct ToolRowView: View {
    let tool: ToolCall

    var body: some View {
        switch tool.kind {
        case .bash:
            PiBashLine(tool: tool)
        case .read:
            PiToolLineRow(
                verb: tool.status == .running ? "Reading" : "Read",
                detail: tool.pathDetail,
                trailing: tool.trailingText,
                trailingError: tool.status == .failed
            )
        case .explore:
            let summary = tool.exploreSummary
            PiToolLineRow(
                verb: tool.exploreVerb,
                detail: tool.displayDetail,
                trailing: summary.isEmpty ? tool.trailingText : summary,
                trailingError: tool.status == .failed
            )
        case .diff:
            PiToolLineRow(
                verb: tool.diffVerb,
                detail: tool.pathDetail,
                trailing: tool.trailingText,
                trailingError: tool.status == .failed
            )
        case .other:
            PiToolLineRow(
                verb: tool.status == .running ? "Calling \(tool.name)" : "Called \(tool.name)",
                detail: tool.displayDetail,
                trailing: tool.trailingText,
                trailingError: tool.status == .failed
            )
        }
    }
}

struct PiToolLineRow: View {
    @Environment(\.colorScheme) private var colorScheme
    let verb: String
    let detail: String?
    let trailing: String?
    let trailingError: Bool

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        HStack(spacing: 6) {
            Text(verb)
                .foregroundColor(colors.ink2)
            if let detail, !detail.isEmpty {
                Text(detail)
                    .foregroundColor(colors.muted)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            if let trailing, !trailing.isEmpty {
                Text(trailing)
                    .foregroundColor(trailingError ? colors.danger : colors.muted)
                    .fixedSize()
            }
        }
        .font(.system(size: PiTokens.fontSizeMd))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 5)
    }
}

/// Codex-desktop style bash row: compact gray "Ran <command>" line, collapsed by default; output expands below on click.
struct PiBashLine: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var open = false
    let tool: ToolCall

    private var hasOutput: Bool {
        !tool.output.isEmpty
    }

    private var running: Bool {
        tool.status == .running
    }

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        VStack(alignment: .leading, spacing: 0) {
            if hasOutput {
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) { open.toggle() }
                } label: {
                    head(colors: colors, showsChevron: true)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if open {
                    outputBlock(colors: colors)
                }
            } else {
                head(colors: colors, showsChevron: false)
            }
        }
    }

    private func head(colors: PiColorTokens, showsChevron: Bool) -> some View {
        HStack(spacing: 6) {
            Text(running ? "Running" : "Ran")
                .foregroundColor(colors.ink2)
            Text(tool.command.isEmpty ? tool.displayDetail : tool.command)
                .font(.system(size: PiTokens.fontSizeSm, design: .monospaced))
                .foregroundColor(colors.muted)
                .lineLimit(1)
                .truncationMode(.tail)
            if let trailing = tool.trailingText {
                Text(trailing)
                    .foregroundColor(tool.status == .failed ? colors.danger : colors.muted)
                    .fixedSize()
            }
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(colors.muted)
                    .rotationEffect(.degrees(open ? 90 : 0))
            }
        }
        .font(.system(size: PiTokens.fontSizeMd))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 5)
    }

    private func outputBlock(colors: PiColorTokens) -> some View {
        Text(tool.output)
            .font(.system(size: PiTokens.fontSizeSm, design: .monospaced))
            .foregroundColor(colors.ink2)
            .lineSpacing(2)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(colors.codeBg)
            .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusSmall, style: .continuous))
            .padding(.top, 2)
            .padding(.leading, 2)
    }
}

struct ApprovalCardView: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.colorScheme) private var colorScheme
    let dialog: ChatDialog
    @State private var text: String = ""
    @State private var checked: Set<String> = []
    @State private var denying = false
    @State private var denyNote = ""
    @State private var sending = false

    private var colors: PiColorTokens { PiTokens.colors(for: colorScheme) }

    private var options: [String] {
        if dialog.options.contains("Other (type your own)...") {
            return dialog.options.filter { $0 != "Other (type your own)..." }
        }
        return dialog.options
    }

    private var hasInlineFreeText: Bool {
        !dialog.isApproval && dialog.kind == "select" && dialog.options.contains("Other (type your own)...")
    }

    private var minSelect: Int {
        max(0, min(dialog.minSelect, options.count))
    }

    private var maxSelect: Int {
        max(minSelect, min(dialog.maxSelect, options.count))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                header(now: context.date)
            }
            if dialog.timeout != nil, let timeout = dialog.timeout, timeout > 0 {
                progressBar(timeout: timeout)
            }
            VStack(alignment: .leading, spacing: 10) {
                if let blocked = dialog.sealedBlocked {
                    Text(blocked == "waiting" ? "Encrypted · Waiting for content key" : "Encrypted · Unable to decrypt")
                        .font(.system(size: PiTokens.fontSizeMd))
                        .foregroundColor(colors.muted)
                } else if dialog.isApproval {
                    let question = dialog.approvalQuestion.isEmpty ? dialog.title : dialog.approvalQuestion
                    if !question.isEmpty {
                        Text(question)
                            .font(.system(size: PiTokens.fontSizeMd, weight: .medium))
                            .foregroundColor(colors.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !dialog.approvalCommand.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            Text(dialog.approvalCommand)
                                .font(.system(size: PiTokens.fontSizeSm, design: .monospaced))
                                .foregroundColor(colors.ink2)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .background(colors.codeBg)
                        .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusSmall, style: .continuous))
                    }
                } else {
                    if !dialog.title.isEmpty {
                        Text(dialog.title)
                            .font(.system(size: PiTokens.fontSizeMd, weight: .medium))
                            .foregroundColor(colors.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !dialog.message.isEmpty {
                        Text(dialog.message)
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.ink2)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(colors.codeBg)
                            .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusSmall, style: .continuous))
                    }
                }

                if !dialog.answerable {
                    Text(dialog.sealedBlocked == nil ? "Can only answer on a computer" : "This prompt cannot be answered on this device.")
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.muted)
                } else if dialog.sealedBlocked == nil {
                    controls
                    if !denying && dialog.kind != "confirm" {
                        HStack {
                            Spacer()
                            Button {
                                withAnimation(.easeInOut(duration: 0.15)) { denying = true }
                            } label: {
                                Text("Reject and explain why…")
                                    .font(.system(size: PiTokens.fontSizeSm, weight: .medium))
                                    .foregroundColor(colors.muted)
                            }
                            .buttonStyle(.plain)
                            .disabled(sending)
                        }
                        .padding(.top, 2)
                    }
                }

                if !store.dialogError.isEmpty {
                    Text(store.dialogError)
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 10)
            .padding(.bottom, 14)
        }
        .background(colors.surface)
        .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusBubble, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: PiTokens.radiusBubble, style: .continuous)
                .stroke(colors.strokeSoft, lineWidth: 0.5)
        )
        .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.5 : 0.14), radius: 14, x: 0, y: 6)
        .onAppear {
            if text.isEmpty { text = dialog.prefill }
        }
        .onChange(of: dialog.dialogId) { _ in
            text = dialog.prefill
            checked = []
            denying = false
            denyNote = ""
            sending = false
        }
    }

    private func header(now: Date) -> some View {
        HStack(spacing: 8) {
            Image(systemName: dialog.isApproval ? "checkmark.shield" : "questionmark.circle")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(colors.accent)
            Text(dialog.isApproval ? "pi is waiting for your approval" : "pi is waiting for your answer")
                .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                .foregroundColor(colors.ink)
                .lineLimit(1)
            Spacer(minLength: 4)
            if let timeout = dialog.timeout, timeout > 0 {
                let deadlineMs = dialog.startedAt + Double(timeout)
                let remaining = max(0, Int((deadlineMs - now.timeIntervalSince1970 * 1000) / 1000))
                Text("\(remaining)s remaining")
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(remaining <= 10 ? colors.danger : colors.muted)
                    .monospacedDigit()
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 4)
    }

    private func progressBar(timeout: Int) -> some View {
        GeometryReader { proxy in
            let deadlineMs = dialog.startedAt + Double(timeout)
            let remainingMs = max(0, deadlineMs - Date().timeIntervalSince1970 * 1000)
            let fraction = max(0, min(1, remainingMs / Double(timeout)))
            ZStack(alignment: .leading) {
                Capsule().fill(colors.strokeSoft)
                Capsule().fill(colors.accent).frame(width: proxy.size.width * CGFloat(fraction))
            }
        }
        .frame(height: 3)
        .padding(.horizontal, 14)
        .padding(.top, 4)
    }

    @ViewBuilder
    private var controls: some View {
        if denying {
            denyControls
        } else if dialog.isApproval || dialog.kind == "select" {
            selectControls
        } else if dialog.kind == "confirm" {
            confirmControls
        } else if dialog.kind == "multiselect" {
            multiselectControls
        } else if dialog.kind == "input" || dialog.kind == "editor" {
            textControls
        } else {
            textControls
        }
    }

    private var selectControls: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                Button {
                    submit(action: "submit", value: option)
                } label: {
                    Text(option)
                        .font(.system(size: PiTokens.fontSizeMd, weight: option == "Deny" ? .regular : .semibold))
                        .foregroundColor(option == "Deny" ? colors.ink : colors.canvas)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                        .background(option == "Deny" ? colors.surfaceMuted : colors.ink)
                        .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(sending)
            }
            if hasInlineFreeText {
                HStack(spacing: 8) {
                    TextField("Other (type your own)…", text: $text)
                        .font(.system(size: PiTokens.fontSizeMd))
                        .foregroundColor(colors.ink)
                        .disableAutocorrection(true)
                        .padding(.horizontal, 10)
                        .frame(minHeight: 42)
                        .background(colors.codeBg)
                        .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                    Button("Submit") {
                        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty { submit(action: "submit", value: trimmed) }
                    }
                    .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                    .foregroundColor(colors.canvas)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 42)
                    .background(colors.ink)
                    .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                    .buttonStyle(.plain)
                    .disabled(sending || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            if let total = dialog.optionsTotal, total > dialog.options.count {
                Text("\(total - dialog.options.count) more options weren't sent; select them on your computer")
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.muted)
            }
        }
    }

    private var confirmControls: some View {
        HStack(spacing: 8) {
            Button {
                submit(action: "allow")
            } label: {
                Text("Allow")
                    .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                    .foregroundColor(colors.canvas)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 44)
                    .background(colors.ink)
                    .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(sending)

            Button {
                withAnimation(.easeInOut(duration: 0.15)) { denying = true }
            } label: {
                Text("Deny")
                    .font(.system(size: PiTokens.fontSizeMd))
                    .foregroundColor(colors.ink)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 44)
                    .background(colors.surfaceMuted)
                    .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(sending)
        }
    }

    private var multiselectControls: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                let on = checked.contains(option)
                let atMax = !on && checked.count >= maxSelect
                Button {
                    if on { checked.remove(option) }
                    else if checked.count < maxSelect { checked.insert(option) }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: on ? "checkmark.square.fill" : "square")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundColor(on ? colors.ink : colors.muted)
                        Text(option)
                            .font(.system(size: PiTokens.fontSizeMd))
                            .foregroundColor(atMax ? colors.muted : colors.ink)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(colors.surfaceMuted)
                    .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(sending || atMax)
            }
            if let total = dialog.optionsTotal, total > dialog.options.count {
                Text("\(total - dialog.options.count) more options weren't sent; select them on your computer")
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.muted)
            }
            HStack(spacing: 8) {
                Text("Selected \(checked.count) · min \(minSelect) · max \(maxSelect)")
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.muted)
                Spacer()
                Button("Confirm") {
                    let selected = options.filter { checked.contains($0) }
                    submit(action: "submit", values: selected)
                }
                .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                .foregroundColor(colors.canvas)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(colors.ink)
                .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                .buttonStyle(.plain)
                .disabled(sending || checked.count < minSelect)
            }
        }
    }

    private var textControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            if dialog.kind == "editor" {
                TextEditor(text: $text)
                    .font(.system(size: PiTokens.fontSizeMd))
                    .foregroundColor(colors.ink)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(minHeight: 100)
                    .background(colors.codeBg)
                    .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
            } else {
                TextField(dialog.placeholder.isEmpty ? "Enter an answer…" : dialog.placeholder, text: $text)
                    .font(.system(size: PiTokens.fontSizeMd))
                    .foregroundColor(colors.ink)
                    .disableAutocorrection(true)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(colors.codeBg)
                    .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
            }
            HStack {
                Spacer()
                Button("Submit") {
                    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    if dialog.kind != "input" || !trimmed.isEmpty {
                        submit(action: "submit", value: text)
                    }
                }
                .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                .foregroundColor(colors.canvas)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(colors.ink)
                .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                .buttonStyle(.plain)
                .disabled(sending || (dialog.kind == "input" && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
            }
        }
    }

    private var denyControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Reason for rejection (optional, visible only to people)", text: $denyNote)
                .font(.system(size: PiTokens.fontSizeMd))
                .foregroundColor(colors.ink)
                .disableAutocorrection(true)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(colors.codeBg)
                .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
            HStack(spacing: 8) {
                Spacer()
                Button("Cancel") {
                    withAnimation(.easeInOut(duration: 0.15)) { denying = false }
                }
                .font(.system(size: PiTokens.fontSizeMd))
                .foregroundColor(colors.ink)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(colors.surfaceMuted)
                .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                .buttonStyle(.plain)
                .disabled(sending)
                Button("Confirm rejection") {
                    let trimmed = denyNote.trimmingCharacters(in: .whitespacesAndNewlines)
                    submit(action: "deny", note: trimmed.isEmpty ? nil : trimmed)
                }
                .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                .foregroundColor(colors.canvas)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(colors.danger)
                .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                .buttonStyle(.plain)
                .disabled(sending)
            }
        }
    }

    private func submit(action: String, value: String? = nil, values: [String]? = nil, note: String? = nil) {
        guard !sending else { return }
        sending = true
        store.answerDialog(dialog, action: action, value: value, values: values, note: note)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            sending = false
        }
    }
}

struct PiImageGridView: View {
    let images: [BridgeImage]
    var height: CGFloat = 150

    var body: some View {
        if images.count == 1, let image = images.first {
            PiImageItemView(image: image, height: height)
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 8) {
                    ForEach(Array(images.enumerated()), id: \.offset) { _, image in
                        PiImageItemView(image: image, height: height)
                    }
                }
            }
        }
    }
}

struct PiImageItemView: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.colorScheme) private var colorScheme
    let image: BridgeImage
    let height: CGFloat
    @State private var loading = false
    @State private var error = ""
    @State private var showLightbox = false

    private var canLoad: Bool {
        !image.entryId.isEmpty && (image.blockIndex ?? -1) >= 0
    }

    private var bytesLabel: String {
        guard let bytes = image.bytes, bytes > 0 else { return "" }
        if bytes >= 1024 * 1024 {
            return String(format: " (%.1f MB)", Double(bytes) / 1048576.0)
        }
        let kb = max(1, Int((Double(bytes) / 1024.0).rounded()))
        return " (\(kb) KB)"
    }

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        if let decoded = decodedImage() {
            Button {
                showLightbox = true
            } label: {
                Image(uiImage: decoded)
                    .resizable()
                    .scaledToFit()
                    .frame(height: height)
                    .frame(maxWidth: 280)
                    .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusCard, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: PiTokens.radiusCard, style: .continuous)
                            .stroke(colors.strokeSoft, lineWidth: 0.5)
                    )
            }
            .buttonStyle(.plain)
            .fullScreenCover(isPresented: $showLightbox) {
                ZStack {
                    Color.black.ignoresSafeArea()
                    Image(uiImage: decoded)
                        .resizable()
                        .scaledToFit()
                        .padding(16)
                    VStack {
                        HStack {
                            Spacer()
                            Button {
                                showLightbox = false
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(.white)
                                    .frame(width: 38, height: 38)
                                    .background(Circle().fill(Color.white.opacity(0.18)))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Close image")
                        }
                        .padding(.horizontal, 18)
                        .padding(.top, 12)
                        Spacer()
                    }
                }
                .preferredColorScheme(.dark)
            }
        } else if image.omitted {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Image(systemName: "photo.badge.exclamationmark")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(colors.muted)
                    Text("Image omitted\(bytesLabel)")
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.ink2)
                    Spacer(minLength: 0)
                }
                if !error.isEmpty {
                    Text(error)
                        .font(.system(size: PiTokens.fontSizeXs))
                        .foregroundColor(colors.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if canLoad {
                    Button {
                        loadOriginal()
                    } label: {
                        HStack(spacing: 6) {
                            if loading {
                                ProgressView().controlSize(.small)
                            }
                            Text(loading ? "Loading original…" : (error.isEmpty ? "Load original" : "Retry"))
                                .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                        }
                        .foregroundColor(colors.ink)
                        .padding(.horizontal, 12)
                        .frame(height: 30)
                    }
                    .buttonStyle(.plain)
                    .piGlassPill(colors, interactive: true)
                    .disabled(loading)
                }
            }
            .padding(12)
            .frame(maxWidth: 260, alignment: .leading)
            .piSheetCard(colors, radius: PiTokens.radiusCard)
        } else {
            HStack(spacing: 8) {
                Image(systemName: "photo")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(colors.muted)
                Text("Image unavailable")
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.ink2)
            }
            .padding(12)
            .piSheetCard(colors, radius: PiTokens.radiusCard)
        }
    }

    private func decodedImage() -> UIImage? {
        if let cached = store.imageCache[store.imageCacheKey(image)] { return cached }
        guard !image.data.isEmpty, let data = Data(base64Encoded: image.data) else { return nil }
        return UIImage(data: data)
    }

    private func loadOriginal() {
        guard canLoad, !loading else { return }
        loading = true
        error = ""
        store.fetchOriginalImage(image) { ok, message in
            loading = false
            if !ok { error = message ?? "Failed to load original image" }
        }
    }
}

struct ComposerView: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.colorScheme) private var colorScheme
    var onOpenPalette: () -> Void = {}
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var activeSheet: ComposerSheet?
    @State private var showAttachMenu = false
    @State private var showPhotoPicker = false
    @State private var showTextFileImporter = false
    @State private var attaching = false
    @State private var slashGroups: [BridgeSlashGroup] = []
    @State private var mentionCandidates: [BridgeFileRef] = []
    @State private var suggestionToken = 0
    @State private var showRenameAlert = false
    @State private var renameText = ""
    @State private var showCloneConfirm = false
    @FocusState private var composerFocused: Bool

    private enum ComposerSheet: Identifiable {
        case model
        case queue
        case tasks
        case mention
        case settings
        case newChat
        case usage
        case tree
        case hostInfo(String)
        case inspect
        case compact
        case sessionMenu(Bool)

        var id: String {
            switch self {
            case .model: return "model"
            case .queue: return "queue"
            case .tasks: return "tasks"
            case .mention: return "mention"
            case .settings: return "settings"
            case .newChat: return "newChat"
            case .usage: return "usage"
            case .tree: return "tree"
            case .hostInfo(let kind): return "hostInfo-\(kind)"
            case .inspect: return "inspect"
            case .compact: return "compact"
            case .sessionMenu(let fork): return "sessionMenu-\(fork)"
            }
        }
    }

    private var hasText: Bool {
        !store.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var hasContent: Bool {
        hasText || store.pendingImageCount > 0 || !store.pendingFiles.isEmpty
    }

    private var hasRunningTasks: Bool {
        store.tasks.contains { $0.status == "in_progress" }
    }

    private var taskPillLabel: String {
        let done = store.taskProgress?.completed ?? store.tasks.filter { $0.status == "completed" }.count
        let total = store.taskProgress?.total ?? store.tasks.count
        return "Tasks \(done)/\(total)"
    }

    private var subagentPillLabel: String {
        store.subagents.count > 1 ? "Subagents \(store.subagents.count)" : "Subagent 1"
    }

    private var modelLabel: String {
        let name = store.modelMeta?.displayName ?? store.model
        if name.isEmpty { return "" }
        let short = name.split(separator: "/").last.map(String.init) ?? name
        return short.count > 20 ? String(short.prefix(19)) + "…" : short
    }

    private var slashQuery: String? {
        let text = store.draft
        guard text.hasPrefix("/"), !text.contains(where: { $0.isWhitespace }) else { return nil }
        return String(text.dropFirst())
    }

    private var mentionTrigger: (query: String, at: Int)? {
        let text = store.draft
        guard slashQuery == nil, store.pendingFiles.count < 10, let at = text.lastIndex(of: "@") else { return nil }
        let after = text[text.index(after: at)...]
        if after.contains(where: { $0.isWhitespace }) { return nil }
        if at != text.startIndex {
            let prev = text[text.index(before: at)]
            if prev.isLetter || prev.isNumber || prev == "@" || prev == "/" { return nil }
        }
        let offset = text.distance(from: text.startIndex, to: at)
        return (String(after), offset)
    }

    private var visibleMentionCandidates: [BridgeFileRef] {
        guard let trigger = mentionTrigger else { return [] }
        let q = trigger.query.lowercased()
        let filtered = q.isEmpty ? mentionCandidates : mentionCandidates.filter {
            $0.label.lowercased().contains(q) || $0.path.lowercased().contains(q)
        }
        return Array(filtered.prefix(8))
    }

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        VStack(spacing: 6) {
            if slashQuery != nil && !slashGroups.isEmpty {
                slashSuggestionPanel(colors: colors)
            } else if mentionTrigger != nil && !visibleMentionCandidates.isEmpty {
                mentionSuggestionPanel(colors: colors)
            }
            if !store.queue.summary.isEmpty || hasRunningTasks || !store.subagents.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        if !store.queue.summary.isEmpty {
                            trayPill(label: store.queue.summary, icon: "list.bullet", colors: colors) {
                                activeSheet = .queue
                            }
                        }
                        if hasRunningTasks {
                            trayPill(label: taskPillLabel, icon: "checklist", colors: colors) {
                                activeSheet = .tasks
                            }
                        }
                        if !store.subagents.isEmpty {
                            trayPill(label: subagentPillLabel, icon: "person.2", colors: colors) {
                                activeSheet = .tasks
                            }
                        }
                    }
                    .padding(.horizontal, 18)
                }
                .padding(.top, 2)
            }
            if !store.pendingImagePreviews.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(store.pendingImagePreviews.enumerated()), id: \.element.id) { index, preview in
                            ZStack(alignment: .topTrailing) {
                                Group {
                                    if let image = preview.image {
                                        Image(uiImage: image)
                                            .resizable()
                                            .scaledToFill()
                                    } else {
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(colors.surface)
                                            .overlay(
                                                Image(systemName: "photo")
                                                    .foregroundColor(colors.muted)
                                            )
                                    }
                                }
                                .frame(width: 56, height: 56)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                Button {
                                    store.removeImage(at: index)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 18, weight: .semibold))
                                        .foregroundColor(colors.ink)
                                        .background(Circle().fill(colors.canvas))
                                }
                                .buttonStyle(.plain)
                                .offset(x: 6, y: -6)
                            }
                        }
                    }
                    .padding(.top, 6)
                    .padding(.horizontal, 18)
                }
            }

            if !store.pendingFiles.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(store.pendingFiles) { file in
                            HStack(spacing: 5) {
                                Image(systemName: "at")
                                    .font(.system(size: 10, weight: .semibold))
                                Text(file.label)
                                    .font(.system(size: PiTokens.fontSizeSm, weight: .medium))
                                    .lineLimit(1)
                                Button {
                                    store.removePendingFile(file.path)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundColor(colors.muted)
                                }
                                .buttonStyle(.plain)
                            }
                            .foregroundColor(colors.ink2)
                            .padding(.horizontal, 10)
                            .frame(height: 30)
                            .background(colors.surface)
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(colors.strokeSoft, lineWidth: 0.5))
                        }
                    }
                    .padding(.horizontal, 18)
                }
            }
            HStack(alignment: .bottom, spacing: 8) {
                Button {
                    showAttachMenu = true
                } label: {
                    Group {
                        if attaching {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "plus")
                                .font(.system(size: 20, weight: .regular))
                                .foregroundColor(colors.ink)
                        }
                    }
                    .frame(width: 32, height: 36)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Attach")

                TextField(
                    "",
                    text: $store.draft,
                    prompt: Text("Message Pi…").foregroundColor(colors.muted),
                    axis: .vertical
                )
                .font(.system(size: PiTokens.fontSizeBase))
                .foregroundColor(colors.ink)
                .tint(colors.accent)
                .lineLimit(1...5)
                .padding(.vertical, 8)
                .focused($composerFocused)

                if !modelLabel.isEmpty {
                    Button {
                        activeSheet = .model
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "cpu")
                                .font(.system(size: 11, weight: .medium))
                            Text(modelLabel)
                                .font(.system(size: PiTokens.fontSizeXs, weight: .medium))
                                .lineLimit(1)
                        }
                        .foregroundColor(colors.muted)
                        .padding(.horizontal, 8)
                        .frame(height: 30)
                        .background(colors.surface)
                        .clipShape(Capsule())
                        .fixedSize(horizontal: true, vertical: false)
                    }
                    .buttonStyle(.plain)
                    .layoutPriority(1)
                    .padding(.bottom, 2)
                    .accessibilityLabel("Switch model")
                }

                Button {
                    if store.isStreaming {
                        store.stop()
                    } else if hasContent {
                        submit()
                    }
                } label: {
                    Image(systemName: store.isStreaming ? "stop.fill" : (hasContent ? "arrow.up" : "mic"))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(colors.canvas)
                        .frame(width: 34, height: 34)
                        .background(hasContent || store.isStreaming ? colors.ink : colors.muted)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(!hasContent && !store.isStreaming)
                .accessibilityLabel(store.isStreaming ? "Stop" : (hasContent ? "Send" : "Voice"))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .piGlassSurface(
                AnyShape(RoundedRectangle(cornerRadius: PiTokens.radiusComposer, style: .continuous)),
                fallbackFill: colors.composerBg,
                fallbackStroke: colors.strokeSoft,
                interactive: true
            )
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .onAppear {
            refreshSuggestions()
        }
        .onChange(of: store.draft) { _ in
            store.syncDraftToEngine()
            refreshSuggestions()
        }
        .onChange(of: store.roomId) { _ in
            slashGroups = []
            mentionCandidates = []
            refreshSuggestions()
        }
        .onChange(of: selectedPhoto) { item in
            guard let item else { return }
            attaching = true
            Task { @MainActor in
                let loaded = try? await item.loadTransferable(type: Data.self)
                attaching = false
                selectedPhoto = nil
                guard let loaded, let prepared = ComposerView.preparedJPEG(loaded) else {
                    store.flash("Could not read the selected photo")
                    return
                }
                store.addImageData(prepared, mimeType: "image/jpeg") { ok, message in
                    if !ok { store.flash(message ?? "Could not attach image") }
                }
            }
        }
        .sheet(item: $activeSheet) { sheet in
            sheetView(sheet)
                .environmentObject(store)
                .preferredColorScheme(store.theme.colorScheme)
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $selectedPhoto, matching: .images)
        .confirmationDialog("Attach", isPresented: $showAttachMenu, titleVisibility: .hidden) {
            Button("Photo library") { showPhotoPicker = true }
            Button("File reference") { activeSheet = .mention }
            Button("Text file") { showTextFileImporter = true }
            Button("Cancel", role: .cancel) {}
        }
        .fileImporter(isPresented: $showTextFileImporter, allowedContentTypes: [.item]) { result in
            handleTextFileImport(result)
        }
        .alert("Rename session", isPresented: $showRenameAlert) {
            TextField("Session name", text: $renameText)
            Button("Save") {
                store.renameSession(renameText) { ok, message in
                    if !ok { store.flash(message ?? "Rename failed") }
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Clone current branch?", isPresented: $showCloneConfirm) {
            Button("Clone") {
                store.cloneSession { ok, message in
                    if !ok { store.flash(message ?? "Clone failed") }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Copies the current branch into a new session. The new session will appear in the list.")
        }
    }

    @ViewBuilder
    private func sheetView(_ sheet: ComposerSheet) -> some View {
        switch sheet {
        case .model:
            PiModelPickerView()
        case .queue:
            PiQueueSheet()
        case .tasks:
            PiTasksSheet()
        case .mention:
            PiMentionSheet()
        case .settings:
            SettingsSheetView()
        case .newChat:
            PiNewChatView()
        case .usage:
            PiUsageView()
        case .tree:
            PiTreeSheet()
        case .hostInfo(let kind):
            PiHostInfoSheet(kind: kind)
        case .inspect:
            PiInspectSheet()
        case .compact:
            PiCompactSheet()
        case .sessionMenu(let startWithFork):
            PiSessionMenuView(startWithFork: startWithFork)
        }
    }

    private func slashSuggestionPanel(colors: PiColorTokens) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(slashGroups.enumerated()), id: \.offset) { _, group in
                    if !group.title.isEmpty {
                        Text(group.title.uppercased())
                            .font(.system(size: PiTokens.fontSizeXs, weight: .semibold))
                            .foregroundColor(colors.muted)
                            .padding(.horizontal, 10)
                            .padding(.top, 8)
                            .padding(.bottom, 3)
                    }
                    ForEach(group.rows) { row in
                        Button {
                            selectSlashRow(row)
                        } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(row.name)
                                    .font(.system(size: PiTokens.fontSizeSm, weight: .semibold, design: .monospaced))
                                    .foregroundColor(colors.ink)
                                Text(row.desc)
                                    .font(.system(size: PiTokens.fontSizeXs))
                                    .foregroundColor(colors.muted)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.bottom, 6)
        }
        .frame(maxHeight: 220)
        .piSheetCard(colors, radius: PiTokens.radiusControl)
    }

    private func mentionSuggestionPanel(colors: PiColorTokens) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(visibleMentionCandidates) { file in
                    Button {
                        insertMention(file)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "doc.text")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(colors.muted)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(file.label)
                                    .font(.system(size: PiTokens.fontSizeSm, weight: .medium))
                                    .foregroundColor(colors.ink)
                                    .lineLimit(1)
                                if file.label != file.path {
                                    Text(file.path)
                                        .font(.system(size: PiTokens.fontSizeXs))
                                        .foregroundColor(colors.muted)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 4)
        }
        .frame(maxHeight: 200)
        .piSheetCard(colors, radius: PiTokens.radiusControl)
    }

    private func trayPill(label: String, icon: String, colors: PiColorTokens, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .medium))
                Text(label)
                    .font(.system(size: PiTokens.fontSizeXs, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundColor(colors.ink2)
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(colors.surface)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(colors.strokeSoft, lineWidth: 0.5))
        }
        .buttonStyle(.plain)
    }

    private func refreshSuggestions() {
        suggestionToken += 1
        let token = suggestionToken
        if let query = slashQuery {
            mentionCandidates = []
            let capture = query
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                guard token == suggestionToken else { return }
                store.loadSlashCandidates(query: capture) { groups in
                    guard token == suggestionToken else { return }
                    slashGroups = groups
                }
            }
        } else if let trigger = mentionTrigger {
            slashGroups = []
            let capture = trigger.query
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                guard token == suggestionToken else { return }
                store.loadMentionCandidates(query: capture) { files, message in
                    guard token == suggestionToken else { return }
                    mentionCandidates = message == nil ? files : []
                }
            }
        } else {
            slashGroups = []
            mentionCandidates = []
        }
    }

    private func selectSlashRow(_ row: BridgeSlashRow) {
        store.runSlashRow(row, draft: store.draft) { result, error in
            handleSlashResult(result, error: error)
        }
    }

    private func insertMention(_ file: BridgeFileRef) {
        guard let trigger = mentionTrigger else { return }
        let start = store.draft.index(store.draft.startIndex, offsetBy: trigger.at)
        store.draft = String(store.draft[..<start]) + "@\(file.path) "
        mentionCandidates = []
        composerFocused = true
        if !store.pendingFiles.contains(where: { $0.path == file.path }) {
            store.addPendingFile(file.path) { ok, message in
                if !ok { store.flash(message ?? "Could not attach file reference") }
            }
        }
    }

    private func submit() {
        if store.isStreaming {
            store.stop()
            return
        }
        guard hasContent else { return }
        let raw = store.draft.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.hasPrefix("/") {
            store.runSlashInput(raw) { result, error in
                if let error, !error.isEmpty {
                    store.flash(error)
                    return
                }
                if let result, result.handled {
                    handleSlashResult(result, error: nil)
                    return
                }
                store.send()
            }
        } else {
            store.send()
        }
    }

    private func handleSlashResult(_ result: BridgeSlashResult?, error: String?) {
        if let error, !error.isEmpty {
            store.flash(error)
            return
        }
        guard let result else { return }
        guard result.handled else { return }
        if let fill = result.fillDraft {
            store.draft = fill
            composerFocused = true
        } else if result.clearDraft {
            store.draft = ""
        }
        if let notice = result.notice, !notice.isEmpty {
            store.flash(notice)
        }
        switch result.action {
        case "model":
            activeSheet = .model
        case "new":
            activeSheet = .newChat
        case "palette":
            onOpenPalette()
        case "regenerate":
            store.regenerate { ok, message in
                if !ok { store.flash(message ?? "Regenerate answer failed") }
            }
        case "copy":
            let text = result.copyText ?? ""
            UIPasteboard.general.string = text
            store.flash(text.isEmpty ? "No response to copy yet" : "Copied the previous response")
        case "dialog":
            handleDialog(result.dialog)
        default:
            break
        }
    }

    private func handleDialog(_ dialog: String?) {
        guard let dialog else { return }
        switch dialog {
        case "compact":
            activeSheet = .compact
        case "tree":
            activeSheet = .tree
        case "usage":
            activeSheet = .usage
        case "system":
            activeSheet = .hostInfo("systemPrompt")
        case "settings":
            activeSheet = .hostInfo("hostSettings")
        case "session":
            activeSheet = .hostInfo("sessionState")
        case "tools":
            activeSheet = .settings
        case "fork":
            activeSheet = .sessionMenu(true)
        case "clone":
            showCloneConfirm = true
        case "rename":
            if !store.roomId.isEmpty {
                renameText = store.currentTitle
                showRenameAlert = true
            }
        default:
            break
        }
    }

    private func handleTextFileImport(_ result: Result<URL, Error>) {
        guard let url = try? result.get() else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let name = url.lastPathComponent
        if let values = try? url.resourceValues(forKeys: [.fileSizeKey]),
           let size = values.fileSize, size > 64 * 1024 {
            store.flash("\(name) exceeds 64 KB and wasn’t inserted")
            return
        }
        guard let data = try? Data(contentsOf: url) else {
            store.flash("Could not read file")
            return
        }
        store.insertTextFile(name: name, data: data) { ok, error, warning in
            if !ok {
                store.flash(error ?? "Could not read file")
            } else if let warning, !warning.isEmpty {
                store.flash(warning)
            }
        }
    }

    private static func preparedJPEG(_ data: Data) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let maxDimension: CGFloat = 1600
        let largest = max(image.size.width, image.size.height)
        let scale = largest > maxDimension ? maxDimension / largest : 1
        let target = CGSize(width: max(1, image.size.width * scale), height: max(1, image.size.height * scale))
        let renderer = UIGraphicsImageRenderer(size: target)
        let resized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return resized.jpegData(compressionQuality: 0.72)
    }
}
