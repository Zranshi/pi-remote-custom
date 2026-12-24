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
    var trailingIcon: String? = nil
    var onIcon: (() -> Void)? = nil
    var onTrailing: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    init(
        title: String,
        trailingTitle: String = "Done",
        trailingIcon: String? = nil,
        onIcon: (() -> Void)? = nil,
        onTrailing: @escaping () -> Void
    ) {
        self.title = title
        self.trailingTitle = trailingTitle
        self.trailingIcon = trailingIcon
        self.onIcon = onIcon
        self.onTrailing = onTrailing
    }

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        HStack(alignment: .center, spacing: 10) {
            Text(title)
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(colors.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Spacer(minLength: 0)
            if let trailingIcon, let onIcon {
                Button(action: onIcon) {
                    Image(systemName: trailingIcon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(colors.ink)
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)
                .piGlassPill(colors)
                .accessibilityLabel("Refresh")
            }
            Button(action: onTrailing) {
                Text(trailingTitle)
                    .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                    .foregroundColor(colors.ink)
                    .padding(.horizontal, 14)
                    .frame(height: 36)
            }
            .buttonStyle(.plain)
            .piGlassPill(colors)
        }
        .padding(.horizontal, 20)
        .padding(.top, 24)
        .padding(.bottom, 12)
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
        .piSheetCard(colors, radius: PiTokens.radiusCard)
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
            .piSheetCard(colors, radius: PiTokens.radiusControl)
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
        .piSheetBackdrop(colors)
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
        .piSheetBackdrop(colors)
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
                    .piSheetCard(colors, radius: PiTokens.radiusSmall)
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
            if canCreate {
                PiSheetHeader(
                    title: "Scheduled",
                    trailingTitle: "Done",
                    trailingIcon: "plus",
                    onIcon: { showCreate = true }
                ) { dismiss() }
            } else {
                PiSheetHeader(title: "Scheduled", trailingTitle: "Done") { dismiss() }
            }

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
        .piSheetBackdrop(colors)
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
        .piSheetCard(colors, radius: PiTokens.radiusCard)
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
                        .piSheetCard(colors, radius: PiTokens.radiusControl)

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
                                .piSheetCard(colors, radius: PiTokens.radiusSmall)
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
                                .piSheetCard(colors, radius: PiTokens.radiusSmall)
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
                            .piSheetCard(colors, radius: PiTokens.radiusSmall)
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
        .piSheetBackdrop(colors)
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
    @State private var adminInput = ""
    @State private var pairing: PairCodeResult?
    @State private var generating = false
    @State private var error = ""
    @State private var diagDevice: BridgeDevice?
    @State private var revokeTarget: BridgeDevice?

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        VStack(spacing: 0) {
            PiSheetHeader(
                title: "Devices",
                trailingTitle: "Done",
                trailingIcon: "arrow.clockwise",
                onIcon: { store.refreshSessions() }
            ) { dismiss() }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if !error.isEmpty {
                        Text(error)
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.danger)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 16)
                    }
                    if store.canManageDevices {
                        pairingCard(colors)
                    } else if store.authed {
                        PiEmptyStateView(title: "Pairing unavailable", subtitle: "This server version does not support device pairing and revocation yet (requires protocol v4).")
                            .padding(.horizontal, 16)
                    }
                    if store.devices.isEmpty {
                        PiEmptyStateView(title: "No devices", subtitle: "Pair a computer with attach.sh to see it here.")
                            .padding(.horizontal, 16)
                    }
                    ForEach(store.devices) { device in
                        deviceCard(device, colors: colors)
                            .padding(.horizontal, 16)
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, 28)
            }
        }
        .piSheetBackdrop(colors)
        .sheet(item: $diagDevice) { device in
            PiHostDiagSheet(device: device).environmentObject(store)
        }
        .alert(item: $revokeTarget) { device in
            Alert(
                title: Text("Revoke device?"),
                message: Text("“\(device.name)” will be disconnected and must be paired again before it can reconnect."),
                primaryButton: .destructive(Text("Revoke")) {
                    store.revokeDevice(device.id) { ok, message in
                        if ok {
                            store.flash("Revoked “\(device.name)”")
                        } else {
                            error = message ?? "Revoke failed"
                        }
                    }
                },
                secondaryButton: .cancel()
            )
        }
    }

    @ViewBuilder
    private func pairingCard(_ colors: PiColorTokens) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Devices and pairing")
                .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                .foregroundColor(colors.ink)
            if !store.hasSavedAdminToken {
                Text("An admin token is required to generate pairing codes or revoke devices")
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.muted)
                    .fixedSize(horizontal: false, vertical: true)
                SecureField("Admin token", text: $adminInput)
                    .font(.system(size: PiTokens.fontSizeMd))
                    .foregroundColor(colors.ink)
                    .textInputAutocapitalization(.never)
                    .disableAutocorrection(true)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 42)
                    .background(colors.surface)
                    .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                Button {
                    let trimmed = adminInput.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else {
                        error = "Enter the admin token first"
                        return
                    }
                    store.saveAdminToken(trimmed)
                    adminInput = ""
                    error = ""
                } label: {
                    Text("Save admin token")
                        .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                        .foregroundColor(colors.canvas)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                        .background(colors.ink)
                        .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                }
                .buttonStyle(.plain)
            } else {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(colors.success)
                    Text("Admin token saved")
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.muted)
                    Spacer()
                    Button {
                        generatePairCode()
                    } label: {
                        Text(pairing == nil ? "Generate pairing code" : "Regenerate")
                            .font(.system(size: PiTokens.fontSizeXs, weight: .semibold))
                            .foregroundColor(colors.ink)
                            .lineLimit(1)
                            .padding(.horizontal, 10)
                            .frame(minHeight: 32)
                    }
                    .buttonStyle(.plain)
                    .piGlassPill(colors)
                    .disabled(generating)
                }
                if generating {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Generating…")
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.muted)
                    }
                }
                if let pairing {
                    TimelineView(.periodic(from: Date(), by: 1)) { context in
                        let remain = pairing.expiresAt / 1000 - context.date.timeIntervalSince1970
                        VStack(alignment: .leading, spacing: 8) {
                            if remain > 0 {
                                HStack {
                                    Text(pairing.displayCode)
                                        .font(.system(size: 28, weight: .bold, design: .monospaced))
                                        .foregroundColor(colors.ink)
                                        .textSelection(.enabled)
                                    Spacer()
                                    Button("Copy code") {
                                        UIPasteboard.general.string = pairing.displayCode
                                        store.flash("Pairing code copied")
                                    }
                                    .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                                    .foregroundColor(colors.ink)
                                    .buttonStyle(.plain)
                                }
                                Text("Expires in \(formatRemain(remain))")
                                    .font(.system(size: PiTokens.fontSizeSm))
                                    .foregroundColor(colors.muted)
                                if !pairing.unixCommand.isEmpty {
                                    pairingCommandRow(label: "macOS / Linux", command: pairing.unixCommand, colors: colors)
                                }
                                if !pairing.windowsCommand.isEmpty {
                                    pairingCommandRow(label: "Windows", command: pairing.windowsCommand, colors: colors)
                                }
                                Text("Pairing codes are valid for 10 minutes and can only be used once. After pairing, restart pi as prompted.")
                                    .font(.system(size: PiTokens.fontSizeXs))
                                    .foregroundColor(colors.muted)
                                    .fixedSize(horizontal: false, vertical: true)
                            } else {
                                Text("Pairing code expired. Please generate a new one.")
                                    .font(.system(size: PiTokens.fontSizeSm, weight: .medium))
                                    .foregroundColor(colors.warning)
                            }
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .piSheetCard(colors, radius: PiTokens.radiusCard)
        .padding(.horizontal, 16)
    }

    private func pairingCommandRow(label: String, command: String, colors: PiColorTokens) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: PiTokens.fontSizeXs, weight: .semibold))
                .foregroundColor(colors.muted)
            HStack(spacing: 8) {
                Text(command)
                    .font(.system(size: PiTokens.fontSizeXs, design: .monospaced))
                    .foregroundColor(colors.ink2)
                    .textSelection(.enabled)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("Copy") {
                    UIPasteboard.general.string = command
                    store.flash("Command copied")
                }
                .font(.system(size: PiTokens.fontSizeXs, weight: .semibold))
                .foregroundColor(colors.ink)
                .buttonStyle(.plain)
            }
            .padding(8)
            .background(colors.surface)
            .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusSmall, style: .continuous))
        }
    }

    private func deviceCard(_ device: BridgeDevice, colors: PiColorTokens) -> some View {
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
            HStack(spacing: 8) {
                if device.id != store.selectedDeviceId {
                    deviceActionButton("Select device", color: colors.ink, colors: colors) {
                        store.selectDevice(device.id)
                    }
                }
                if device.online {
                    deviceActionButton("Diagnostics", color: colors.ink, colors: colors) {
                        diagDevice = device
                    }
                }
                if store.canManageDevices && store.hasSavedAdminToken {
                    deviceActionButton("Revoke", color: colors.danger, colors: colors) {
                        revokeTarget = device
                    }
                }
            }
            .padding(.leading, 36)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .piSheetCard(colors, radius: PiTokens.radiusCard)
    }

    private func deviceActionButton(_ title: String, color: Color, colors: PiColorTokens, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: PiTokens.fontSizeXs, weight: .semibold))
                .foregroundColor(color)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 9)
                .frame(minHeight: 32)
        }
        .buttonStyle(.plain)
        .piGlassPill(colors)
    }

    private func generatePairCode() {
        guard !generating else { return }
        generating = true
        error = ""
        store.createPairCode(replacePairRef: pairing?.pairRef ?? "") { output, message in
            generating = false
            if let output {
                pairing = output
            } else {
                error = message ?? "Could not generate pairing code"
            }
        }
    }

    private func formatRemain(_ seconds: Double) -> String {
        let total = max(0, Int(ceil(seconds)))
        return "\(total / 60):\(String(format: "%02d", total % 60))"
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
            PiSheetHeader(
                title: "Usage activity",
                trailingTitle: "Done",
                trailingIcon: "arrow.clockwise",
                onIcon: { if !refreshing { load(force: true) } }
            ) { dismiss() }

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
                                .padding(.horizontal, 16)
                        }
                        if let totals = summary.totals {
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                                usageCard(title: "Tokens · 30d", value: piFormatTokens(totals.tokens), colors: colors)
                                usageCard(title: "Messages · 30d", value: "\(Int(totals.messagesUser))", colors: colors)
                                usageCard(title: "Sessions · 30d", value: "\(Int(totals.sessions))", colors: colors)
                                usageCard(title: "Active days", value: "\(Int(totals.activeDays))", colors: colors)
                            }
                            .padding(.horizontal, 16)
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
                            .piSheetCard(colors, radius: PiTokens.radiusCard)
                            .padding(.horizontal, 16)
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
                            .piSheetCard(colors, radius: PiTokens.radiusCard)
                            .padding(.horizontal, 16)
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
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .piSheetCard(colors, radius: PiTokens.radiusCard)
                        .padding(.horizontal, 16)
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
        .piSheetBackdrop(colors)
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
        .piSheetCard(colors, radius: PiTokens.radiusCard)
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
                                .piSheetCard(colors, radius: PiTokens.radiusControl)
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
                                    .piSheetCard(colors, radius: PiTokens.radiusControl)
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
                                .piSheetCard(colors, radius: PiTokens.radiusControl)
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
        .piSheetBackdrop(colors)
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
                    .piSheetCard(colors, radius: PiTokens.radiusCard)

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
                                .piSheetCard(colors, radius: PiTokens.radiusControl, interactive: true)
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
        .piSheetBackdrop(colors)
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
    var startWithFork: Bool = false
    @State private var showInfo = false
    @State private var showExport = false
    @State private var showTree = false
    @State private var showScheduled = false
    @State private var renameText = ""
    @State private var showRename = false
    @State private var showCloneConfirm = false
    @State private var showCompact = false
    @State private var showChanges = false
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
                        menuButton("Export…", icon: "square.and.arrow.up", enabled: roomReady, disabledReason: !roomReady ? "Local pi isn't running" : nil) {
                            showExport = true
                        }
                        menuButton("Changes…", icon: "plus.forwardslash.minus", enabled: !store.roomId.isEmpty) {
                            showChanges = true
                        }
                        menuButton("Session tree…", icon: "list.bullet.indent", enabled: roomReady, disabledReason: !roomReady ? "Local pi isn't running" : nil) {
                            showTree = true
                        }
                        menuButton("Scheduled messages…", icon: "clock", enabled: !store.roomId.isEmpty) {
                            showScheduled = true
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
                    .piSheetCard(colors, radius: PiTokens.radiusCard)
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
                        .piSheetCard(colors, radius: PiTokens.radiusCard)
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
                        .piSheetCard(colors, radius: PiTokens.radiusCard)
                        .padding(.horizontal, 16)
                    }
                }
                .padding(.bottom, 28)
            }
        }
        .piSheetBackdrop(colors)
        .sheet(isPresented: $showInfo) {
            PiSessionInfoView().environmentObject(store)
        }
        .sheet(isPresented: $showExport) {
            PiExportSheet(sessionId: store.roomId, deviceId: store.currentDeviceId, title: store.currentTitle, isCurrent: true).environmentObject(store)
        }
        .sheet(isPresented: $showTree) {
            PiTreeSheet().environmentObject(store)
        }
        .sheet(isPresented: $showScheduled) {
            PiScheduledView().environmentObject(store)
        }
        .sheet(isPresented: $showChanges) {
            PiChangesSheet().environmentObject(store)
        }
        .onAppear {
            if startWithFork && !showFork {
                showFork = true
                loadForkMessages()
            }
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
        .piSheetBackdrop(colors)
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

// MARK: - Queue

struct PiQueueSheet: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var editingId: String?
    @State private var editText = ""
    @State private var editBaseHash: String?
    @State private var editLoading = false
    @State private var editSaving = false
    @State private var editError = ""
    @State private var rowError = ""
    @State private var unknownRetry: BridgeOutboxItem?
    @State private var showCreateSchedule = false

    private var activeSchedules: [BridgeSchedule] {
        store.schedules.filter { $0.roomId == store.roomId }
    }

    private var canCreateSchedule: Bool {
        store.authed && !store.roomId.isEmpty && store.roomCryptoStatus.isEmpty && store.serverCaps.contains("room.schedule")
    }

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        VStack(spacing: 0) {
            PiSheetHeader(title: "Queue", trailingTitle: "Done") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !rowError.isEmpty {
                        Text(rowError)
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.danger)
                            .padding(.horizontal, 16)
                    }
                    if !store.queue.summary.isEmpty {
                        Text(store.queue.summary)
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.muted)
                            .padding(.horizontal, 16)
                    }

                    if !store.queue.outbox.isEmpty {
                        sectionTitle(store.queue.outboxTitle, colors: colors)
                        VStack(spacing: 10) {
                            ForEach(store.queue.outbox) { item in
                                outboxRow(item, colors: colors)
                            }
                        }
                        .padding(.horizontal, 16)
                    }

                    if !store.queue.remote.isEmpty {
                        sectionTitle("Sent from web", colors: colors)
                        VStack(spacing: 10) {
                            ForEach(store.queue.remote) { item in
                                remoteRow(item, colors: colors)
                            }
                        }
                        .padding(.horizontal, 16)
                    }

                    if !store.queue.host.isEmpty {
                        sectionTitle("Queued in terminal · Read-only", colors: colors)
                        VStack(spacing: 10) {
                            ForEach(Array(store.queue.host.enumerated()), id: \.offset) { _, item in
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(item.text)
                                        .font(.system(size: PiTokens.fontSizeBase))
                                        .foregroundColor(colors.ink)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Text(item.segment == "steer" ? "Insert into current turn" : "Send after the turn ends")
                                        .font(.system(size: PiTokens.fontSizeSm))
                                        .foregroundColor(colors.muted)
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .piSheetCard(colors, radius: PiTokens.radiusCard)
                            }
                        }
                        .padding(.horizontal, 16)
                    }

                    if !store.roomId.isEmpty && !store.roomCryptoStatus.isEmpty {
                        Text("Plaintext scheduled messages are not supported in encrypted sessions")
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.muted)
                            .padding(.horizontal, 16)
                    }

                    if !activeSchedules.isEmpty || canCreateSchedule {
                        HStack {
                            sectionTitle("Scheduled", colors: colors)
                            Spacer()
                            if canCreateSchedule {
                                Button("New") { showCreateSchedule = true }
                                    .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                                    .foregroundColor(colors.ink)
                                    .padding(.trailing, 16)
                            }
                        }
                        if activeSchedules.isEmpty {
                            Text("No scheduled messages for this session.")
                                .font(.system(size: PiTokens.fontSizeSm))
                                .foregroundColor(colors.muted)
                                .padding(.horizontal, 16)
                        } else {
                            VStack(spacing: 10) {
                                ForEach(activeSchedules) { entry in
                                    HStack(alignment: .top, spacing: 10) {
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(entry.displayText)
                                                .font(.system(size: PiTokens.fontSizeBase))
                                                .foregroundColor(colors.ink)
                                                .fixedSize(horizontal: false, vertical: true)
                                            Text(entry.status)
                                                .font(.system(size: PiTokens.fontSizeSm))
                                                .foregroundColor(entry.state == "failed" ? colors.danger : colors.muted)
                                        }
                                        Spacer()
                                        if entry.cancelable {
                                            Button(entry.cancelLabel) {
                                                store.cancelSchedule(entry.id) { ok, message in
                                                    if !ok { rowError = message ?? "Failed to cancel scheduled message" }
                                                }
                                            }
                                            .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                                            .foregroundColor(colors.muted)
                                            .buttonStyle(.plain)
                                        }
                                    }
                                    .padding(12)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .piSheetCard(colors, radius: PiTokens.radiusCard)
                                }
                            }
                            .padding(.horizontal, 16)
                        }
                    }

                    if store.queue.remote.isEmpty && store.queue.outbox.isEmpty && store.queue.host.isEmpty && activeSchedules.isEmpty {
                        PiEmptyStateView(title: "Nothing queued", subtitle: "Messages sent while Pi is busy or offline appear here. You can edit or cancel pending messages.")
                            .padding(.horizontal, 16)
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, 28)
            }
        }
        .piSheetBackdrop(colors)
        .onAppear { store.refreshQueue() }
        .sheet(isPresented: $showCreateSchedule) {
            PiScheduleCreateView().environmentObject(store)
        }
        .alert(item: $unknownRetry) { item in
            Alert(
                title: Text("Retry this message?"),
                message: Text("Its previous attempt may already have reached Pi. Retrying can send it twice."),
                primaryButton: .default(Text("Retry anyway")) {
                    retryOutbox(item, reviewed: true)
                },
                secondaryButton: .cancel()
            )
        }
    }

    private func sectionTitle(_ text: String, colors: PiColorTokens) -> some View {
        Text(text)
            .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
            .foregroundColor(colors.muted)
            .padding(.horizontal, 16)
            .padding(.top, 2)
    }

    private func outboxRow(_ item: BridgeOutboxItem, colors: PiColorTokens) -> some View {
        let replaying = item.status == "replaying" || item.status == "awaiting"
        let subtitle: String = {
            if item.status == "failed" {
                return item.error.isEmpty ? "Send failed" : "Send failed · \(item.error)"
            }
            if item.status == "replaying" { return "Sending…" }
            if item.status == "awaiting" {
                if let handed = item.handedAt {
                    return "Device received it \(piRelativeTime(handed)) · Waiting for Pi"
                }
                return "Delivered to device · Waiting for pi to process"
            }
            if let at = item.at { return "\(piRelativeTime(at)) · Will send in order when connected" }
            return "Will send in order when connected"
        }()
        return VStack(alignment: .leading, spacing: 6) {
            Text(item.text)
                .font(.system(size: PiTokens.fontSizeBase))
                .foregroundColor(colors.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(subtitle)
                .font(.system(size: PiTokens.fontSizeSm))
                .foregroundColor(item.status == "failed" ? colors.danger : colors.muted)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 16) {
                Spacer()
                if item.status == "failed" {
                    Button("Retry") {
                        if item.unknown {
                            unknownRetry = item
                        } else {
                            retryOutbox(item, reviewed: false)
                        }
                    }
                    .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                    .foregroundColor(colors.ink)
                    .buttonStyle(.plain)
                }
                Button("Cancel") {
                    store.outboxCancel(item) { ok, message in
                        if !ok { rowError = message ?? "Could not cancel the pending message" }
                    }
                }
                .font(.system(size: PiTokens.fontSizeSm, weight: .medium))
                .foregroundColor(replaying ? colors.muted : colors.ink)
                .buttonStyle(.plain)
                .disabled(replaying)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .piSheetCard(colors, radius: PiTokens.radiusCard)
    }

    @ViewBuilder
    private func remoteRow(_ item: BridgeQueueItem, colors: PiColorTokens) -> some View {
        if item.status == "injected" {
            VStack(alignment: .leading, spacing: 3) {
                Text(item.text)
                    .font(.system(size: PiTokens.fontSizeBase))
                    .foregroundColor(colors.muted)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Inserted")
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.muted)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .piSheetCard(colors, radius: PiTokens.radiusCard)
        } else if editingId == item.id {
            VStack(alignment: .leading, spacing: 8) {
                if editLoading {
                    Text("Fetching full text…")
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.muted)
                } else {
                    TextEditor(text: $editText)
                        .font(.system(size: PiTokens.fontSizeBase))
                        .foregroundColor(colors.ink)
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .frame(minHeight: 100)
                        .background(colors.surface)
                        .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                        .disabled(editSaving)
                }
                if !editError.isEmpty {
                    Text(editError)
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 10) {
                    Button("Cancel") {
                        editingId = nil
                        editError = ""
                    }
                    .font(.system(size: PiTokens.fontSizeSm, weight: .medium))
                    .foregroundColor(colors.ink)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 38)
                    .background(colors.surface)
                    .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusSmall, style: .continuous))
                    .buttonStyle(.plain)
                    .disabled(editSaving)
                    Button {
                        saveEdit(item)
                    } label: {
                        Text(editSaving ? "Saving…" : "Save")
                            .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                            .foregroundColor(colors.canvas)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 38)
                            .background(colors.ink)
                            .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusSmall, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(editSaving || editLoading || editText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .piSheetCard(colors, radius: PiTokens.radiusCard)
        } else {
            let meta: String = {
                var parts: [String] = [item.segmentLabel, item.sourceLabel]
                if item.at > 0 { parts.append(piRelativeTime(item.at)) }
                return parts.joined(separator: " · ")
            }()
            VStack(alignment: .leading, spacing: 6) {
                Text(item.text)
                    .font(.system(size: PiTokens.fontSizeBase))
                    .foregroundColor(colors.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(item.status == "failed" ? (item.error.isEmpty ? "Send failed" : "Send failed · \(item.error)") : meta)
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(item.status == "failed" ? colors.danger : colors.muted)
                if item.status == "pending" {
                    HStack(spacing: 14) {
                        Spacer()
                        Button("Send now") {
                            store.queueSendNow(item) { ok, message in
                                if !ok { rowError = message ?? "Could not send the queued message now" }
                            }
                        }
                        .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                        .foregroundColor(colors.ink)
                        .buttonStyle(.plain)
                        Button("Edit") { beginEdit(item) }
                            .font(.system(size: PiTokens.fontSizeSm, weight: .medium))
                            .foregroundColor(colors.ink)
                            .buttonStyle(.plain)
                        Button("Cancel") {
                            store.queueCancel(item.id) { ok, message in
                                if !ok { rowError = message ?? "Could not cancel the queued message" }
                            }
                        }
                        .font(.system(size: PiTokens.fontSizeSm, weight: .medium))
                        .foregroundColor(colors.ink)
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .piSheetCard(colors, radius: PiTokens.radiusCard)
        }
    }

    private func beginEdit(_ item: BridgeQueueItem) {
        editError = ""
        editSaving = false
        if item.truncated {
            editingId = item.id
            editLoading = true
            editText = ""
            editBaseHash = item.textHash
            store.fetchQueueFullText(item.id) { text, hash, message in
                editLoading = false
                if let text {
                    editText = text
                    if let hash { editBaseHash = hash }
                } else {
                    editingId = nil
                    rowError = message ?? "Failed to fetch the full text"
                }
            }
        } else {
            editingId = item.id
            editLoading = false
            editText = item.text
            editBaseHash = item.textHash
        }
    }

    private func saveEdit(_ item: BridgeQueueItem) {
        guard !editSaving, !editLoading else { return }
        let trimmed = editText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            editError = "Queued message cannot be empty"
            return
        }
        editSaving = true
        editError = ""
        store.queueEdit(item.id, text: trimmed, baseHash: editBaseHash) { ok, message in
            editSaving = false
            if ok {
                editingId = nil
                editError = ""
            } else {
                editError = message ?? "Could not save the queued message"
            }
        }
    }

    private func retryOutbox(_ item: BridgeOutboxItem, reviewed: Bool) {
        store.outboxRetry(item, reviewed: reviewed) { ok, message in
            if !ok { rowError = message ?? "Retry failed" }
        }
    }
}

// MARK: - Tasks & subagents

struct PiTasksSheet: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    private var doneCount: Int {
        store.taskProgress?.completed ?? store.tasks.filter { $0.status == "completed" }.count
    }

    private var totalCount: Int {
        store.taskProgress?.total ?? store.tasks.count
    }

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        VStack(spacing: 0) {
            PiSheetHeader(title: "Tasks", trailingTitle: "Done") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !store.tasks.isEmpty {
                        Text("\(doneCount)/\(totalCount) complete")
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.muted)
                            .padding(.horizontal, 16)
                        if let progress = store.taskProgress, progress.total > store.tasks.count {
                            Text("Showing \(store.tasks.count) of \(progress.total) tasks")
                                .font(.system(size: PiTokens.fontSizeSm))
                                .foregroundColor(colors.muted)
                                .padding(.horizontal, 16)
                        }
                        VStack(spacing: 0) {
                            ForEach(store.tasks) { task in
                                HStack(alignment: .top, spacing: 10) {
                                    taskIcon(task.status, colors: colors)
                                        .frame(width: 18, height: 20)
                                    Text(task.status == "in_progress" && !task.activeForm.isEmpty ? task.activeForm : task.content)
                                        .font(.system(size: PiTokens.fontSizeBase, weight: task.status == "in_progress" ? .semibold : .regular))
                                        .foregroundColor(task.status == "completed" ? colors.muted : colors.ink)
                                        .strikethrough(task.status == "completed", color: colors.muted)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    Text(task.status == "completed" ? "Done" : (task.status == "in_progress" ? "In progress" : "To do"))
                                        .font(.system(size: PiTokens.fontSizeSm))
                                        .foregroundColor(colors.muted)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 11)
                            }
                        }
                        .piSheetCard(colors, radius: PiTokens.radiusCard)
                        .padding(.horizontal, 16)
                    } else if store.taskListUnavailable {
                        PiEmptyStateView(title: "Tasks unavailable", subtitle: "This session does not currently expose its task list.")
                            .padding(.horizontal, 16)
                    }

                    if !store.subagents.isEmpty {
                        Text("Subagents")
                            .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                            .foregroundColor(colors.muted)
                            .padding(.horizontal, 16)
                        VStack(spacing: 10) {
                            ForEach(store.subagents) { agent in
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(agent.name)
                                            .font(.system(size: PiTokens.fontSizeBase, weight: .semibold))
                                            .foregroundColor(colors.ink)
                                        Spacer()
                                        Text(agent.status == "queued" ? "Queued" : "Running")
                                            .font(.system(size: PiTokens.fontSizeSm))
                                            .foregroundColor(colors.muted)
                                    }
                                    if !agent.task.isEmpty {
                                        Text(agent.task)
                                            .font(.system(size: PiTokens.fontSizeSm))
                                            .foregroundColor(colors.ink2)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    if !agent.currentActivity.isEmpty {
                                        Text(agent.currentActivity)
                                            .font(.system(size: PiTokens.fontSizeSm))
                                            .foregroundColor(colors.muted)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .piSheetCard(colors, radius: PiTokens.radiusCard)
                            }
                        }
                        .padding(.horizontal, 16)
                    }

                    if store.tasks.isEmpty && store.subagents.isEmpty && !store.taskListUnavailable {
                        PiEmptyStateView(title: "No active tasks", subtitle: "Task lists and subagent activity appear here while Pi is working.")
                            .padding(.horizontal, 16)
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, 28)
            }
        }
        .piSheetBackdrop(colors)
    }

    @ViewBuilder
    private func taskIcon(_ status: String, colors: PiColorTokens) -> some View {
        if status == "completed" {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(colors.muted)
        } else if status == "in_progress" {
            ProgressView().controlSize(.mini).tint(colors.muted)
        } else {
            Circle()
                .stroke(colors.muted, lineWidth: 1.5)
                .frame(width: 13, height: 13)
        }
    }
}

