import SwiftUI
import PhotosUI
import UIKit

// MARK: - Shared UI helpers

struct PiToastView: View {
    let message: String
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        Text(message)
            .font(.system(size: PiTokens.fontSizeSm, weight: .medium))
            .foregroundColor(colors.canvas)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(colors.ink.opacity(0.92))
            .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
            .shadow(color: Color.black.opacity(0.18), radius: 12, x: 0, y: 4)
            .padding(.horizontal, 24)
            .transition(.opacity.combined(with: .move(edge: .top)))
    }
}

struct PiSheetHeader: View {
    let title: String
    var trailingTitle: String = "Done"
    var onTrailing: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        HStack {
            Text(title)
                .font(.system(size: PiTokens.fontSizeLg, weight: .bold))
                .foregroundColor(colors.ink)
                .lineLimit(1)
            Spacer()
            Button(trailingTitle, action: onTrailing)
                .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                .foregroundColor(colors.ink)
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }
}

struct PiEmptyStateView: View {
    let title: String
    var subtitle: String = ""
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                .foregroundColor(colors.ink)
            if !subtitle.isEmpty {
                Text(subtitle)
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(colors.surfaceMuted)
        .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusCard, style: .continuous))
    }
}

private func piRelativeTime(_ ms: Double) -> String {
    guard ms > 0 else { return "" }
    let seconds = max(0, Int(Date().timeIntervalSince1970 - ms / 1000))
    if seconds < 60 { return "now" }
    if seconds < 3600 { return "\(seconds / 60)m" }
    if seconds < 86400 { return "\(seconds / 3600)h" }
    return "\(seconds / 86400)d"
}

private func piFormatTokens(_ value: Double) -> String {
    let n = max(0, value)
    if n >= 1_000_000 { return String(format: "%.1fM", n / 1_000_000) }
    if n >= 1_000 { return String(format: "%.1fK", n / 1_000) }
    return String(format: "%.0f", n)
}

func piFormatDateTime(_ ms: Double) -> String {
    guard ms > 0 else { return "—" }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "MMM d, HH:mm"
    return formatter.string(from: Date(timeIntervalSince1970: ms / 1000))
}

// MARK: - Search

struct PiSearchView: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var query = ""
    @State private var result: BridgeSearchResult?
    @State private var loading = false
    @State private var error = ""
    @State private var searchToken = 0

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        VStack(spacing: 0) {
            PiSheetHeader(title: "Search", trailingTitle: "Close") { dismiss() }
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(colors.muted)
                TextField("Search sessions and messages", text: $query)
                    .font(.system(size: PiTokens.fontSizeBase))
                    .foregroundColor(colors.ink)
                    .textInputAutocapitalization(.never)
                    .disableAutocorrection(true)
                    .onSubmit { runSearch(query) }
                if !query.isEmpty {
                    Button {
                        query = ""
                        runSearch("")
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(colors.muted)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(colors.surfaceMuted)
            .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
            .padding(.horizontal, 16)
            .padding(.bottom, 10)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    if loading && result == nil {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("Searching…")
                                .font(.system(size: PiTokens.fontSizeSm))
                                .foregroundColor(colors.muted)
                        }
                        .padding(.horizontal, 16)
                    }
                    if !error.isEmpty {
                        Text(error)
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.danger)
                            .padding(.horizontal, 16)
                    }
                    if let result {
                        if !result.titles.isEmpty {
                            Text(query.trimmingCharacters(in: .whitespaces).isEmpty ? "All sessions" : "Sessions")
                                .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                                .foregroundColor(colors.muted)
                                .padding(.horizontal, 16)
                            ForEach(result.titles) { row in
                                Button {
                                    store.openSession(row)
                                    dismiss()
                                } label: {
                                    HStack(alignment: .top, spacing: 10) {
                                        Image(systemName: row.online ? "bubble.left.fill" : "bubble.left")
                                            .font(.system(size: 15, weight: .medium))
                                            .foregroundColor(row.online ? colors.ink : colors.muted)
                                            .frame(width: 22)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(row.title)
                                                .font(.system(size: PiTokens.fontSizeBase, weight: row.current ? .semibold : .regular))
                                                .foregroundColor(colors.ink)
                                                .lineLimit(2)
                                                .multilineTextAlignment(.leading)
                                            if !row.cwd.isEmpty || !row.deviceName.isEmpty {
                                                Text([row.deviceName, row.cwd].filter { !$0.isEmpty }.joined(separator: " · "))
                                                    .font(.system(size: PiTokens.fontSizeXs))
                                                    .foregroundColor(colors.muted)
                                                    .lineLimit(1)
                                            }
                                        }
                                        Spacer(minLength: 0)
                                    }
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 8)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        } else if query.trimmingCharacters(in: .whitespaces).count < 2 {
                            PiEmptyStateView(title: "No matching sessions", subtitle: "Try a title or folder name.")
                                .padding(.horizontal, 16)
                        }
                        if !result.bodyError.isEmpty {
                            Text(result.bodyError)
                                .font(.system(size: PiTokens.fontSizeSm))
                                .foregroundColor(colors.warning)
                                .padding(.horizontal, 16)
                        }
                        if !result.body.isEmpty {
                            Text("Content matches")
                                .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                                .foregroundColor(colors.muted)
                                .padding(.horizontal, 16)
                            ForEach(result.body) { hit in
                                Button {
                                    store.openSearchHit(hit)
                                    dismiss()
                                } label: {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(hit.title)
                                            .font(.system(size: PiTokens.fontSizeBase, weight: .medium))
                                            .foregroundColor(colors.ink)
                                            .lineLimit(1)
                                        if let snippet = hit.snippets.first, !snippet.isEmpty {
                                            Text(snippet)
                                                .font(.system(size: PiTokens.fontSizeSm))
                                                .foregroundColor(colors.muted)
                                                .lineLimit(2)
                                                .multilineTextAlignment(.leading)
                                        }
                                        Text("\(hit.matchCount) matches · \(hit.cwd)")
                                            .font(.system(size: PiTokens.fontSizeXs))
                                            .foregroundColor(colors.muted)
                                            .lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 7)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        if !result.truncatedText.isEmpty {
                            Text(result.truncatedText)
                                .font(.system(size: PiTokens.fontSizeXs))
                                .foregroundColor(colors.warning)
                                .padding(.horizontal, 16)
                        }
                        if !result.partialText.isEmpty {
                            Text(result.partialText)
                                .font(.system(size: PiTokens.fontSizeXs))
                                .foregroundColor(colors.warning)
                                .padding(.horizontal, 16)
                        }
                        if query.trimmingCharacters(in: .whitespaces).count >= 2 && result.titles.isEmpty && result.body.isEmpty && result.bodyError.isEmpty && !loading {
                            PiEmptyStateView(title: "No results", subtitle: "No session titles or message content matched this query.")
                                .padding(.horizontal, 16)
                        }
                    }
                }
                .padding(.vertical, 6)
                .padding(.bottom, 24)
            }
        }
        .background(colors.canvas.ignoresSafeArea())
        .onAppear { runSearch("") }
        .onChange(of: query) { next in
            let trimmed = next.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.count < 2 {
                runSearch(next)
                return
            }
            searchToken += 1
            let token = searchToken
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                guard token == searchToken else { return }
                runSearch(next)
            }
        }
    }

    private func runSearch(_ text: String) {
        searchToken += 1
        let token = searchToken
        loading = true
        error = ""
        store.search(text) { next, message in
            guard token == searchToken else { return }
            loading = false
            if let message {
                error = message
                if result == nil {
                    result = BridgeSearchResult(query: text, titles: [], body: [], bodyError: "", truncatedText: "", partialText: "")
                }
            } else if let next {
                result = next
            }
        }
    }
}

