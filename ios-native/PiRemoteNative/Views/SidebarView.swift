import SwiftUI
import UIKit

struct SidebarRoom: Identifiable, Equatable {
    let id: String
    let title: String
    let subtitle: String
    var active: Bool = false
}

struct SidebarView: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.colorScheme) private var colorScheme
    let onClose: () -> Void
    let onOpenSearch: () -> Void
    let onOpenInbox: () -> Void
    let onOpenScheduled: () -> Void
    let onOpenDevices: () -> Void
    let onOpenUsage: () -> Void
    let onOpenNewChat: () -> Void
    let onOpenSessionMenu: () -> Void
    let onSettings: () -> Void
    let onConnection: () -> Void
    @State private var renameTarget: BridgeSession?
    @State private var renameText = ""
    @State private var showRename = false
    @State private var deleteTarget: BridgeSession?
    @State private var showDeleteConfirm = false
    @State private var exportTarget: BridgeSession?
    @State private var showTree = false

    private var inboxBadge: Int {
        store.inboxSections.reduce(0) { $0 + $1.rows.count }
    }

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Pi-Remote")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(colors.ink)
                Spacer()
                Button(action: onOpenSearch) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(colors.ink)
                        .frame(width: 40, height: 40)
                        .piGlassSurface(AnyShape(Circle()), fallbackFill: colors.surface, fallbackStroke: colors.stroke, interactive: true)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Search")
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, 14)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(spacing: 2) {
                        navRow(icon: "bubble.left.and.bubble.right", title: "Chats", colors: colors, action: onClose)
                        navRow(icon: "tray", title: "Inbox", badge: inboxBadge, colors: colors, action: onOpenInbox)
                        navRow(icon: "clock", title: "Scheduled", colors: colors, action: onOpenScheduled)
                        navRow(icon: "desktopcomputer", title: "Devices", colors: colors, action: onOpenDevices)
                        navRow(icon: "chart.bar", title: "Usage", colors: colors, action: onOpenUsage)
                        navRow(icon: "slider.horizontal.3", title: "Customize", colors: colors, action: onSettings)
                        navRow(icon: "wifi", title: "Connection", colors: colors, action: onConnection)
                    }
                    .padding(.horizontal, 8)

                    sectionLabel("Recents", colors: colors)
                    VStack(spacing: 4) {
                        if store.sessions.isEmpty {
                            Text(store.authed ? "No sessions yet" : "Connect to see sessions")
                                .font(.system(size: PiTokens.fontSizeSm))
                                .foregroundColor(colors.muted)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 8)
                        }
                        ForEach(store.sessions) { row in
                            sessionRow(row, colors: colors)
                        }
                    }
                    .padding(.horizontal, 8)
                }
                .padding(.top, 2)
                .padding(.bottom, 12)
            }

            Spacer(minLength: 8)

            HStack {
                Button(action: onOpenNewChat) {
                    HStack(spacing: 8) {
                        Image(systemName: "square.and.pencil")
                            .font(.system(size: 16, weight: .semibold))
                        Text("New chat")
                            .font(.system(size: PiTokens.fontSizeBase, weight: .semibold))
                    }
                    .foregroundColor(colors.canvas)
                    .padding(.horizontal, 16)
                    .frame(height: 46)
                    .piGlassSurface(AnyShape(Capsule()), fallbackFill: colors.ink, fallbackStroke: .clear, interactive: true, tint: colors.ink)
                }
                .buttonStyle(.plain)

                Spacer()

                Button(action: onSettings) {
                    Text("π")
                        .font(.system(size: 19, weight: .bold, design: .serif))
                        .foregroundColor(.white)
                        .frame(width: 42, height: 42)
                        .piGlassSurface(AnyShape(Circle()), fallbackFill: Color(hex: "#8A6A2F"), fallbackStroke: .clear, interactive: true, tint: Color(hex: "#8A6A2F"))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Settings")
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 14)
        }
        .background(colors.canvas.ignoresSafeArea())
        .sheet(item: $exportTarget) { row in
            PiExportSheet(
                sessionId: row.id,
                deviceId: row.deviceId,
                title: row.title,
                isCurrent: row.current || row.id == store.roomId
            )
            .environmentObject(store)
        }
        .sheet(isPresented: $showTree) {
            PiTreeSheet().environmentObject(store)
        }
        .alert("Rename session", isPresented: $showRename) {
            TextField("Session name", text: $renameText)
            Button("Save") {
                guard let target = renameTarget else { return }
                store.renameSession(target, name: renameText) { ok, message in
                    if !ok { store.flash(message ?? "Rename failed") }
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Delete session?", isPresented: $showDeleteConfirm) {
            Button("Delete", role: .destructive) {
                guard let target = deleteTarget else { return }
                store.deleteSession(target) { ok, message in
                    store.flash(message ?? (ok ? "Deleted" : "Delete failed"))
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("“\(deleteTarget?.title ?? "This session")” will be deleted from its device. This cannot be undone.")
        }
    }

    @ViewBuilder
    private func rowContextMenu(_ row: BridgeSession, colors: PiColorTokens) -> some View {
        let current = row.current || row.id == store.roomId
        if current {
            Button {
                onOpenSessionMenu()
            } label: {
                Label("Session menu", systemImage: "ellipsis.circle")
            }
        }
        Button {
            renameTarget = row
            renameText = row.title
            showRename = true
        } label: {
            Label("Rename…", systemImage: "pencil")
        }
        .disabled(current && store.isStreaming)
        if !current {
            Button {
                store.forkSessionFile(row) { ok, message in
                    store.flash(message ?? (ok ? "Branched into a new session" : "Branching failed"))
                }
            } label: {
                Label("Fork to new session", systemImage: "arrow.triangle.branch")
            }
            .disabled(row.busy)
        }
        Button {
            exportTarget = row
        } label: {
            Label("Export…", systemImage: "square.and.arrow.up")
        }
        if current {
            Button {
                showTree = true
            } label: {
                Label("Session tree…", systemImage: "list.bullet.indent")
            }
        }
        Button {
            onOpenScheduled()
        } label: {
            Label("Scheduled messages", systemImage: "clock")
        }
        Button {
            UIPasteboard.general.string = row.id
            store.flash("Session ID copied")
        } label: {
            Label("Copy session ID", systemImage: "number")
        }
        if !row.cwd.isEmpty {
            Button {
                UIPasteboard.general.string = row.cwd
                store.flash("Working directory copied")
            } label: {
                Label("Copy working directory", systemImage: "folder")
            }
        }
        if !current {
            Divider()
            Button(role: .destructive) {
                deleteTarget = row
                showDeleteConfirm = true
            } label: {
                Label("Delete…", systemImage: "trash")
            }
        }
    }

    private func navRow(icon: String, title: String, badge: Int = 0, colors: PiColorTokens, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .medium))
                    .frame(width: 26)
                    .foregroundColor(colors.ink)
                Text(title)
                    .font(.system(size: PiTokens.fontSizeBase))
                    .foregroundColor(colors.ink)
                Spacer()
                if badge > 0 {
                    Text("\(badge)")
                        .font(.system(size: PiTokens.fontSizeXs, weight: .semibold))
                        .foregroundColor(colors.canvas)
                        .padding(.horizontal, 7)
                        .frame(minHeight: 20)
                        .background(colors.accent)
                        .clipShape(Capsule())
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func sessionRow(_ row: BridgeSession, colors: PiColorTokens) -> some View {
        let active = row.current || row.id == store.roomId
        let cwdName = row.cwd.split(separator: "/").last.map(String.init) ?? ""
        let subtitle = [cwdName, row.deviceName].filter { !$0.isEmpty }.joined(separator: " · ")
        return Button {
            store.openSession(row)
            onClose()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: row.online ? "bubble.left.fill" : "bubble.left")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(row.online ? colors.ink : colors.muted)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(row.title.isEmpty ? "Untitled session" : row.title)
                        .font(.system(size: PiTokens.fontSizeBase, weight: active ? .semibold : .regular))
                        .foregroundColor(colors.ink)
                        .lineLimit(1)
                    if !subtitle.isEmpty || row.enc == false {
                        Text([subtitle, row.enc == false ? "Unencrypted" : ""].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.system(size: PiTokens.fontSizeXs))
                            .foregroundColor(colors.muted)
                            .lineLimit(1)
                    }
                }
                Spacer()
                if row.busy {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(colors.muted)
                } else if row.online {
                    Circle()
                        .fill(colors.success)
                        .frame(width: 7, height: 7)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(active ? colors.surfaceActive : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu { rowContextMenu(row, colors: colors) }
    }

    private func sectionLabel(_ title: String, colors: PiColorTokens) -> some View {
        Text(title)
            .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
            .foregroundColor(colors.ink)
            .padding(.horizontal, 18)
            .padding(.top, 18)
            .padding(.bottom, 8)
    }
}