// MARK: - Export

struct PiExportSheet: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    let sessionId: String
    let deviceId: String
    let title: String
    let isCurrent: Bool
    @State private var format = "text"
    @State private var result: ExportSessionResult?
    @State private var loading = false
    @State private var error = ""

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        VStack(spacing: 0) {
            PiSheetHeader(title: "Export session", trailingTitle: "Done") { dismiss() }
            VStack(alignment: .leading, spacing: 12) {
                if !title.isEmpty {
                    Text(title)
                        .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                        .foregroundColor(colors.ink)
                        .lineLimit(2)
                        .padding(.horizontal, 16)
                }
                if !isCurrent {
                    Picker("Format", selection: $format) {
                        Text("Text").tag("text")
                        Text("JSONL").tag("jsonl")
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)
                    .onChange(of: format) { _ in load() }
                }
                if loading {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Loading export…")
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.muted)
                    }
                    .padding(.horizontal, 16)
                } else if !error.isEmpty {
                    Text(error)
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.danger)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 16)
                } else if let result {
                    if result.truncated {
                        Text("Export was truncated because it exceeds the per-request size limit.")
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.warning)
                            .padding(.horizontal, 16)
                    }
                    ScrollView {
                        Text(result.text)
                            .font(.system(size: PiTokens.fontSizeSm, design: .monospaced))
                            .foregroundColor(colors.ink)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                    }
                    .piSheetCard(colors, radius: PiTokens.radiusCard)
                    .padding(.horizontal, 16)
                    HStack {
                        if let bytes = result.bytes {
                            Text("\(bytes) bytes")
                                .font(.system(size: PiTokens.fontSizeSm))
                                .foregroundColor(colors.muted)
                        } else if let chars = result.chars {
                            Text("\(chars) characters")
                                .font(.system(size: PiTokens.fontSizeSm))
                                .foregroundColor(colors.muted)
                        }
                        Spacer()
                        Button("Copy") {
                            UIPasteboard.general.string = result.text
                            store.flash("Copied")
                        }
                        .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                        .foregroundColor(colors.ink)
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 16)
                }
                Spacer(minLength: 0)
            }
            .padding(.top, 2)
        }
        .piSheetBackdrop(colors)
        .onAppear { load() }
    }

    private func load() {
        loading = true
        error = ""
        store.exportSession(sessionId: sessionId, deviceId: deviceId, format: format) { output, message in
            loading = false
            if let output {
                result = output
            } else {
                result = nil
                error = message ?? "Export failed"
            }
        }
    }
}