// MARK: - Inbox

struct PiInboxView: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var error = ""

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        VStack(spacing: 0) {
            PiSheetHeader(title: "Inbox", trailingTitle: "Done") { dismiss() }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    if !error.isEmpty {
                        Text(error)
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.danger)
                            .padding(.horizontal, 16)
                    }
                    if store.inboxSections.isEmpty {
                        PiEmptyStateView(title: "Inbox is empty", subtitle: "Waiting prompts, errors, and unread completed turns appear here.")
                            .padding(.horizontal, 16)
                    }
                    ForEach(store.inboxSections) { section in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(section.label.uppercased())
                                .font(.system(size: PiTokens.fontSizeXs, weight: .semibold))
                                .foregroundColor(colors.muted)
                                .padding(.horizontal, 16)
                            VStack(spacing: 0) {
                                ForEach(section.rows) { row in
                                    inboxRow(row, colors: colors)
                                    if row.id != section.rows.last?.id {
                                        Rectangle().fill(colors.strokeSoft).frame(height: 0.5).padding(.leading, 56)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, 28)
            }
        }
        .background(colors.canvas.ignoresSafeArea())
    }

    private func inboxRow(_ row: BridgeInboxRow, colors: PiColorTokens) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: inboxIcon(row.kind))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(inboxColor(row.kind, colors: colors))
                    .frame(width: 22)
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.title)
                        .font(.system(size: PiTokens.fontSizeBase, weight: .medium))
                        .foregroundColor(colors.ink)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text(row.detail)
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.muted)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    if !row.timeLabel.isEmpty {
                        Text(row.timeLabel)
                            .font(.system(size: PiTokens.fontSizeXs))
                            .foregroundColor(colors.muted)
                    }
                }
                Spacer(minLength: 0)
                if row.dismissible {
                    Button {
                        store.dismissInboxRow(row)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(colors.muted)
                            .frame(width: 32, height: 32)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear")
                }
            }
            if !row.confirmDialogId.isEmpty {
                HStack(spacing: 8) {
                    Button("Allow") {
                        store.answerDialogInRoom(roomId: row.roomId, dialogId: row.confirmDialogId, action: "allow") { ok, message in
                            if !ok { error = message ?? "Failed to send answer" }
                        }
                    }
                    .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                    .foregroundColor(colors.canvas)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 36)
                    .background(colors.ink)
                    .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusSmall, style: .continuous))
                    .buttonStyle(.plain)

                    Button("Deny") {
                        store.answerDialogInRoom(roomId: row.roomId, dialogId: row.confirmDialogId, action: "deny") { ok, message in
                            if !ok { error = message ?? "Failed to send answer" }
                        }
                    }
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.ink)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 36)
                    .background(colors.surfaceMuted)
                    .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusSmall, style: .continuous))
                    .buttonStyle(.plain)
                }
                .padding(.leading, 32)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .onTapGesture {
            store.openInboxRow(row)
            dismiss()
        }
    }

    private func inboxIcon(_ kind: String) -> String {
        switch kind {
        case "waiting": return "questionmark.circle"
        case "error": return "exclamationmark.triangle"
        default: return "checkmark.circle"
        }
    }

    private func inboxColor(_ kind: String, colors: PiColorTokens) -> Color {
        switch kind {
        case "waiting": return colors.accent
        case "error": return colors.danger
        default: return colors.success
        }
    }
}

// MARK: - Scheduled

struct PiScheduledView: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var showCreate = false
    @State private var error = ""
    @State private var expandedId = ""
    @State private var fullTexts: [String: String] = [:]
    @State private var loadingTextId = ""

    private var canCreate: Bool {
        store.authed && !store.roomId.isEmpty && store.roomCryptoStatus.isEmpty && store.serverCaps.contains("room.schedule")
    }

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        VStack(spacing: 0) {
            HStack {
                Text("Scheduled")
                    .font(.system(size: PiTokens.fontSizeLg, weight: .bold))
                    .foregroundColor(colors.ink)
                Spacer()
                if canCreate {
                    Button("New") { showCreate = true }
                        .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                        .foregroundColor(colors.ink)
                }
                Button("Done") { dismiss() }
                    .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                    .foregroundColor(colors.ink)
                    .padding(.leading, 12)
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 10)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if !error.isEmpty {
                        Text(error)
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.danger)
                            .padding(.horizontal, 16)
                    }
                    if !store.roomId.isEmpty && !store.roomCryptoStatus.isEmpty {
                        Text("Plaintext scheduled messages are not supported in encrypted sessions")
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.muted)
                            .padding(.horizontal, 16)
                    }
                    if store.schedules.isEmpty {
                        PiEmptyStateView(title: "No scheduled messages", subtitle: canCreate ? "Tap New to schedule a message for the active session." : "Open a plaintext session to create a scheduled message.")
                            .padding(.horizontal, 16)
                    }
                    ForEach(store.schedules) { entry in
                        scheduleCard(entry, colors: colors)
                            .padding(.horizontal, 16)
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, 28)
            }
        }
        .background(colors.canvas.ignoresSafeArea())
        .sheet(isPresented: $showCreate) {
            PiScheduleCreateView().environmentObject(store)
        }
    }

    private func scheduleCard(_ entry: BridgeSchedule, colors: PiColorTokens) -> some View {
        let expanded = expandedId == entry.id
        return VStack(alignment: .leading, spacing: 6) {
            Text(entry.roomTitle)
                .font(.system(size: PiTokens.fontSizeXs, weight: .semibold))
                .foregroundColor(colors.muted)
                .lineLimit(1)
            HStack(alignment: .top, spacing: 8) {
                Button {
                    toggleText(entry)
                } label: {
                    HStack(alignment: .top, spacing: 6) {
                        if entry.hasText {
                            Image(systemName: expanded ? "chevron.down" : "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(colors.muted)
                                .padding(.top, 3)
                        }
                        Text(expanded ? (fullTexts[entry.id] ?? entry.displayText) : entry.displayText)
                            .font(.system(size: PiTokens.fontSizeBase))
                            .foregroundColor(colors.ink)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .buttonStyle(.plain)
                if entry.cancelable {
                    Button(entry.cancelLabel) {
                        store.cancelSchedule(entry.id) { ok, message in
                            if !ok { error = message ?? "Failed to cancel scheduled message" }
                        }
                    }
                    .font(.system(size: PiTokens.fontSizeSm, weight: .medium))
                    .foregroundColor(colors.muted)
                    .buttonStyle(.plain)
                }
            }
            if loadingTextId == entry.id {
                Text("Fetching full text…")
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.muted)
            }
            Text(entry.status)
                .font(.system(size: PiTokens.fontSizeSm))
                .foregroundColor(entry.state == "failed" ? colors.danger : colors.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(colors.surfaceMuted)
        .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusCard, style: .continuous))
    }

    private func toggleText(_ entry: BridgeSchedule) {
        if expandedId == entry.id {
            expandedId = ""
            return
        }
        if !entry.hasText || fullTexts[entry.id] != nil {
            expandedId = entry.id
            return
        }
        expandedId = entry.id
        loadingTextId = entry.id
        store.fetchScheduleText(entry.id) { text, message in
            loadingTextId = ""
            if let text {
                fullTexts[entry.id] = text
            } else {
                expandedId = ""
                error = message ?? "Could not load the message"
            }
        }
    }
}

struct PiScheduleCreateView: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var text = ""
    @State private var kind = "once"
    @State private var whenDate = Date().addingTimeInterval(600)
    @State private var minutes = "20"
    @State private var maxFires = ""
    @State private var expireHours = ""
    @State private var error = ""
    @State private var saving = false

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        VStack(spacing: 0) {
            PiSheetHeader(title: "New schedule", trailingTitle: "Cancel") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if !error.isEmpty {
                        Text(error)
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.danger)
                    }
                    Text("Message to send when due")
                        .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                        .foregroundColor(colors.muted)
                    TextEditor(text: $text)
                        .font(.system(size: PiTokens.fontSizeBase))
                        .foregroundColor(colors.ink)
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .frame(minHeight: 100)
                        .background(colors.surfaceMuted)
                        .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))

                    Picker("Schedule type", selection: $kind) {
                        Text("Once").tag("once")
                        Text("At intervals").tag("every")
                    }
                    .pickerStyle(.segmented)

                    if kind == "once" {
                        DatePicker("Scheduled time", selection: $whenDate, displayedComponents: [.date, .hourAndMinute])
                            .font(.system(size: PiTokens.fontSizeMd))
                        Text("If Pi is offline, delivery can be up to 15 minutes late.")
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.muted)
                    } else {
                        HStack(spacing: 8) {
                            Text("Interval")
                                .font(.system(size: PiTokens.fontSizeMd))
                                .foregroundColor(colors.ink)
                            TextField("minutes", text: $minutes)
                                .keyboardType(.numberPad)
                                .font(.system(size: PiTokens.fontSizeMd))
                                .padding(.horizontal, 10)
                                .frame(height: 40)
                                .background(colors.surfaceMuted)
                                .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusSmall, style: .continuous))
                            Text("Minutes")
                                .font(.system(size: PiTokens.fontSizeSm))
                                .foregroundColor(colors.muted)
                        }
                        Text("Each trigger sends a real message and uses model quota.")
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.muted)
                        HStack(spacing: 8) {
                            Text("Maximum triggers")
                                .font(.system(size: PiTokens.fontSizeMd))
                                .foregroundColor(colors.ink)
                            TextField("unlimited", text: $maxFires)
                                .keyboardType(.numberPad)
                                .font(.system(size: PiTokens.fontSizeMd))
                                .padding(.horizontal, 10)
                                .frame(height: 40)
                                .background(colors.surfaceMuted)
                                .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusSmall, style: .continuous))
                        }
                    }
                    HStack(spacing: 8) {
                        Text("Expire after")
                            .font(.system(size: PiTokens.fontSizeMd))
                            .foregroundColor(colors.ink)
                        TextField("default", text: $expireHours)
                            .keyboardType(.decimalPad)
                            .font(.system(size: PiTokens.fontSizeMd))
                            .padding(.horizontal, 10)
                            .frame(height: 40)
                            .background(colors.surfaceMuted)
                            .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusSmall, style: .continuous))
                        Text("hours")
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.muted)
                    }
                    Text(store.sendMode == "follow_up" ? "Send after the turn ends" : "Insert into current turn")
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.muted)

                    Button {
                        submit()
                    } label: {
                        HStack(spacing: 8) {
                            if saving { ProgressView().controlSize(.small).tint(colors.canvas) }
                            Text(saving ? "Creating…" : "Create schedule")
                                .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                                .foregroundColor(colors.canvas)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 46)
                        .background(colors.ink)
                        .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(saving)
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 30)
            }
        }
        .background(colors.canvas.ignoresSafeArea())
    }

    private func submit() {
        guard !saving else { return }
        saving = true
        error = ""
        let at = kind == "once" ? whenDate.timeIntervalSince1970 * 1000 : nil
        store.createSchedule(text: text, kind: kind, at: at, minutes: minutes, maxFires: maxFires, expireHours: expireHours) { ok, message in
            saving = false
            if ok {
                dismiss()
            } else {
                error = message ?? "Creation failed. Please try again"
            }
        }
    }
}