// MARK: - Session tree

struct PiTreeSheet: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var filter = "default"
    @State private var query = ""
    @State private var nodes: [TreeFlatNode] = []
    @State private var total = 0
    @State private var loading = false
    @State private var error = ""
    @State private var summarize = false
    @State private var pendingId: String?
    @State private var searchToken = 0

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        VStack(spacing: 0) {
            PiSheetHeader(title: "Session tree", trailingTitle: "Close") { dismiss() }
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(colors.muted)
                    TextField("Search nodes", text: $query)
                        .font(.system(size: PiTokens.fontSizeMd))
                        .foregroundColor(colors.ink)
                        .textInputAutocapitalization(.never)
                        .disableAutocorrection(true)
                        .onSubmit { load() }
                    if !query.isEmpty {
                        Button {
                            query = ""
                            load()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(colors.muted)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .frame(minHeight: 42)
                .piSheetCard(colors, radius: PiTokens.radiusControl)
                .padding(.horizontal, 16)

                HStack(spacing: 10) {
                    Picker("Filter", selection: $filter) {
                        Text("Default").tag("default")
                        Text("No tools").tag("no-tools")
                        Text("User only").tag("user-only")
                        Text("Bookmarks").tag("labeled-only")
                        Text("All").tag("all")
                    }
                    .pickerStyle(.menu)
                    .onChange(of: filter) { _ in load() }
                    Spacer()
                    Toggle("Summarize", isOn: $summarize)
                        .font(.system(size: PiTokens.fontSizeSm))
                        .fixedSize()
                }
                .padding(.horizontal, 16)

                if loading {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Loading session tree…")
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.muted)
                    }
                    .padding(.horizontal, 16)
                } else if !error.isEmpty {
                    Text(error)
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.danger)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 16)
                    Button("Retry") { load() }
                        .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                        .foregroundColor(colors.ink)
                        .padding(.horizontal, 16)
                        .buttonStyle(.plain)
                } else if nodes.isEmpty {
                    PiEmptyStateView(title: "No nodes to show", subtitle: filter == "default" || query.isEmpty ? "This session has no tree entries." : "Try another filter or search term.")
                        .padding(.horizontal, 16)
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(nodes) { node in
                                Button {
                                    jump(node)
                                } label: {
                                    HStack(alignment: .top, spacing: 8) {
                                        Image(systemName: node.current ? "largecircle.fill.circle" : (node.bookmarked ? "bookmark.fill" : "circle"))
                                            .font(.system(size: 13, weight: .medium))
                                            .foregroundColor(node.current ? colors.ink : colors.muted)
                                            .padding(.top, 2)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(node.label)
                                                .font(.system(size: PiTokens.fontSizeSm, weight: node.current ? .semibold : .regular))
                                                .foregroundColor(colors.ink)
                                                .lineLimit(3)
                                                .multilineTextAlignment(.leading)
                                            if !node.entryType.isEmpty {
                                                Text(node.entryType + (node.role.isEmpty ? "" : " · \(node.role)"))
                                                    .font(.system(size: PiTokens.fontSizeXs))
                                                    .foregroundColor(colors.muted)
                                            }
                                        }
                                        Spacer()
                                        if pendingId == node.id {
                                            ProgressView().controlSize(.mini)
                                        }
                                    }
                                    .padding(.leading, CGFloat(min(node.depth, 12)) * 14 + 12)
                                    .padding(.trailing, 14)
                                    .padding(.vertical, 9)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .disabled(pendingId != nil)
                                if node.id != nodes.last?.id {
                                    Rectangle().fill(colors.strokeSoft).frame(height: 0.5).padding(.leading, CGFloat(min(node.depth, 12)) * 14 + 34)
                                }
                            }
                        }
                        .piSheetCard(colors, radius: PiTokens.radiusCard)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 28)
                    }
                    Text(total > nodes.count ? "Showing \(nodes.count) of \(total) nodes" : "\(nodes.count) nodes")
                        .font(.system(size: PiTokens.fontSizeXs))
                        .foregroundColor(colors.muted)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 8)
                }
            }
            .padding(.top, 2)
        }
        .piSheetBackdrop(colors)
        .onAppear { load() }
        .onChange(of: query) { _ in scheduleLoad() }
    }

    private func scheduleLoad() {
        searchToken += 1
        let token = searchToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            if token == searchToken { load() }
        }
    }

    private func load() {
        loading = true
        error = ""
        store.loadTree(filter: filter, query: query) { loaded, count, message in
            loading = false
            if let message {
                error = message
            } else {
                nodes = loaded
                total = count
            }
        }
    }

    private func jump(_ node: TreeFlatNode) {
        guard pendingId == nil else { return }
        pendingId = node.id
        error = ""
        store.navigateTree(node.id, summarize: summarize) { ok, message in
            pendingId = nil
            if ok {
                dismiss()
            } else {
                error = message ?? "Jump failed"
            }
        }
    }
}

// MARK: - Host diagnostics

struct PiHostDiagSheet: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    let device: BridgeDevice
    @State private var result: HostDiagResult?
    @State private var loading = false
    @State private var error = ""

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        VStack(spacing: 0) {
            PiSheetHeader(title: "Diagnostics", trailingTitle: "Done") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(device.name)
                        .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                        .foregroundColor(colors.ink)
                        .padding(.horizontal, 16)
                    if loading {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("Reading diagnostics…")
                                .font(.system(size: PiTokens.fontSizeSm))
                                .foregroundColor(colors.muted)
                        }
                        .padding(.horizontal, 16)
                    } else if !error.isEmpty {
                        Text(error)
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.danger)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 16)
                        Button("Retry") { load() }
                            .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                            .foregroundColor(colors.ink)
                            .padding(.horizontal, 16)
                            .buttonStyle(.plain)
                    } else if let result {
                        if !result.available {
                            PiEmptyStateView(title: "No diagnostics available", subtitle: result.message)
                                .padding(.horizontal, 16)
                        } else if let diag = result.diag {
                            group(title: "Versions", rows: [
                                ("Pi", diag.piVersion.isEmpty ? "Not provided" : diag.piVersion),
                                ("Node", diag.nodeVersion.isEmpty ? "Not provided" : diag.nodeVersion),
                                ("Extension", diag.extensionVersion.isEmpty ? "Not provided" : diag.extensionVersion),
                                ("Platform", diag.platform.isEmpty ? "Not provided" : [diag.platform, diag.arch].filter { !$0.isEmpty }.joined(separator: " · "))
                            ], colors: colors)
                            group(title: "Attach", rows: attachRows(diag), colors: colors)
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Recent errors (\(diag.recentErrors.count))")
                                    .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                                    .foregroundColor(colors.muted)
                                if diag.recentErrors.isEmpty {
                                    Text("None")
                                        .font(.system(size: PiTokens.fontSizeSm))
                                        .foregroundColor(colors.muted)
                                } else {
                                    ForEach(diag.recentErrors) { issue in
                                        Text(diagErrorLine(issue))
                                            .font(.system(size: PiTokens.fontSizeSm, design: .monospaced))
                                            .foregroundColor(colors.ink2)
                                            .textSelection(.enabled)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .piSheetCard(colors, radius: PiTokens.radiusCard)
                            .padding(.horizontal, 16)
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Log tail")
                                    .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                                    .foregroundColor(colors.muted)
                                Text(diag.logTail.isEmpty ? "(empty)" : diag.logTail)
                                    .font(.system(size: PiTokens.fontSizeXs, design: .monospaced))
                                    .foregroundColor(colors.ink2)
                                    .textSelection(.enabled)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .piSheetCard(colors, radius: PiTokens.radiusCard)
                            .padding(.horizontal, 16)
                            Button("Copy diagnostics") {
                                UIPasteboard.general.string = diagnosticSummary(diag)
                                store.flash("Copied")
                            }
                            .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                            .foregroundColor(colors.ink)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 44)
                            .background(colors.surface)
                            .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                            .buttonStyle(.plain)
                            .padding(.horizontal, 16)
                        }
                    }
                }
                .padding(.top, 2)
                .padding(.bottom, 28)
            }
        }
        .piSheetBackdrop(colors)
        .onAppear { load() }
    }

    private func load() {
        loading = true
        error = ""
        store.loadHostDiag(deviceId: device.id) { output, message in
            loading = false
            if let output {
                result = output
            } else {
                result = nil
                error = message ?? "Failed to read diagnostics"
            }
        }
    }

    private func group(title: String, rows: [(String, String)], colors: PiColorTokens) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                .foregroundColor(colors.muted)
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(alignment: .top, spacing: 10) {
                    Text(row.0)
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.muted)
                        .frame(width: 86, alignment: .leading)
                    Text(row.1)
                        .font(.system(size: PiTokens.fontSizeSm, weight: .medium))
                        .foregroundColor(colors.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .piSheetCard(colors, radius: PiTokens.radiusCard)
        .padding(.horizontal, 16)
    }

    private func attachRows(_ diag: HostDiagModel) -> [(String, String)] {
        var rows: [(String, String)] = []
        rows.append(("Status", diag.attachActive == true ? "Connected" : (diag.attachActive == false ? "Not connected" : "Unknown")))
        if let expires = diag.attachExpiresAt {
            rows.append(("Expires", piFormatDateTime(expires)))
        }
        rows.append(("Device ID", diag.attachDeviceId.isEmpty ? "Not provided" : diag.attachDeviceId))
        if diag.tapState.isEmpty {
            rows.append(("Popup capture", "Not provided"))
        } else {
            let label = diag.tapState == "ok" ? "Normal (popup content visible)" : (diag.tapState == "failed" ? "Expired (falling back to waiting for signal)" : (diag.tapState == "off" ? "Not enabled" : diag.tapState))
            var extra: [String] = []
            if let captures = diag.tapCaptures { extra.append("Captured \(captures)") }
            if let open = diag.tapOpen { extra.append("Open \(open)") }
            rows.append(("Popup capture", label + (extra.isEmpty ? "" : " · " + extra.joined(separator: " · "))))
        }
        return rows
    }

    private func diagErrorLine(_ issue: HostDiagIssue) -> String {
        var parts: [String] = []
        if let at = issue.at { parts.append(piFormatDateTime(at)) }
        if !issue.code.isEmpty { parts.append("[\(issue.code)]") }
        parts.append(issue.message)
        return parts.joined(separator: " ")
    }

    private func diagnosticSummary(_ diag: HostDiagModel) -> String {
        var lines: [String] = ["Pi-Remote host diagnostics", ""]
        lines.append("Pi: \(diag.piVersion.isEmpty ? "Not provided" : diag.piVersion)")
        lines.append("Node: \(diag.nodeVersion.isEmpty ? "Not provided" : diag.nodeVersion)")
        lines.append("Platform: \(diag.platform.isEmpty ? "Not provided" : diag.platform)\(diag.arch.isEmpty ? "" : " · \(diag.arch)")")
        lines.append("Extension: \(diag.extensionVersion.isEmpty ? "Not provided" : diag.extensionVersion)")
        lines.append("")
        lines.append("Attach: \(diag.attachActive == true ? "Connected" : (diag.attachActive == false ? "Not connected" : "Unknown"))")
        lines.append("")
        lines.append("Recent errors (\(diag.recentErrors.count)):")
        if diag.recentErrors.isEmpty {
            lines.append("- None")
        } else {
            for issue in diag.recentErrors { lines.append("- \(diagErrorLine(issue))") }
        }
        lines.append("")
        lines.append("Log tail:")
        lines.append(diag.logTail.isEmpty ? "(empty)" : diag.logTail)
        lines.append("Names, IDs, paths, logs and message text are omitted.")
        return lines.joined(separator: "\n")
    }
}

// MARK: - File reference mentions (@path)

struct PiMentionSheet: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var candidates: [BridgeFileRef] = []
    @State private var query: String = ""
    @State private var loading = true
    @State private var errorText = ""
    @State private var addingPath: String?

    private var pendingPaths: Set<String> {
        Set(store.pendingFiles.map { $0.path })
    }

    private var filtered: [BridgeFileRef] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return candidates }
        var scored: [(file: BridgeFileRef, rank: Int, index: Int)] = []
        for (index, file) in candidates.enumerated() {
            let label = file.label.lowercased()
            let path = file.path.lowercased()
            let rank: Int
            if label.hasPrefix(q) { rank = 0 }
            else if label.contains(q) { rank = 1 }
            else if path.contains(q) { rank = 2 }
            else { continue }
            scored.append((file, rank, index))
        }
        scored.sort { $0.rank != $1.rank ? $0.rank < $1.rank : $0.index < $1.index }
        return scored.map { $0.file }
    }

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        VStack(spacing: 0) {
            PiSheetHeader(title: "File references", trailingTitle: "Done") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Reference files from this session with @path. File contents are not uploaded; the model reads the path itself.")
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 16)
                    if !store.pendingFiles.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Attached (\(store.pendingFiles.count)/10)")
                                .font(.system(size: PiTokens.fontSizeXs, weight: .semibold))
                                .foregroundColor(colors.muted)
                                .padding(.horizontal, 16)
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
                                        .frame(height: 32)
                                        .background(colors.surface)
                                        .clipShape(Capsule())
                                        .overlay(Capsule().stroke(colors.strokeSoft, lineWidth: 0.5))
                                    }
                                }
                                .padding(.horizontal, 16)
                            }
                        }
                    }
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(colors.muted)
                        TextField("Filter files", text: $query)
                            .font(.system(size: PiTokens.fontSizeMd))
                            .foregroundColor(colors.ink)
                            .tint(colors.accent)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 40)
                    .piSheetCard(colors, radius: PiTokens.radiusControl)
                    .padding(.horizontal, 16)
                    if !errorText.isEmpty {
                        Text(errorText)
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.danger)
                            .padding(.horizontal, 16)
                    }
                    if loading {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("Scanning session file references…")
                                .font(.system(size: PiTokens.fontSizeSm))
                                .foregroundColor(colors.muted)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    } else if filtered.isEmpty {
                        PiEmptyStateView(
                            title: candidates.isEmpty ? "No file references yet" : "No matching files",
                            subtitle: candidates.isEmpty
                                ? "Files referenced in this session's tool activity appear here. Open a file or run a tool first."
                                : "Try a different filename or path fragment."
                        )
                        .padding(.horizontal, 16)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(filtered) { file in
                                let attached = pendingPaths.contains(file.path)
                                Button {
                                    if attached {
                                        store.removePendingFile(file.path)
                                    } else {
                                        addingPath = file.path
                                        store.addPendingFile(file.path) { ok, message in
                                            addingPath = nil
                                            if !ok { errorText = message ?? "Could not attach file reference" }
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: attached ? "checkmark.circle.fill" : "doc.text")
                                            .font(.system(size: 15, weight: .medium))
                                            .foregroundColor(attached ? colors.accent : colors.muted)
                                            .frame(width: 20)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(file.label)
                                                .font(.system(size: PiTokens.fontSizeBase, weight: .medium))
                                                .foregroundColor(colors.ink)
                                                .lineLimit(1)
                                            Text(file.path)
                                                .font(.system(size: PiTokens.fontSizeXs))
                                                .foregroundColor(colors.muted)
                                                .lineLimit(1)
                                                .truncationMode(.middle)
                                        }
                                        Spacer(minLength: 0)
                                        if addingPath == file.path {
                                            ProgressView().controlSize(.small)
                                        }
                                    }
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 10)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .disabled(addingPath != nil)
                                Divider()
                                    .background(colors.strokeSoft)
                                    .padding(.leading, 46)
                            }
                        }
                    }
                }
                .padding(.vertical, 8)
            }
        }
        .piSheetBackdrop(colors)
        .onAppear {
            loading = true
            store.loadMentionCandidates { files, message in
                loading = false
                candidates = files
                if let message, !message.isEmpty { errorText = message }
            }
        }
    }
}