// MARK: - Devices

struct PiDevicesView: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        VStack(spacing: 0) {
            HStack {
                Text("Devices")
                    .font(.system(size: PiTokens.fontSizeLg, weight: .bold))
                    .foregroundColor(colors.ink)
                Spacer()
                Button {
                    store.refreshSessions()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(colors.ink)
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)
                Button("Done") { dismiss() }
                    .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                    .foregroundColor(colors.ink)
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 10)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if store.devices.isEmpty {
                        PiEmptyStateView(title: "No devices", subtitle: "Pair a computer with attach.sh to see it here.")
                            .padding(.horizontal, 16)
                    }
                    ForEach(store.devices) { device in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 10) {
                                Image(systemName: deviceIcon(device.platform))
                                    .font(.system(size: 17, weight: .medium))
                                    .foregroundColor(colors.ink)
                                    .frame(width: 26)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(device.name)
                                        .font(.system(size: PiTokens.fontSizeBase, weight: .semibold))
                                        .foregroundColor(colors.ink)
                                    Text(deviceSubtitle(device))
                                        .font(.system(size: PiTokens.fontSizeSm))
                                        .foregroundColor(device.online ? colors.success : colors.muted)
                                }
                                Spacer()
                                if device.id == store.selectedDeviceId {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 17, weight: .semibold))
                                        .foregroundColor(colors.ink)
                                }
                            }
                            if !device.projects.isEmpty {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Projects")
                                        .font(.system(size: PiTokens.fontSizeXs, weight: .semibold))
                                        .foregroundColor(colors.muted)
                                    ForEach(device.projects, id: \.self) { path in
                                        Text(path)
                                            .font(.system(size: PiTokens.fontSizeSm, design: .monospaced))
                                            .foregroundColor(colors.ink2)
                                            .lineLimit(1)
                                    }
                                }
                                .padding(.leading, 36)
                            }
                            if device.id != store.selectedDeviceId {
                                Button("Select device") {
                                    store.selectDevice(device.id)
                                }
                                .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                                .foregroundColor(colors.ink)
                                .padding(.horizontal, 14)
                                .frame(minHeight: 36)
                                .background(colors.surface)
                                .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusSmall, style: .continuous))
                                .buttonStyle(.plain)
                                .padding(.leading, 36)
                            }
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(colors.surfaceMuted)
                        .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusCard, style: .continuous))
                        .padding(.horizontal, 16)
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, 28)
            }
        }
        .background(colors.canvas.ignoresSafeArea())
    }

    private func deviceIcon(_ platform: String) -> String {
        let p = platform.lowercased()
        if p.contains("mac") || p.contains("darwin") { return "laptopcomputer" }
        if p.contains("win") { return "pc" }
        return "desktopcomputer"
    }

    private func deviceSubtitle(_ device: BridgeDevice) -> String {
        var parts: [String] = []
        if !device.platform.isEmpty { parts.append(device.platform) }
        parts.append(device.online ? "Online" : "Not connected")
        if device.online && !device.bridgeOnline { parts.append("remote window only") }
        if let latency = device.latencyMs, device.online { parts.append("Latency \(Int(latency))ms") }
        if !device.paired { parts.append("Not paired") }
        if device.roomOnly { parts.append("room only") }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Usage

struct PiUsageView: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var summary: UsageSnapshotSummary?
    @State private var loading = true
    @State private var error = ""
    @State private var refreshing = false

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        VStack(spacing: 0) {
            HStack {
                Text("Usage activity")
                    .font(.system(size: PiTokens.fontSizeLg, weight: .bold))
                    .foregroundColor(colors.ink)
                Spacer()
                Button {
                    load(force: true)
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(colors.ink)
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)
                .disabled(refreshing)
                Button("Done") { dismiss() }
                    .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                    .foregroundColor(colors.ink)
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 10)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if loading && summary == nil {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("Loading usage activity…")
                                .font(.system(size: PiTokens.fontSizeSm))
                                .foregroundColor(colors.muted)
                        }
                        .padding(.horizontal, 16)
                    } else if let summary {
                        if summary.stale {
                            Text("Showing relay cached data. It will update automatically when the device reconnects.")
                                .font(.system(size: PiTokens.fontSizeSm))
                                .foregroundColor(colors.warning)
                        }
                        if let totals = summary.totals {
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                                usageCard(title: "Tokens · 30d", value: piFormatTokens(totals.tokens), colors: colors)
                                usageCard(title: "Messages · 30d", value: "\(Int(totals.messagesUser))", colors: colors)
                                usageCard(title: "Sessions · 30d", value: "\(Int(totals.sessions))", colors: colors)
                                usageCard(title: "Active days", value: "\(Int(totals.activeDays))", colors: colors)
                            }
                        }
                        if !summary.days.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Daily token activity")
                                    .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                                    .foregroundColor(colors.muted)
                                let recent = Array(summary.days.suffix(30))
                                let peak = max(1, recent.map { $0.tokens }.max() ?? 1)
                                GeometryReader { proxy in
                                    HStack(alignment: .bottom, spacing: 2) {
                                        ForEach(recent) { day in
                                            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                                .fill(day.tokens > 0 ? colors.accent : colors.strokeSoft)
                                                .frame(height: max(2, CGFloat(day.tokens / peak) * proxy.size.height))
                                                .frame(maxWidth: .infinity)
                                        }
                                    }
                                }
                                .frame(height: 110)
                                Text("\(recent.first?.date ?? "")  →  \(recent.last?.date ?? "")")
                                    .font(.system(size: PiTokens.fontSizeXs))
                                    .foregroundColor(colors.muted)
                            }
                            .padding(12)
                            .background(colors.surfaceMuted)
                            .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusCard, style: .continuous))
                        }
                        if !summary.models.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Models · last 30 days")
                                    .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                                    .foregroundColor(colors.muted)
                                ForEach(summary.models.prefix(8)) { row in
                                    HStack {
                                        Text(row.displayName)
                                            .font(.system(size: PiTokens.fontSizeSm))
                                            .foregroundColor(colors.ink)
                                            .lineLimit(1)
                                        Spacer()
                                        Text(piFormatTokens(row.tokens))
                                            .font(.system(size: PiTokens.fontSizeSm))
                                            .foregroundColor(colors.muted)
                                            .monospacedDigit()
                                    }
                                }
                            }
                            .padding(12)
                            .background(colors.surfaceMuted)
                            .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusCard, style: .continuous))
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            if summary.streakLongest > 0 {
                                Text("Streak: \(summary.streakCurrent) current · \(summary.streakLongest) longest")
                                    .font(.system(size: PiTokens.fontSizeSm))
                                    .foregroundColor(colors.muted)
                            }
                            if summary.peakTokens > 0 {
                                Text("Peak day: \(summary.peakDate) · \(piFormatTokens(summary.peakTokens)) tokens")
                                    .font(.system(size: PiTokens.fontSizeSm))
                                    .foregroundColor(colors.muted)
                            }
                            if let generated = summary.generatedAt {
                                Text("Generated \(piFormatDateTime(generated))")
                                    .font(.system(size: PiTokens.fontSizeXs))
                                    .foregroundColor(colors.muted)
                            }
                            if summary.totalFiles > 0 {
                                Text("Coverage: \(summary.scannedFiles)/\(summary.totalFiles) session files\(summary.truncated ? " (truncated)" : "")")
                                    .font(.system(size: PiTokens.fontSizeXs))
                                    .foregroundColor(colors.muted)
                            }
                        }
                    } else {
                        PiEmptyStateView(title: error.isEmpty ? "No usage activity yet" : error, subtitle: error.isEmpty ? "Your usage activity will appear here once you start chatting with pi." : "")
                            .padding(.horizontal, 16)
                        Button("Retry") { load(force: true) }
                            .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                            .foregroundColor(colors.ink)
                            .padding(.horizontal, 18)
                            .frame(minHeight: 42)
                            .background(colors.surface)
                            .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                            .buttonStyle(.plain)
                            .padding(.horizontal, 16)
                    }
                    if !error.isEmpty && summary != nil {
                        Text(error)
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.danger)
                            .padding(.horizontal, 16)
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, 28)
            }
        }
        .background(colors.canvas.ignoresSafeArea())
        .onAppear { load(force: false) }
    }

    private func usageCard(title: String, value: String, colors: PiColorTokens) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: PiTokens.fontSizeSm))
                .foregroundColor(colors.muted)
            Text(value)
                .font(.system(size: 22, weight: .semibold))
                .foregroundColor(colors.ink)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(colors.surfaceMuted)
        .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusCard, style: .continuous))
    }

    private func load(force: Bool) {
        refreshing = true
        if summary == nil { loading = true }
        error = ""
        store.loadUsage(force: force) { next, message in
            refreshing = false
            loading = false
            if let next {
                summary = next
            } else {
                error = message ?? "Failed to load usage activity"
            }
        }
    }
}