// MARK: - Changes pane

struct PiChangesSheet: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var expanded: Set<String> = []
    @State private var initializedRoom = ""

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        VStack(spacing: 0) {
            PiSheetHeader(
                title: "Changes",
                trailingTitle: "Done",
                trailingIcon: "arrow.clockwise",
                onIcon: { store.loadChanges(force: true) },
                onTrailing: { dismiss() }
            )
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if store.changesLoading && store.changesView == nil {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("Loading changes…")
                                .font(.system(size: PiTokens.fontSizeSm))
                                .foregroundColor(colors.muted)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    }
                    if !store.changesError.isEmpty {
                        Text(store.changesError)
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.danger)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 16)
                    }
                    if let view = store.changesView {
                        if view.files.isEmpty {
                            PiEmptyStateView(
                                title: "No files edited in this session yet",
                                subtitle: "Edits and writes from this session appear here, derived from tool records rather than git status."
                            )
                            .padding(.horizontal, 16)
                        } else {
                            HStack(spacing: 10) {
                                Text("+\(view.added)")
                                    .foregroundColor(colors.success)
                                Text("−\(view.removed)")
                                    .foregroundColor(colors.danger)
                                Text("\(view.files.count) file\(view.files.count == 1 ? "" : "s") changed")
                                    .foregroundColor(colors.muted)
                                Spacer(minLength: 0)
                            }
                            .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                            .padding(.horizontal, 16)
                            ForEach(view.files) { file in
                                fileCard(file, colors: colors)
                                    .padding(.horizontal, 16)
                            }
                            if view.truncated {
                                Text("Some change patches are longer than the transfer limit, so only the beginning is shown; counts are lower bounds.")
                                    .font(.system(size: PiTokens.fontSizeSm))
                                    .foregroundColor(colors.muted)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(.horizontal, 16)
                            }
                        }
                    } else if !store.changesLoading && store.changesError.isEmpty && !store.roomId.isEmpty {
                        PiEmptyStateView(
                            title: "No files edited in this session yet",
                            subtitle: "Edits and writes from this session appear here."
                        )
                        .padding(.horizontal, 16)
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, 24)
            }
        }
        .piSheetBackdrop(colors)
        .onAppear {
            store.loadChanges()
            syncExpanded()
        }
        .onChange(of: store.changesView) { _ in
            syncExpanded()
        }
        .onChange(of: store.roomId) { _ in
            syncExpanded()
        }
    }

    private func syncExpanded() {
        guard initializedRoom != store.roomId else { return }
        initializedRoom = store.roomId
        if let first = store.changesView?.files.first {
            expanded = [first.path]
        } else {
            expanded = []
        }
    }

    private func fileCard(_ file: BridgeChangeFile, colors: PiColorTokens) -> some View {
        let open = expanded.contains(file.path)
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                if open { expanded.remove(file.path) } else { expanded.insert(file.path) }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(colors.muted)
                        .rotationEffect(.degrees(open ? 90 : 0))
                    Text(file.path)
                        .font(.system(size: PiTokens.fontSizeSm, weight: .medium, design: .monospaced))
                        .foregroundColor(colors.ink)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if file.isNew {
                        Text("New")
                            .font(.system(size: PiTokens.fontSizeXs, weight: .semibold))
                            .foregroundColor(colors.accentText)
                            .padding(.horizontal, 6)
                            .frame(height: 20)
                            .background(colors.accentSoft)
                            .clipShape(Capsule())
                    }
                    Spacer(minLength: 0)
                    if file.added > 0 {
                        Text("+\(file.added)")
                            .font(.system(size: PiTokens.fontSizeXs, weight: .semibold))
                            .foregroundColor(colors.success)
                    }
                    if file.removed > 0 {
                        Text("−\(file.removed)")
                            .font(.system(size: PiTokens.fontSizeXs, weight: .semibold))
                            .foregroundColor(colors.danger)
                    }
                }
                .padding(.horizontal, 12)
                .frame(minHeight: 42)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open {
                Rectangle().fill(colors.strokeSoft).frame(height: 0.5)
                ScrollView(.horizontal, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(file.rows.enumerated()), id: \.offset) { _, row in
                            diffRow(row, colors: colors)
                        }
                    }
                }
            }
        }
        .piSheetCard(colors, radius: PiTokens.radiusCard)
    }

    @ViewBuilder
    private func diffRow(_ row: BridgeChangeRow, colors: PiColorTokens) -> some View {
        if row.kind == "fold" {
            let text = (row.label?.isEmpty == false ? row.label : nil) ?? "\(row.count ?? 0) unchanged lines"
            HStack {
                Spacer(minLength: 0)
                Text(text)
                    .font(.system(size: PiTokens.fontSizeXs))
                    .foregroundColor(colors.muted)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity)
            .background(colors.surfaceMuted)
        } else {
            let prefix = row.kind == "add" ? "+" : row.kind == "del" ? "−" : " "
            let color: Color = row.kind == "add" ? colors.success : row.kind == "del" ? colors.danger : colors.ink2
            let background: Color = row.kind == "add" ? colors.success.opacity(0.10) : row.kind == "del" ? colors.danger.opacity(0.10) : Color.clear
            HStack(alignment: .top, spacing: 0) {
                Text(row.n.map(String.init) ?? "")
                    .frame(width: 38, alignment: .trailing)
                    .foregroundColor(colors.muted)
                Text(prefix)
                    .frame(width: 18)
                    .foregroundColor(color)
                Text(row.text.isEmpty ? " " : row.text)
                    .foregroundColor(row.kind == "context" ? colors.ink2 : colors.ink)
                    .fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
            }
            .font(.system(size: PiTokens.fontSizeSm, design: .monospaced))
            .padding(.vertical, 2)
            .background(background)
        }
    }
}


// MARK: - Panels & tools (Terminal / Shell / Changes / Files)

struct PiPromptSignalView: View {
    let prompt: BridgeUiPrompt
    @Environment(\.colorScheme) private var colorScheme
    @State private var now = Date()

    private var elapsedText: String {
        let seconds = max(0, Int((now.timeIntervalSince1970 * 1000 - prompt.startedAt) / 1000))
        if seconds < 60 { return "\(seconds)s" }
        let minutes = seconds / 60
        let rest = seconds % 60
        if minutes < 60 { return "\(minutes)m \(rest)s" }
        return "\(minutes / 60)h \(minutes % 60)m"
    }

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        HStack(spacing: 6) {
            Image(systemName: "questionmark.circle")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(colors.warning)
            Text("A popup on your computer is waiting for your answer · waiting for \(elapsedText)")
                .font(.system(size: PiTokens.fontSizeSm))
                .foregroundColor(colors.muted)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            now = Date()
        }
    }
}

enum PiPanelTab: String, CaseIterable, Identifiable {
    case terminal = "Terminal"
    case shell = "Shell"
    case changes = "Changes"
    case files = "Files"
    var id: String { rawValue }
}

struct PiPanelsSheet: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var tab: PiPanelTab = .changes

    init(initialTab: PiPanelTab = .changes) {
        _tab = State(initialValue: initialTab)
    }

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        VStack(spacing: 0) {
            PiSheetHeader(
                title: "Panels & tools",
                trailingTitle: "Done",
                trailingIcon: "arrow.clockwise",
                onIcon: { refreshCurrent() },
                onTrailing: { dismiss() }
            )
            tabPicker(colors)
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
            Group {
                switch tab {
                case .terminal:
                    PiTerminalPanel(colors: colors)
                case .shell:
                    PiShellPanel(colors: colors)
                case .changes:
                    PiChangesContent(colors: colors)
                case .files:
                    PiFilesPanel(colors: colors)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .piSheetBackdrop(colors)
        .onAppear { onTabAppear(tab) }
        .onChange(of: tab) { next in onTabAppear(next) }
    }

    private func tabPicker(_ colors: PiColorTokens) -> some View {
        HStack(spacing: 4) {
            ForEach(PiPanelTab.allCases) { item in
                let selected = item == tab
                Button {
                    tab = item
                } label: {
                    Text(item.rawValue)
                        .font(.system(size: PiTokens.fontSizeSm, weight: selected ? .semibold : .regular))
                        .foregroundColor(selected ? colors.ink : colors.muted)
                        .frame(maxWidth: .infinity)
                        .frame(height: 32)
                        .background(selected ? colors.surface : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusSmall, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(colors.surfaceMuted)
        .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous).stroke(colors.strokeSoft, lineWidth: 0.5))
    }

    private func onTabAppear(_ next: PiPanelTab) {
        switch next {
        case .terminal: break
        case .shell: store.openShell()
        case .changes: store.loadChanges()
        case .files: store.loadFileCandidates()
        }
    }

    private func refreshCurrent() {
        switch tab {
        case .terminal: break
        case .shell: if store.shellStatus != "connecting" { store.restartShell() }
        case .changes: store.loadChanges(force: true)
        case .files: store.loadFileCandidates()
        }
    }
}

struct PiChangesContent: View {
    @EnvironmentObject private var store: RelayChatStore
    let colors: PiColorTokens
    @State private var expanded: Set<String> = []
    @State private var initializedRoom = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if store.changesLoading && store.changesView == nil {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Loading changes…")
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.muted)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
                if !store.changesError.isEmpty {
                    Text(store.changesError)
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.danger)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 16)
                }
                if let view = store.changesView {
                    if view.files.isEmpty {
                        PiEmptyStateView(
                            title: "No files edited in this session yet",
                            subtitle: "Edits and writes from this session appear here, derived from tool records rather than git status."
                        )
                        .padding(.horizontal, 16)
                    } else {
                        HStack(spacing: 10) {
                            Text("+\(view.added)").foregroundColor(colors.success)
                            Text("−\(view.removed)").foregroundColor(colors.danger)
                            Text("\(view.files.count) file\(view.files.count == 1 ? "" : "s") changed")
                                .foregroundColor(colors.muted)
                            Spacer(minLength: 0)
                        }
                        .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                        .padding(.horizontal, 16)
                        ForEach(view.files) { file in
                            fileCard(file)
                                .padding(.horizontal, 16)
                        }
                        if view.truncated {
                            Text("Some change patches are longer than the transfer limit, so only the beginning is shown; counts are lower bounds.")
                                .font(.system(size: PiTokens.fontSizeSm))
                                .foregroundColor(colors.muted)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, 16)
                        }
                    }
                } else if !store.changesLoading && store.changesError.isEmpty && !store.roomId.isEmpty {
                    PiEmptyStateView(
                        title: "No files edited in this session yet",
                        subtitle: "Edits and writes from this session appear here."
                    )
                    .padding(.horizontal, 16)
                }
            }
            .padding(.top, 4)
            .padding(.bottom, 24)
        }
        .onAppear {
            store.loadChanges()
            syncExpanded()
        }
        .onChange(of: store.changesView) { _ in syncExpanded() }
        .onChange(of: store.roomId) { _ in syncExpanded() }
    }

    private func syncExpanded() {
        guard initializedRoom != store.roomId else { return }
        initializedRoom = store.roomId
        if let first = store.changesView?.files.first { expanded = [first.path] }
        else { expanded = [] }
    }

    private func fileCard(_ file: BridgeChangeFile) -> some View {
        let open = expanded.contains(file.path)
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                if open { expanded.remove(file.path) } else { expanded.insert(file.path) }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(colors.muted)
                        .rotationEffect(.degrees(open ? 90 : 0))
                    Text(file.path)
                        .font(.system(size: PiTokens.fontSizeSm, weight: .medium, design: .monospaced))
                        .foregroundColor(colors.ink)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if file.isNew {
                        Text("New")
                            .font(.system(size: PiTokens.fontSizeXs, weight: .semibold))
                            .foregroundColor(colors.accentText)
                            .padding(.horizontal, 6)
                            .frame(height: 20)
                            .background(colors.accentSoft)
                            .clipShape(Capsule())
                    }
                    Spacer(minLength: 0)
                    if file.added > 0 {
                        Text("+\(file.added)")
                            .font(.system(size: PiTokens.fontSizeXs, weight: .semibold))
                            .foregroundColor(colors.success)
                    }
                    if file.removed > 0 {
                        Text("−\(file.removed)")
                            .font(.system(size: PiTokens.fontSizeXs, weight: .semibold))
                            .foregroundColor(colors.danger)
                    }
                }
                .padding(.horizontal, 12)
                .frame(minHeight: 42)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open {
                Rectangle().fill(colors.strokeSoft).frame(height: 0.5)
                ScrollView(.horizontal, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(file.rows.enumerated()), id: \.offset) { _, row in
                            diffRow(row)
                        }
                    }
                }
            }
        }
        .piSheetCard(colors, radius: PiTokens.radiusCard)
    }

    @ViewBuilder
    private func diffRow(_ row: BridgeChangeRow) -> some View {
        if row.kind == "fold" {
            let text = (row.label?.isEmpty == false ? row.label : nil) ?? "\(row.count ?? 0) unchanged lines"
            HStack {
                Spacer(minLength: 0)
                Text(text)
                    .font(.system(size: PiTokens.fontSizeXs))
                    .foregroundColor(colors.muted)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity)
            .background(colors.surfaceMuted)
        } else {
            let prefix = row.kind == "add" ? "+" : row.kind == "del" ? "−" : " "
            let color: Color = row.kind == "add" ? colors.success : row.kind == "del" ? colors.danger : colors.ink2
            let background: Color = row.kind == "add" ? colors.success.opacity(0.10) : row.kind == "del" ? colors.danger.opacity(0.10) : Color.clear
            HStack(alignment: .top, spacing: 0) {
                Text(row.n.map(String.init) ?? "")
                    .frame(width: 38, alignment: .trailing)
                    .foregroundColor(colors.muted)
                Text(prefix)
                    .frame(width: 18)
                    .foregroundColor(color)
                Text(row.text.isEmpty ? " " : row.text)
                    .foregroundColor(row.kind == "context" ? colors.ink2 : colors.ink)
                    .fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
            }
            .font(.system(size: PiTokens.fontSizeSm, design: .monospaced))
            .padding(.vertical, 2)
            .background(background)
        }
    }
}

// MARK: - Terminal panel

struct PiTerminalPanel: View {
    @EnvironmentObject private var store: RelayChatStore
    let colors: PiColorTokens

    private var recentBashTools: [ToolCall] {
        var result: [ToolCall] = []
        for message in store.messages.reversed() {
            for segment in message.process.reversed() {
                if case .tools(let tools) = segment.content {
                    for tool in tools.reversed() where tool.kind == .bash {
                        result.append(tool)
                        if result.count >= 20 { return result }
                    }
                }
            }
        }
        return result
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if recentBashTools.isEmpty {
                    PiEmptyStateView(
                        title: "No terminal commands in this session yet",
                        subtitle: "Bash commands and their output from the current session appear here."
                    )
                    .padding(.horizontal, 16)
                } else {
                    Text("Recent commands from this session")
                        .font(.system(size: PiTokens.fontSizeXs, weight: .semibold))
                        .foregroundColor(colors.muted)
                        .padding(.horizontal, 16)
                    ForEach(recentBashTools) { tool in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(tool.status == .running ? colors.warning : tool.status == .completed ? colors.success : colors.danger)
                                    .frame(width: 7, height: 7)
                                Text("$ \(tool.displayDetail)")
                                    .font(.system(size: PiTokens.fontSizeSm, weight: .medium, design: .monospaced))
                                    .foregroundColor(colors.ink)
                                    .lineLimit(2)
                                    .truncationMode(.middle)
                                Spacer(minLength: 0)
                            }
                            if !tool.output.isEmpty {
                                Text(tool.output)
                                    .font(.system(size: PiTokens.fontSizeSm, design: .monospaced))
                                    .foregroundColor(colors.ink2)
                                    .textSelection(.enabled)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .piSheetCard(colors, radius: PiTokens.radiusCard)
                        .padding(.horizontal, 16)
                    }
                }
            }
            .padding(.top, 4)
            .padding(.bottom, 24)
        }
    }
}

// MARK: - Shell panel

struct PiShellPanel: View {
    @EnvironmentObject private var store: RelayChatStore
    let colors: PiColorTokens
    @State private var input = ""

    private var statusText: String {
        switch store.shellStatus {
        case "connecting": return "Connecting…"
        case "running":
            let cwd = store.shellCwd
            return cwd.isEmpty ? (store.shellShell.isEmpty ? "Shell" : store.shellShell) : "\(store.shellShell) · \(cwd)"
        case "exited": return "Exited"
        case "error": return store.shellError.isEmpty ? "Error" : store.shellError
        default: return "Shell not running"
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Circle()
                    .fill(store.shellStatus == "running" ? colors.success : store.shellStatus == "connecting" ? colors.warning : colors.muted)
                    .frame(width: 7, height: 7)
                Text(statusText)
                    .font(.system(size: PiTokens.fontSizeSm, weight: .medium))
                    .foregroundColor(colors.ink2)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if store.shellEncrypted {
                    Text("encrypted")
                        .font(.system(size: PiTokens.fontSizeXs, weight: .semibold))
                        .foregroundColor(colors.accentText)
                        .padding(.horizontal, 6)
                        .frame(height: 20)
                        .background(colors.accentSoft)
                        .clipShape(Capsule())
                }
                Spacer(minLength: 0)
                shellToolButton("trash", label: "Clear") { store.clearShellLog() }
                shellToolButton("doc.on.doc", label: "Copy") {
                    UIPasteboard.general.string = store.shellLog
                    store.flash("Shell output copied")
                }
                shellToolButton("arrow.clockwise", label: "Restart") { store.restartShell() }
                shellToolButton("stop.fill", label: "Interrupt") { store.sendShellInput("\u{03}") }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            if store.shellStatus == "error" {
                Text(store.shellError)
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.danger)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 6)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    if store.shellLog.isEmpty {
                        Text(store.shellStatus == "connecting" ? "Starting shell…" : "Shell output appears here.")
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 16)
                            .padding(.top, 16)
                    } else {
                        Text(store.shellLog)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(colors.ink)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                    }
                    Color.clear.frame(height: 1).id("shell-bottom")
                }
                .onChange(of: store.shellLog) { _ in
                    DispatchQueue.main.async { withAnimation(.easeOut(duration: 0.12)) { proxy.scrollTo("shell-bottom", anchor: .bottom) } }
                }
                .onAppear {
                    DispatchQueue.main.async { proxy.scrollTo("shell-bottom", anchor: .bottom) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(colors.surfaceMuted)
            .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusCard, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: PiTokens.radiusCard, style: .continuous).stroke(colors.strokeSoft, lineWidth: 0.5))
            .padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    shellKey("Esc", "\u{1B}")
                    shellKey("Tab", "\t")
                    shellKey("↑", "\u{1B}[A")
                    shellKey("↓", "\u{1B}[B")
                    shellKey("←", "\u{1B}[D")
                    shellKey("→", "\u{1B}[C")
                    shellKey("^C", "\u{03}")
                    shellKey("^D", "\u{04}")
                    shellKey("^Z", "\u{1A}")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            HStack(spacing: 8) {
                TextField("Send command…", text: $input)
                    .font(.system(size: PiTokens.fontSizeSm, design: .monospaced))
                    .foregroundColor(colors.ink)
                    .textInputAutocapitalization(.never)
                    .disableAutocorrection(true)
                    .onSubmit { submitInput() }
                    .padding(.horizontal, 12)
                    .frame(minHeight: 42)
                    .piSheetCard(colors, radius: PiTokens.radiusControl)
                Button(action: submitInput) {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(colors.canvas)
                        .frame(width: 42, height: 42)
                        .background(store.shellStatus == "running" ? colors.ink : colors.muted.opacity(0.5))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(store.shellStatus != "running")
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 20)
            .padding(.top, 2)
        }
        .onAppear { store.openShell() }
    }

    private func shellToolButton(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(colors.ink2)
                .frame(width: 32, height: 32)
        }
        .buttonStyle(.plain)
        .piGlassPill(colors, interactive: false)
        .accessibilityLabel(label)
    }

    private func shellKey(_ title: String, _ data: String) -> some View {
        Button {
            store.sendShellInput(data)
        } label: {
            Text(title)
                .font(.system(size: PiTokens.fontSizeSm, design: .monospaced))
                .foregroundColor(colors.ink2)
                .padding(.horizontal, 9)
                .frame(height: 30)
        }
        .buttonStyle(.plain)
        .piGlassPill(colors, interactive: false)
        .disabled(store.shellStatus != "running")
    }

    private func submitInput() {
        let text = input
        input = ""
        store.sendShellInput(text + "\r")
    }
}

// MARK: - Files panel