// MARK: - New Chat

struct PiNewChatView: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedDeviceId = ""
    @State private var cwd = ""
    @State private var customCwd = ""
    @State private var starting = false
    @State private var error = ""

    private var selectedDevice: BridgeDevice? {
        store.devices.first(where: { $0.id == selectedDeviceId })
    }

    private var effectiveCwd: String {
        let custom = customCwd.trimmingCharacters(in: .whitespacesAndNewlines)
        return custom.isEmpty ? cwd : custom
    }

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        VStack(spacing: 0) {
            PiSheetHeader(title: "New chat", trailingTitle: "Close") { dismiss() }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    if !error.isEmpty {
                        Text(error)
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.danger)
                            .padding(.horizontal, 16)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("DEVICE")
                            .font(.system(size: PiTokens.fontSizeXs, weight: .semibold))
                            .foregroundColor(colors.muted)
                        if store.devices.isEmpty {
                            PiEmptyStateView(title: "No devices", subtitle: "Open attach on your computer first.")
                        }
                        ForEach(store.devices) { device in
                            Button {
                                selectedDeviceId = device.id
                                if let first = device.projects.first {
                                    cwd = first
                                } else {
                                    cwd = ""
                                }
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: device.id == selectedDeviceId ? "largecircle.fill.circle" : "circle")
                                        .font(.system(size: 17, weight: .medium))
                                        .foregroundColor(device.online ? colors.ink : colors.muted)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(device.name)
                                            .font(.system(size: PiTokens.fontSizeBase, weight: .medium))
                                            .foregroundColor(colors.ink)
                                        Text(device.online ? "Online" : "Not connected")
                                            .font(.system(size: PiTokens.fontSizeSm))
                                            .foregroundColor(device.online ? colors.success : colors.muted)
                                    }
                                    Spacer()
                                }
                                .padding(.horizontal, 12)
                                .frame(minHeight: 46)
                                .background(colors.surfaceMuted)
                                .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .disabled(!device.online || device.roomOnly)
                        }
                    }
                    .padding(.horizontal, 16)

                    if let device = selectedDevice {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("FOLDER")
                                .font(.system(size: PiTokens.fontSizeXs, weight: .semibold))
                                .foregroundColor(colors.muted)
                            if device.projects.isEmpty {
                                Text("This device did not report any projects. Enter a path below.")
                                    .font(.system(size: PiTokens.fontSizeSm))
                                    .foregroundColor(colors.muted)
                            }
                            ForEach(device.projects, id: \.self) { path in
                                Button {
                                    cwd = path
                                    customCwd = ""
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: cwd == path && customCwd.trimmingCharacters(in: .whitespaces).isEmpty ? "largecircle.fill.circle" : "circle")
                                            .font(.system(size: 17, weight: .medium))
                                            .foregroundColor(colors.ink)
                                        Text(path)
                                            .font(.system(size: PiTokens.fontSizeSm, design: .monospaced))
                                            .foregroundColor(colors.ink)
                                            .lineLimit(2)
                                            .multilineTextAlignment(.leading)
                                        Spacer()
                                    }
                                    .padding(.horizontal, 12)
                                    .frame(minHeight: 44)
                                    .background(colors.surfaceMuted)
                                    .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                            TextField("Custom folder path", text: $customCwd)
                                .font(.system(size: PiTokens.fontSizeSm, design: .monospaced))
                                .foregroundColor(colors.ink)
                                .disableAutocorrection(true)
                                .textInputAutocapitalization(.never)
                                .padding(.horizontal, 12)
                                .frame(minHeight: 44)
                                .background(colors.surfaceMuted)
                                .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                        }
                        .padding(.horizontal, 16)
                    }

                    Button {
                        start()
                    } label: {
                        HStack(spacing: 8) {
                            if starting { ProgressView().controlSize(.small).tint(colors.canvas) }
                            Text(starting ? "Starting…" : "Start new chat")
                                .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                                .foregroundColor(colors.canvas)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 46)
                        .background((selectedDevice?.online == true && !effectiveCwd.isEmpty && !starting) ? colors.ink : colors.muted)
                        .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(selectedDevice?.online != true || effectiveCwd.isEmpty || starting)
                    .padding(.horizontal, 16)
                    Text("Starts pi on the selected computer in that folder. The generated session appears in your chat list.")
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.muted)
                        .padding(.horizontal, 16)
                }
                .padding(.top, 4)
                .padding(.bottom, 30)
            }
        }
        .background(colors.canvas.ignoresSafeArea())
        .onAppear {
            if selectedDeviceId.isEmpty {
                let current = store.devices.first(where: { $0.id == store.selectedDeviceId && $0.online && !$0.roomOnly })
                let fallback = store.devices.first(where: { $0.online && !$0.roomOnly })
                if let device = current ?? fallback {
                    selectedDeviceId = device.id
                    cwd = device.projects.first ?? ""
                }
            }
        }
    }

    private func start() {
        guard !starting else { return }
        starting = true
        error = ""
        store.createSession(deviceId: selectedDeviceId, cwd: effectiveCwd) { ok, message in
            starting = false
            if ok {
                if let message { store.flash(message) }
                dismiss()
            } else {
                error = message ?? "Failed to start"
            }
        }
    }
}