struct PiFilesPanel: View {
    @EnvironmentObject private var store: RelayChatStore
    let colors: PiColorTokens
    @State private var path = ""
    @State private var file: BridgeFilePayload?
    @State private var loading = false
    @State private var errorText = ""
    @State private var requestedPath = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                TextField("File path in this session directory", text: $path)
                    .font(.system(size: PiTokens.fontSizeSm, design: .monospaced))
                    .foregroundColor(colors.ink)
                    .textInputAutocapitalization(.never)
                    .disableAutocorrection(true)
                    .onSubmit { openFile(path) }
                    .padding(.horizontal, 12)
                    .frame(minHeight: 42)
                    .piSheetCard(colors, radius: PiTokens.radiusControl)
                Button {
                    openFile(path)
                } label: {
                    Text("Open")
                        .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                        .foregroundColor(colors.canvas)
                        .padding(.horizontal, 14)
                        .frame(height: 42)
                        .background(path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? colors.muted.opacity(0.5) : colors.ink)
                        .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(loading || path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 10)
            if loading {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Loading file…")
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            }
            if !errorText.isEmpty {
                Text(errorText)
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.danger)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
            }
            if let loaded = file {
                fileView(loaded)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Files referenced in this session")
                            .font(.system(size: PiTokens.fontSizeXs, weight: .semibold))
                            .foregroundColor(colors.muted)
                        if store.fileCandidates.isEmpty {
                            Text("No file references in this session yet. Enter a path above to preview a file inside the session directory.")
                                .font(.system(size: PiTokens.fontSizeSm))
                                .foregroundColor(colors.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            ForEach(store.fileCandidates) { item in
                                Button {
                                    path = item.path
                                    openFile(item.path)
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: "doc.text")
                                            .font(.system(size: 13))
                                            .foregroundColor(colors.muted)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.label)
                                                .font(.system(size: PiTokens.fontSizeMd, weight: .medium))
                                                .foregroundColor(colors.ink)
                                                .lineLimit(1)
                                            if item.path != item.label {
                                                Text(item.path)
                                                    .font(.system(size: PiTokens.fontSizeXs, design: .monospaced))
                                                    .foregroundColor(colors.muted)
                                                    .lineLimit(1)
                                                    .truncationMode(.middle)
                                            }
                                        }
                                        Spacer(minLength: 0)
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundColor(colors.muted)
                                    }
                                    .padding(.horizontal, 12)
                                    .frame(minHeight: 48)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .piSheetCard(colors, radius: PiTokens.radiusControl)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                    .padding(.bottom, 24)
                }
            }
        }
        .onAppear { store.loadFileCandidates() }
    }

    @ViewBuilder
    private func fileView(_ loaded: BridgeFilePayload) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(loaded.name.isEmpty ? (loaded.resolvedPath.isEmpty ? requestedPath : loaded.resolvedPath) : loaded.name)
                    .font(.system(size: PiTokens.fontSizeSm, weight: .semibold, design: .monospaced))
                    .foregroundColor(colors.ink)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let size = loaded.size {
                    Text(ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file))
                        .font(.system(size: PiTokens.fontSizeXs))
                        .foregroundColor(colors.muted)
                }
                Spacer(minLength: 0)
                Button {
                    UIPasteboard.general.string = loaded.isText ? loaded.data : (loaded.resolvedPath.isEmpty ? requestedPath : loaded.resolvedPath)
                    store.flash(loaded.isText ? "File contents copied" : "File path copied")
                } label: {
                    Text(loaded.isText ? "Copy" : "Copy path")
                        .font(.system(size: PiTokens.fontSizeXs, weight: .semibold))
                        .foregroundColor(colors.ink2)
                        .padding(.horizontal, 9)
                        .frame(height: 28)
                }
                .buttonStyle(.plain)
                .piGlassPill(colors, interactive: false)
                Button {
                    file = nil
                    errorText = ""
                    requestedPath = ""
                } label: {
                    Text("Close")
                        .font(.system(size: PiTokens.fontSizeXs, weight: .semibold))
                        .foregroundColor(colors.ink2)
                        .padding(.horizontal, 9)
                        .frame(height: 28)
                }
                .buttonStyle(.plain)
                .piGlassPill(colors, interactive: false)
            }
            .padding(.horizontal, 16)
            if !loaded.resolvedPath.isEmpty && !requestedPath.isEmpty && loaded.resolvedPath != requestedPath {
                Text(loaded.resolvedPath)
                    .font(.system(size: PiTokens.fontSizeXs, design: .monospaced))
                    .foregroundColor(colors.muted)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.horizontal, 16)
            }
            if loaded.truncated {
                Text("Showing the first 5 MB only.")
                    .font(.system(size: PiTokens.fontSizeXs))
                    .foregroundColor(colors.warning)
                    .padding(.horizontal, 16)
            }
            if loaded.isImage {
                if let data = Data(base64Encoded: loaded.data), let image = UIImage(data: data) {
                    ScrollView([.vertical, .horizontal]) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity, maxHeight: 560)
                            .padding(12)
                    }
                } else {
                    Text("The original image data is empty or in an invalid format")
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.danger)
                        .padding(.horizontal, 16)
                        .padding(.top, 12)
                }
            } else if loaded.isText {
                textPreview(loaded.data)
            } else {
                Text("This file can't be previewed: only UTF-8 text and PNG / JPEG / GIF / WebP images are supported")
                    .font(.system(size: PiTokens.fontSizeSm))
                    .foregroundColor(colors.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.bottom, 12)
    }

    private func textPreview(_ text: String) -> some View {
        let allLines = text.components(separatedBy: "\n")
        let maxLines = 4000
        let shown = allLines.prefix(maxLines)
        let limited = allLines.count > maxLines
        return ScrollView([.vertical, .horizontal]) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(shown.enumerated()), id: \.offset) { index, line in
                    HStack(alignment: .top, spacing: 0) {
                        Text("\(index + 1)")
                            .frame(width: 44, alignment: .trailing)
                            .foregroundColor(colors.muted)
                        Rectangle().fill(colors.strokeSoft).frame(width: 0.5).padding(.horizontal, 8)
                        Text(line.isEmpty ? " " : line)
                            .foregroundColor(colors.ink)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .font(.system(size: PiTokens.fontSizeSm, design: .monospaced))
                    .padding(.vertical, 1)
                }
                if limited {
                    Text("Preview limited to the first \(maxLines) lines.")
                        .font(.system(size: PiTokens.fontSizeXs))
                        .foregroundColor(colors.muted)
                        .padding(.top, 8)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .background(colors.surfaceMuted)
        .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusCard, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: PiTokens.radiusCard, style: .continuous).stroke(colors.strokeSoft, lineWidth: 0.5))
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    private func openFile(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !loading else { return }
        loading = true
        errorText = ""
        requestedPath = trimmed
        store.readFile(path: trimmed) { result in
            loading = false
            switch result {
            case .success(let payload):
                file = payload
                path = payload.resolvedPath.isEmpty ? trimmed : payload.resolvedPath
            case .failure(let error):
                file = nil
                errorText = error.localizedDescription
            }
        }
    }
}


// MARK: - Compact / host info / inspect

struct PiCompactSheet: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var instructions = ""
    @State private var compacting = false
    @State private var result = ""
    @State private var error = ""

    private var canRun: Bool {
        store.authed && store.online && !store.roomId.isEmpty && !store.isStreaming && !compacting
    }

    private var disabledReason: String? {
        if !store.authed { return "Not connected to the relay" }
        if !store.online { return "Local pi isn't running" }
        if store.roomId.isEmpty { return "Open a session first" }
        if store.isStreaming { return "pi is busy; wait for this turn to finish" }
        return nil
    }

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        VStack(spacing: 0) {
            PiSheetHeader(title: "Compact context", trailingTitle: "Close") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Summarizes the conversation so far to free up context. Custom instructions are optional.")
                        .font(.system(size: PiTokens.fontSizeSm))
                        .foregroundColor(colors.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 16)
                    TextField("Custom instructions (optional)", text: $instructions, axis: .vertical)
                        .font(.system(size: PiTokens.fontSizeBase))
                        .foregroundColor(colors.ink)
                        .tint(colors.accent)
                        .lineLimit(2...5)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .piSheetCard(colors, radius: PiTokens.radiusControl)
                        .padding(.horizontal, 16)
                    if let disabledReason {
                        Text(disabledReason)
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.muted)
                            .padding(.horizontal, 16)
                    }
                    Button {
                        runCompact()
                    } label: {
                        HStack(spacing: 8) {
                            if compacting {
                                ProgressView().controlSize(.small).tint(colors.ink)
                            }
                            Text(compacting ? "Compacting…" : "Compact context")
                                .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
                        }
                        .foregroundColor(colors.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                    }
                    .buttonStyle(.plain)
                    .piGlassPill(colors, interactive: true)
                    .disabled(!canRun)
                    .opacity(canRun ? 1 : 0.5)
                    .padding(.horizontal, 16)
                    if !error.isEmpty {
                        Text(error)
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.danger)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 16)
                    }
                    if !result.isEmpty {
                        Text(result)
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .piSheetCard(colors, radius: PiTokens.radiusCard)
                            .padding(.horizontal, 16)
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, 24)
            }
        }
        .piSheetBackdrop(colors)
    }

    private func runCompact() {
        guard canRun else { return }
        compacting = true
        error = ""
        result = ""
        store.compactSession(instructions: instructions) { message, err in
            compacting = false
            if let err {
                error = err
            } else {
                result = message ?? "Context compacted"
            }
        }
    }
}

struct PiHostInfoSheet: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    let kind: String
    var initialTitle: String = ""
    @State private var info: BridgeHostInfo?
    @State private var loading = true
    @State private var error = ""

    private var title: String {
        if let info, !info.title.isEmpty { return info.title }
        if !initialTitle.isEmpty { return initialTitle }
        switch kind {
        case "systemPrompt": return "System prompt"
        case "sessionState": return "Session state"
        case "hostSettings": return "Host settings"
        default: return "Host info"
        }
    }

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        VStack(spacing: 0) {
            PiSheetHeader(
                title: title,
                trailingTitle: "Done",
                trailingIcon: "arrow.clockwise",
                onIcon: { load() },
                onTrailing: { dismiss() }
            )
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if loading {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("Loading…")
                                .font(.system(size: PiTokens.fontSizeSm))
                                .foregroundColor(colors.muted)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    } else if !error.isEmpty {
                        Text(error)
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.danger)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 16)
                        Button("Retry") { load() }
                            .font(.system(size: PiTokens.fontSizeSm, weight: .semibold))
                            .foregroundColor(colors.ink)
                            .padding(.horizontal, 14)
                            .frame(height: 34)
                            .buttonStyle(.plain)
                            .piGlassPill(colors)
                            .padding(.horizontal, 16)
                    } else if let info {
                        if info.clipped {
                            Text("Output was clipped to fit the transfer limit.")
                                .font(.system(size: PiTokens.fontSizeXs))
                                .foregroundColor(colors.muted)
                                .padding(.horizontal, 16)
                        }
                        if !info.text.isEmpty {
                            Text(info.text)
                                .font(.system(size: info.mono ? PiTokens.fontSizeSm : PiTokens.fontSizeBase, design: info.mono ? .monospaced : .default))
                                .foregroundColor(colors.ink)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .piSheetCard(colors, radius: PiTokens.radiusCard)
                                .padding(.horizontal, 16)
                        }
                        Button {
                            UIPasteboard.general.string = info.text
                            store.flash("Copied")
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "doc.on.doc")
                                    .font(.system(size: 12, weight: .medium))
                                Text("Copy")
                                    .font(.system(size: PiTokens.fontSizeSm, weight: .medium))
                            }
                            .foregroundColor(colors.ink)
                            .padding(.horizontal, 14)
                            .frame(height: 34)
                        }
                        .buttonStyle(.plain)
                        .piGlassPill(colors, interactive: true)
                        .padding(.horizontal, 16)
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, 24)
            }
        }
        .piSheetBackdrop(colors)
        .onAppear { load() }
    }

    private func load() {
        loading = true
        error = ""
        store.readHostInfo(kind: kind) { value, message in
            loading = false
            if let message, !message.isEmpty {
                error = message
                info = nil
            } else {
                info = value
            }
        }
    }
}

struct PiInspectSheet: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var pageId = "tools"
    @State private var info: BridgeHostInfo?
    @State private var loading = true
    @State private var error = ""

    private static let pages: [(id: String, label: String)] = [
        ("tools", "Full tool list"),
        ("auth", "Provider auth"),
        ("mcp", "MCP"),
        ("scoped", "Model scope"),
        ("routing", "Virtual routing"),
        ("flags", "Extension flags"),
        ("children", "Session tree"),
        ("labels", "Bookmarks"),
        ("git", "Git branches"),
        ("projection", "Context projection"),
    ]

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        VStack(spacing: 0) {
            PiSheetHeader(
                title: "Inspect",
                trailingTitle: "Done",
                trailingIcon: "arrow.clockwise",
                onIcon: { load() },
                onTrailing: { dismiss() }
            )
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(PiInspectSheet.pages, id: \.id) { page in
                        Button {
                            pageId = page.id
                            load()
                        } label: {
                            Text(page.label)
                                .font(.system(size: PiTokens.fontSizeSm, weight: pageId == page.id ? .semibold : .regular))
                                .foregroundColor(pageId == page.id ? colors.ink : colors.muted)
                                .padding(.horizontal, 12)
                                .frame(height: 32)
                        }
                        .buttonStyle(.plain)
                        .piGlassPill(colors, interactive: pageId == page.id)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if loading {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("Inspecting…")
                                .font(.system(size: PiTokens.fontSizeSm))
                                .foregroundColor(colors.muted)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    } else if !error.isEmpty {
                        Text(error)
                            .font(.system(size: PiTokens.fontSizeSm))
                            .foregroundColor(colors.danger)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 16)
                    } else if let info {
                        if info.clipped {
                            Text("Output was clipped to fit the transfer limit.")
                                .font(.system(size: PiTokens.fontSizeXs))
                                .foregroundColor(colors.muted)
                                .padding(.horizontal, 16)
                        }
                        Text(info.text.isEmpty ? "No data" : info.text)
                            .font(.system(size: PiTokens.fontSizeSm, design: .monospaced))
                            .foregroundColor(colors.ink)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .piSheetCard(colors, radius: PiTokens.radiusCard)
                            .padding(.horizontal, 16)
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, 24)
            }
        }
        .piSheetBackdrop(colors)
        .onAppear { load() }
    }

    private func load() {
        loading = true
        error = ""
        store.readHostInfo(kind: "inspect", pageId: pageId) { value, message in
            loading = false
            if let message, !message.isEmpty {
                error = message
                info = nil
            } else {
                info = value
            }
        }
    }
}

// MARK: - Command palette

struct PiCommandPaletteView: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    var onOpenSidebar: () -> Void = {}
    @State private var query = ""
    @State private var searchResult: BridgeSearchResult?
    @State private var bodyLoading = false
    @State private var bodyError = ""
    @State private var searchWork: DispatchWorkItem?
    @State private var showNewChat = false
    @State private var showCompact = false
    @State private var showTree = false
    @State private var showUsage = false
    @State private var showInspect = false
    @State private var showSettings = false
    @FocusState private var queryFocused: Bool

    private struct PaletteCommand: Identifiable {
        let id: String
        let label: String
        let icon: String
    }

    private let commands: [PaletteCommand] = [
        PaletteCommand(id: "new", label: "New session", icon: "square.and.pencil"),
        PaletteCommand(id: "sidebar", label: "Open sidebar", icon: "sidebar.left"),
        PaletteCommand(id: "compact", label: "Compact context", icon: "arrow.down.to.line"),
        PaletteCommand(id: "regenerate", label: "Regenerate answer", icon: "arrow.clockwise"),
        PaletteCommand(id: "tree", label: "Session tree", icon: "list.bullet.indent"),
        PaletteCommand(id: "usage", label: "Usage", icon: "chart.bar"),
        PaletteCommand(id: "inspect", label: "Inspect local info", icon: "magnifyingglass"),
        PaletteCommand(id: "settings", label: "Settings", icon: "gearshape"),
    ]

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var offlineReason: String? {
        if !store.authed { return "Not connected to the relay" }
        if !store.online { return "Local pi isn't running" }
        if store.roomId.isEmpty { return "Open a session first" }
        return nil
    }

    private func commandEnabled(_ id: String) -> Bool {
        if id == "sidebar" || id == "settings" { return true }
        return offlineReason == nil
    }

    private func commandDisabledReason(_ id: String) -> String? {
        if id == "compact" || id == "regenerate" {
            if store.isStreaming { return "pi is busy; wait for this turn to finish" }
        }
        return offlineReason
    }

    private var filteredCommands: [PaletteCommand] {
        let q = trimmedQuery.lowercased()
        if q.isEmpty { return commands }
        return commands.filter { $0.label.lowercased().contains(q) || $0.id.contains(q) }
    }

    private var filteredSessions: [BridgeSession] {
        let q = trimmedQuery.lowercased()
        let sorted = store.sessions.sorted { lhs, rhs in
            if lhs.current != rhs.current { return lhs.current }
            return lhs.updatedAt > rhs.updatedAt
        }
        if q.isEmpty { return Array(sorted.prefix(4)) }
        return Array(sorted.filter {
            $0.title.lowercased().contains(q) || $0.cwd.lowercased().contains(q) || $0.deviceName.lowercased().contains(q)
        }.prefix(12))
    }

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        VStack(spacing: 0) {
            PiSheetHeader(title: "Commands", trailingTitle: "Close") { dismiss() }
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(colors.muted)
                TextField("Search commands, sessions, messages…", text: $query)
                    .font(.system(size: PiTokens.fontSizeBase))
                    .foregroundColor(colors.ink)
                    .tint(colors.accent)
                    .focused($queryFocused)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                    .submitLabel(.search)
                    .onSubmit { scheduleSearch(immediate: true) }
            }
            .padding(.horizontal, 12)
            .frame(height: 42)
            .piSheetCard(colors, radius: PiTokens.radiusControl)
            .padding(.horizontal, 16)
            .padding(.bottom, 8)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !filteredCommands.isEmpty {
                        sectionLabel("Commands", colors: colors)
                        VStack(spacing: 0) {
                            ForEach(Array(filteredCommands.enumerated()), id: \.element.id) { index, command in
                                let enabled = commandEnabled(command.id)
                                Button {
                                    runCommand(command.id)
                                } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 10) {
                                            Image(systemName: command.icon)
                                                .font(.system(size: 14, weight: .medium))
                                                .foregroundColor(enabled ? colors.ink : colors.muted)
                                                .frame(width: 20)
                                            Text(command.label)
                                                .font(.system(size: PiTokens.fontSizeBase))
                                                .foregroundColor(enabled ? colors.ink : colors.muted)
                                            Spacer(minLength: 0)
                                        }
                                        if !enabled, let reason = commandDisabledReason(command.id) {
                                            Text(reason)
                                                .font(.system(size: PiTokens.fontSizeXs))
                                                .foregroundColor(colors.muted)
                                                .padding(.leading, 30)
                                        }
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .disabled(!enabled)
                                if index < filteredCommands.count - 1 {
                                    Rectangle().fill(colors.strokeSoft).frame(height: 0.5).padding(.leading, 42)
                                }
                            }
                        }
                        .piSheetCard(colors, radius: PiTokens.radiusCard)
                        .padding(.horizontal, 16)
                    }

                    if !filteredSessions.isEmpty {
                        sectionLabel(trimmedQuery.isEmpty ? "Recent sessions" : "Sessions", colors: colors)
                        VStack(spacing: 0) {
                            ForEach(Array(filteredSessions.enumerated()), id: \.element.id) { index, row in
                                Button {
                                    store.openSession(row)
                                    dismiss()
                                } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(row.title.isEmpty ? row.id : row.title)
                                            .font(.system(size: PiTokens.fontSizeBase, weight: row.current ? .semibold : .regular))
                                            .foregroundColor(colors.ink)
                                            .lineLimit(1)
                                        if !row.cwd.isEmpty || !row.deviceName.isEmpty {
                                            Text([row.deviceName, row.cwd].filter { !$0.isEmpty }.joined(separator: " · "))
                                                .font(.system(size: PiTokens.fontSizeXs))
                                                .foregroundColor(colors.muted)
                                                .lineLimit(1)
                                                .truncationMode(.middle)
                                        }
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                if index < filteredSessions.count - 1 {
                                    Rectangle().fill(colors.strokeSoft).frame(height: 0.5).padding(.leading, 12)
                                }
                            }
                        }
                        .piSheetCard(colors, radius: PiTokens.radiusCard)
                        .padding(.horizontal, 16)
                    }

                    if trimmedQuery.count >= 2 {
                        sectionLabel("Conversation content", colors: colors)
                        if bodyLoading {
                            HStack(spacing: 8) {
                                ProgressView().controlSize(.small)
                                Text("Searching messages…")
                                    .font(.system(size: PiTokens.fontSizeSm))
                                    .foregroundColor(colors.muted)
                            }
                            .padding(.horizontal, 16)
                        } else if !bodyError.isEmpty {
                            Text(bodyError)
                                .font(.system(size: PiTokens.fontSizeSm))
                                .foregroundColor(colors.danger)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, 16)
                        } else if let result = searchResult {
                            if !result.truncatedText.isEmpty || !result.partialText.isEmpty {
                                Text([result.truncatedText, result.partialText].filter { !$0.isEmpty }.joined(separator: " · "))
                                    .font(.system(size: PiTokens.fontSizeXs))
                                    .foregroundColor(colors.muted)
                                    .padding(.horizontal, 16)
                            }
                            if result.body.isEmpty {
                                Text(result.bodyError.isEmpty ? "No message matches" : result.bodyError)
                                    .font(.system(size: PiTokens.fontSizeSm))
                                    .foregroundColor(colors.muted)
                                    .padding(.horizontal, 16)
                            } else {
                                VStack(spacing: 0) {
                                    ForEach(Array(result.body.enumerated()), id: \.element.id) { index, hit in
                                        Button {
                                            store.openSearchHit(hit)
                                            dismiss()
                                        } label: {
                                            VStack(alignment: .leading, spacing: 3) {
                                                HStack(spacing: 6) {
                                                    Text(hit.title.isEmpty ? (hit.sessionId.isEmpty ? hit.session : hit.sessionId) : hit.title)
                                                        .font(.system(size: PiTokens.fontSizeBase, weight: .medium))
                                                        .foregroundColor(colors.ink)
                                                        .lineLimit(1)
                                                    Spacer(minLength: 0)
                                                    if hit.matchCount > 0 {
                                                        Text("\(hit.matchCount) match\(hit.matchCount == 1 ? "" : "es")")
                                                            .font(.system(size: PiTokens.fontSizeXs))
                                                            .foregroundColor(colors.muted)
                                                    }
                                                }
                                                ForEach(Array(hit.snippets.prefix(2).enumerated()), id: \.offset) { _, snippet in
                                                    Text(snippet)
                                                        .font(.system(size: PiTokens.fontSizeSm))
                                                        .foregroundColor(colors.ink2)
                                                        .lineLimit(2)
                                                        .fixedSize(horizontal: false, vertical: true)
                                                }
                                            }
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 10)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                        if index < result.body.count - 1 {
                                            Rectangle().fill(colors.strokeSoft).frame(height: 0.5).padding(.leading, 12)
                                        }
                                    }
                                }
                                .piSheetCard(colors, radius: PiTokens.radiusCard)
                                .padding(.horizontal, 16)
                            }
                        }
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, 24)
            }
        }
        .piSheetBackdrop(colors)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { queryFocused = true }
        }
        .onChange(of: query) { _ in scheduleSearch(immediate: false) }
        .sheet(isPresented: $showNewChat) {
            PiNewChatView().environmentObject(store).preferredColorScheme(store.theme.colorScheme)
        }
        .sheet(isPresented: $showCompact) {
            PiCompactSheet().environmentObject(store).preferredColorScheme(store.theme.colorScheme)
        }
        .sheet(isPresented: $showTree) {
            PiTreeSheet().environmentObject(store).preferredColorScheme(store.theme.colorScheme)
        }
        .sheet(isPresented: $showUsage) {
            PiUsageView().environmentObject(store).preferredColorScheme(store.theme.colorScheme)
        }
        .sheet(isPresented: $showInspect) {
            PiInspectSheet().environmentObject(store).preferredColorScheme(store.theme.colorScheme)
        }
        .sheet(isPresented: $showSettings) {
            SettingsSheetView().environmentObject(store).preferredColorScheme(store.theme.colorScheme)
        }
    }

    private func sectionLabel(_ text: String, colors: PiColorTokens) -> some View {
        Text(text)
            .font(.system(size: PiTokens.fontSizeXs, weight: .semibold))
            .foregroundColor(colors.muted)
            .textCase(.uppercase)
            .padding(.horizontal, 20)
    }

    private func runCommand(_ id: String) {
        switch id {
        case "new":
            showNewChat = true
        case "sidebar":
            dismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { onOpenSidebar() }
        case "compact":
            showCompact = true
        case "regenerate":
            dismiss()
            store.regenerate { ok, message in
                if !ok { store.flash(message ?? "Regenerate answer failed") }
            }
        case "tree":
            showTree = true
        case "usage":
            showUsage = true
        case "inspect":
            showInspect = true
        case "settings":
            showSettings = true
        default:
            break
        }
    }

    private func scheduleSearch(immediate: Bool) {
        searchWork?.cancel()
        let q = trimmedQuery
        bodyError = ""
        if q.count < 2 {
            searchResult = nil
            bodyLoading = false
            return
        }
        let work = DispatchWorkItem {
            bodyLoading = true
            store.search(q) { result, message in
                guard trimmedQuery == q else { return }
                bodyLoading = false
                if let message, !message.isEmpty {
                    bodyError = message
                    searchResult = nil
                } else {
                    searchResult = result
                }
            }
        }
        searchWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (immediate ? 0 : 0.25), execute: work)
    }
}