// MARK: - Session info

struct PiSessionInfoView: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var branch: String?
    @State private var modelLine: String?
    @State private var showUsage = false
    @State private var renameText = ""
    @State private var showRename = false
    @State private var error = ""

    private var contextText: String? {
        let u = store.usage
        if let pct = u.contextPercent, let window = u.contextWindow, window > 0 {
            return "\(Int(pct))% · \(piFormatTokens(u.contextTokens ?? 0)) / \(piFormatTokens(window))"
        }
        if let tokens = u.contextTokens {
            return "\(piFormatTokens(tokens)) tokens"
        }
        return nil
    }

    private var modelText: String? {
        let name = modelLine ?? store.modelMeta?.displayName ?? store.model
        guard !name.isEmpty else { return nil }
        return name.contains("·") ? name : (store.thinkingLevel.isEmpty ? name : "\(name) · \(store.thinkingLevel)")
    }

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        VStack(spacing: 0) {
            PiSheetHeader(title: "Session info", trailingTitle: "Done") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if !error.isEmpty {
                        Text(error)
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.danger)
                    }
                    Text(store.currentTitle.isEmpty ? "Untitled session" : store.currentTitle)
                        .font(.system(size: PiTokens.fontSizeLg, weight: .semibold))
                        .foregroundColor(colors.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    VStack(spacing: 0) {
                        infoRow("Status", statusText, colors: colors)
                        infoRow("Device", deviceText, colors: colors)
                        if let branch, !branch.isEmpty { infoRow("Branch", branch, colors: colors, mono: true) }
                        if !store.currentCwd.isEmpty { infoRow("Directory", store.currentCwd, colors: colors, mono: true) }
                        if let modelText { infoRow("Model", modelText, colors: colors) }
                        if let contextText { infoRow("Context", contextText, colors: colors, mono: false) }
                        if let hit = store.usage.cacheHitPercent { infoRow("Cache hit", "\(hit)%", colors: colors) }
                        if !store.roomId.isEmpty { infoRow("Session", store.roomId, colors: colors, mono: true, last: true) }
                    }
                    .background(colors.surfaceMuted)
                    .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusCard, style: .continuous))

                    HStack(spacing: 10) {
                        Button {
                            renameText = store.currentTitle
                            showRename = true
                        } label: {
                            Text("Rename")
                                .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                                .foregroundColor(colors.ink)
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: 44)
                                .background(colors.surface)
                                .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(store.roomId.isEmpty || store.isStreaming || !store.online)

                        Button {
                            showUsage = true
                        } label: {
                            Text("Usage details")
                                .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                                .foregroundColor(colors.canvas)
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: 44)
                                .background(colors.ink)
                                .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 28)
            }
        }
        .background(colors.canvas.ignoresSafeArea())
        .onAppear {
            store.loadSessionInfo { branch, line in
                self.branch = branch
                self.modelLine = line
            }
        }
        .sheet(isPresented: $showUsage) {
            PiUsageView().environmentObject(store)
        }
        .alert("Rename session", isPresented: $showRename) {
            TextField("Session name", text: $renameText)
            Button("Save") {
                store.renameSession(renameText) { ok, message in
                    if !ok { error = message ?? "Rename failed" }
                }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var statusText: String {
        var parts: [String] = []
        if !store.roomId.isEmpty {
            if store.isStreaming { parts.append("Working") }
            else if store.online { parts.append("Online") }
            else { parts.append("Not connected") }
        }
        if let enc = store.currentEnc {
            parts.append(enc ? "Encrypted" : "Unencrypted")
        }
        return parts.isEmpty ? "—" : parts.joined(separator: " · ")
    }

    private var deviceText: String? {
        guard !store.currentDeviceName.isEmpty || !store.currentDevicePlatform.isEmpty else { return nil }
        let online = store.devices.first(where: { $0.id == store.currentDeviceId })?.online ?? false
        var parts: [String] = [store.currentDeviceName]
        if !store.currentDevicePlatform.isEmpty { parts.append(store.currentDevicePlatform) }
        parts.append(online ? "Online" : "Not connected")
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func infoRow(_ label: String, _ value: String?, colors: PiColorTokens, mono: Bool = false, last: Bool = false) -> some View {
        Group {
            if let value, !value.isEmpty {
                HStack(alignment: .top, spacing: 12) {
                    Text(label)
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.muted)
                        .frame(width: 82, alignment: .leading)
                    Text(value)
                        .font(.system(size: mono ? PiTokens.fontSizeSm : PiTokens.fontSizeMd, weight: .medium, design: mono ? .monospaced : .default))
                        .foregroundColor(colors.ink)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                if !last {
                    Rectangle().fill(colors.strokeSoft).frame(height: 0.5).padding(.leading, 106)
                }
            }
        }
    }
}

// MARK: - Session menu

struct PiSessionMenuView: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var showInfo = false
    @State private var renameText = ""
    @State private var showRename = false
    @State private var showCloneConfirm = false
    @State private var showCompact = false
    @State private var compactInstructions = ""
    @State private var compactResult = ""
    @State private var compactError = ""
    @State private var compacting = false
    @State private var showFork = false
    @State private var forkOptions: [ForkMessageOption] = []
    @State private var forkLoading = false
    @State private var forkError = ""
    @State private var menuError = ""

    private var roomReady: Bool {
        store.authed && store.online && !store.roomId.isEmpty
    }

    private var busy: Bool {
        store.isStreaming
    }

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        VStack(spacing: 0) {
            PiSheetHeader(title: "Session menu", trailingTitle: "Close") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !store.currentTitle.isEmpty {
                        Text(store.currentTitle)
                            .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                            .foregroundColor(colors.ink)
                            .lineLimit(2)
                            .padding(.horizontal, 18)
                    }
                    if !menuError.isEmpty {
                        Text(menuError)
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.danger)
                            .padding(.horizontal, 18)
                    }
                    VStack(spacing: 0) {
                        menuButton("Session info", icon: "info.circle", enabled: !store.roomId.isEmpty) {
                            showInfo = true
                        }
                        menuButton("Rename…", icon: "pencil", enabled: roomReady && !busy, disabledReason: !roomReady ? "Local pi isn't running" : (busy ? "pi is busy; wait for this turn to finish" : nil)) {
                            renameText = store.currentTitle
                            showRename = true
                        }
                        menuButton("Fork from a message…", icon: "arrow.triangle.branch", enabled: roomReady && !busy, disabledReason: !roomReady ? "Local pi isn't running" : (busy ? "pi is busy; wait for this turn to finish" : nil)) {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                showFork.toggle()
                                showCompact = false
                            }
                            if showFork && forkOptions.isEmpty && forkError.isEmpty {
                                loadForkMessages()
                            }
                        }
                        menuButton("Clone current branch…", icon: "doc.on.doc", enabled: roomReady && !busy, disabledReason: !roomReady ? "Local pi isn't running" : (busy ? "pi is busy; wait for this turn to finish" : nil)) {
                            showCloneConfirm = true
                        }
                        menuButton("Compact context…", icon: "arrow.down.to.line", enabled: roomReady && !busy, disabledReason: !roomReady ? "Local pi isn't running" : (busy ? "pi is busy; wait for this turn to finish" : nil)) {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                showCompact.toggle()
                                showFork = false
                                compactError = ""
                            }
                        }
                        menuButton("Copy session ID", icon: "number", enabled: !store.roomId.isEmpty) {
                            UIPasteboard.general.string = store.roomId
                            store.flash("Session ID copied")
                            dismiss()
                        }
                        menuButton("Copy working directory", icon: "folder", enabled: !store.currentCwd.isEmpty, disabledReason: "This session has no working directory", last: true) {
                            UIPasteboard.general.string = store.currentCwd
                            store.flash("Working directory copied")
                            dismiss()
                        }
                    }
                    .background(colors.surfaceMuted)
                    .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusCard, style: .continuous))
                    .padding(.horizontal, 16)

                    if showFork {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Select a message to branch from")
                                .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                                .foregroundColor(colors.muted)
                            if forkLoading {
                                HStack(spacing: 8) {
                                    ProgressView().controlSize(.small)
                                    Text("Loading messages…")
                                        .font(.system(size: PiTokens.fontSizeSm))
                                        .foregroundColor(colors.muted)
                                }
                            }
                            if !forkError.isEmpty {
                                Text(forkError)
                                    .font(.system(size: PiTokens.fontSizeSm))
                                    .foregroundColor(colors.danger)
                                Button("Retry") { loadForkMessages() }
                                    .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                                    .foregroundColor(colors.ink)
                                    .buttonStyle(.plain)
                            }
                            ForEach(forkOptions) { option in
                                Button {
                                    store.forkMessage(option.id) { ok, message in
                                        if ok { dismiss() } else { forkError = message ?? "Branching failed" }
                                    }
                                } label: {
                                    Text(option.text)
                                        .font(.system(size: PiTokens.fontSizeSm))
                                        .foregroundColor(colors.ink)
                                        .multilineTextAlignment(.leading)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 10)
                                        .background(colors.surface)
                                        .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusSmall, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(12)
                        .background(colors.surfaceMuted)
                        .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusCard, style: .continuous))
                        .padding(.horizontal, 16)
                    }

                    if showCompact {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Optional summary instructions")
                                .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                                .foregroundColor(colors.muted)
                            TextField("Leave empty for default compaction", text: $compactInstructions)
                                .font(.system(size: PiTokens.fontSizeMd))
                                .foregroundColor(colors.ink)
                                .padding(.horizontal, 10)
                                .frame(minHeight: 42)
                                .background(colors.surface)
                                .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                                .disabled(compacting)
                            if !compactError.isEmpty {
                                Text(compactError)
                                    .font(.system(size: PiTokens.fontSizeSm))
                                    .foregroundColor(colors.danger)
                            }
                            if !compactResult.isEmpty {
                                Text(compactResult)
                                    .font(.system(size: PiTokens.fontSizeSm, weight: .medium))
                                    .foregroundColor(colors.success)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Button {
                                guard !compacting else { return }
                                compacting = true
                                compactError = ""
                                compactResult = ""
                                store.compactSession(instructions: compactInstructions) { result, message in
                                    compacting = false
                                    if let result { compactResult = result }
                                    else { compactError = message ?? "Compaction failed" }
                                }
                            } label: {
                                HStack(spacing: 8) {
                                    if compacting { ProgressView().controlSize(.small).tint(colors.canvas) }
                                    Text(compacting ? "Compacting…" : "Compact")
                                        .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                                        .foregroundColor(colors.canvas)
                                }
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: 44)
                                .background(colors.ink)
                                .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .disabled(compacting)
                        }
                        .padding(12)
                        .background(colors.surfaceMuted)
                        .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusCard, style: .continuous))
                        .padding(.horizontal, 16)
                    }
                }
                .padding(.bottom, 28)
            }
        }
        .background(colors.canvas.ignoresSafeArea())
        .sheet(isPresented: $showInfo) {
            PiSessionInfoView().environmentObject(store)
        }
        .alert("Rename session", isPresented: $showRename) {
            TextField("Session name", text: $renameText)
            Button("Save") {
                store.renameSession(renameText) { ok, message in
                    if ok { dismiss() } else { menuError = message ?? "Rename failed" }
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Clone current branch?", isPresented: $showCloneConfirm) {
            Button("Clone") {
                store.cloneSession { ok, message in
                    if ok { dismiss() } else { menuError = message ?? "Clone failed" }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Copies the current branch into a new session. The new session will appear in the list.")
        }
    }

    private func menuButton(_ title: String, icon: String, enabled: Bool, disabledReason: String? = nil, last: Bool = false, action: @escaping () -> Void) -> some View {
        let colors = PiTokens.colors(for: colorScheme)
        return VStack(spacing: 0) {
            Button(action: action) {
                HStack(spacing: 10) {
                    Image(systemName: icon)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(enabled ? colors.ink : colors.muted)
                        .frame(width: 22)
                    Text(title)
                        .font(.system(size: PiTokens.fontSizeBase))
                        .foregroundColor(enabled ? colors.ink : colors.muted)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .frame(minHeight: 46)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!enabled)
            if let disabledReason, !enabled {
                Text(disabledReason)
                    .font(.system(size: PiTokens.fontSizeXs))
                    .foregroundColor(colors.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 44)
                    .padding(.bottom, 8)
            }
            if !last {
                Rectangle().fill(colors.strokeSoft).frame(height: 0.5).padding(.leading, 44)
            }
        }
    }

    private func loadForkMessages() {
        forkLoading = true
        forkError = ""
        store.loadForkMessages { messages, message in
            forkLoading = false
            if let message {
                forkError = message
            } else {
                forkOptions = messages
                if messages.isEmpty { forkError = "No user messages found to fork from" }
            }
        }
    }
}

// MARK: - Model picker

struct PiModelPickerView: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var loaded = false

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        VStack(spacing: 0) {
            PiSheetHeader(title: "Model", trailingTitle: "Done") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if store.settingsLoading && store.models.isEmpty {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("Loading models…")
                                .font(.system(size: PiTokens.fontSizeSm))
                                .foregroundColor(colors.muted)
                        }
                        .padding(.horizontal, 18)
                    }
                    if !store.settingsError.isEmpty {
                        Text(store.settingsError)
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.danger)
                            .padding(.horizontal, 18)
                    }
                    if !store.thinkingOptions.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("THINKING")
                                .font(.system(size: PiTokens.fontSizeXs, weight: .semibold))
                                .foregroundColor(colors.muted)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(store.thinkingOptions, id: \.self) { level in
                                        let active = level == store.thinkingLevel
                                        Button {
                                            store.setThinking(level)
                                        } label: {
                                            Text(level)
                                                .font(.system(size: PiTokens.fontSizeSm, weight: active ? .semibold : .regular))
                                                .foregroundColor(active ? colors.canvas : colors.ink)
                                                .padding(.horizontal, 12)
                                                .frame(minHeight: 34)
                                                .background(active ? colors.ink : colors.surfaceMuted)
                                                .clipShape(Capsule())
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 18)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("AVAILABLE MODELS")
                            .font(.system(size: PiTokens.fontSizeXs, weight: .semibold))
                            .foregroundColor(colors.muted)
                        if store.models.isEmpty && !store.settingsLoading {
                            Text("No models reported by the active session.")
                                .font(.system(size: PiTokens.fontSizeSm))
                                .foregroundColor(colors.muted)
                        }
                        ForEach(store.models) { option in
                            let selected = option.current || option.modelId == store.model
                            Button {
                                store.setModel(option)
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { dismiss() }
                            } label: {
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                                        .font(.system(size: 16, weight: .medium))
                                        .foregroundColor(selected ? colors.ink : colors.muted)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(option.name)
                                            .font(.system(size: PiTokens.fontSizeBase, weight: .medium))
                                            .foregroundColor(colors.ink)
                                        if !option.spec.isEmpty {
                                            Text(option.spec)
                                                .font(.system(size: PiTokens.fontSizeSm))
                                                .foregroundColor(colors.muted)
                                        }
                                    }
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(selected ? colors.surfaceActive : colors.surfaceMuted)
                                .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 18)
                }
                .padding(.top, 4)
                .padding(.bottom, 28)
            }
        }
        .background(colors.canvas.ignoresSafeArea())
        .onAppear {
            if !loaded {
                loaded = true
                if store.authed && !store.roomId.isEmpty {
                    store.loadSettings()
                }
            }
        }
    }
}
