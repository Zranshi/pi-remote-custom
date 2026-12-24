import SwiftUI
import Foundation
import UIKit

struct RootView: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.colorScheme) private var colorScheme
    @State private var showSidebar = false
    @State private var showSettings = false
    @State private var showConnection = false

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        ZStack(alignment: .leading) {
            ChatScreen(
                onOpenSidebar: { withAnimation(.easeInOut(duration: 0.2)) { showSidebar = true } },
                onOpenSettings: { showSettings = true }
            )

            if showSidebar {
                Color.black.opacity(0.38)
                    .ignoresSafeArea()
                    .onTapGesture { withAnimation(.easeInOut(duration: 0.2)) { showSidebar = false } }

                SidebarView(
                    rooms: store.rooms,
                    onSelect: { room in
                        store.selectRoom(room.id)
                        withAnimation(.easeInOut(duration: 0.2)) { showSidebar = false }
                    },
                    onNewChat: { withAnimation(.easeInOut(duration: 0.2)) { showSidebar = false } },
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
        }
        .sheet(isPresented: $showSettings) {
            SettingsSheetView()
                .environmentObject(store)
        }
        .sheet(isPresented: $showConnection) {
            ConnectionSheetView()
                .environmentObject(store)
        }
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
    let onOpenSettings: () -> Void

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
                }
                ComposerView()
                    .disabled(store.dialogs.contains(where: { $0.answerable }))
            }
        }
        .background(colors.canvas.ignoresSafeArea())
    }

    private func header(colors: PiColorTokens) -> some View {
        HStack {
            Button(action: onOpenSidebar) {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(colors.ink)
                    .frame(width: 40, height: 40)
                    .piGlassSurface(AnyShape(Circle()), fallbackFill: colors.surface, fallbackStroke: colors.stroke, interactive: true)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open sidebar")

            Spacer()

            Button(action: onOpenSettings) {
                Image(systemName: "ellipsis")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(colors.ink)
                    .frame(width: 40, height: 40)
                    .piGlassSurface(AnyShape(Circle()), fallbackFill: colors.surface, fallbackStroke: colors.stroke, interactive: true)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("More")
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
                    if store.messages.isEmpty {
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
                .padding(.top, 62)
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
    @Environment(\.colorScheme) private var colorScheme
    let message: ChatMessage
    var showsActions: Bool = false

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        switch message.role {
        case .user:
            HStack {
                Spacer(minLength: 42)
                Text(message.text)
                    .font(.system(size: PiTokens.fontSizeBase))
                    .foregroundStyle(colors.ink)
                    .lineSpacing(4)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(colors.userBubble)
                    .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusBubble, style: .continuous))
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
                    MessageActionsRow(text: message.text)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct MessageActionsRow: View {
    @Environment(\.colorScheme) private var colorScheme
    let text: String

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        HStack(spacing: 20) {
            Button {
                UIPasteboard.general.string = text
            } label: {
                Image(systemName: "doc.on.doc")
            }
            .accessibilityLabel("Copy")
            Image(systemName: "hand.thumbsup")
                .accessibilityLabel("Good response")
            Image(systemName: "hand.thumbsdown")
                .accessibilityLabel("Bad response")
            Image(systemName: "speaker.wave.2")
                .accessibilityLabel("Read aloud")
            Image(systemName: "square.and.arrow.up")
                .accessibilityLabel("Share")
            Image(systemName: "ellipsis")
                .accessibilityLabel("More")
        }
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(colors.muted)
        .buttonStyle(.plain)
        .padding(.top, 2)
    }
}

private enum MarkdownBlock {
    case paragraph(String)
    case heading(Int, String)
    case code(String, String)
    case quote(String)
    case list([String], Bool)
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
            if let _ = bulletItem(trimmed) {
                var items: [String] = []
                while index < lines.count {
                    let candidate = lines[index].trimmingCharacters(in: .whitespaces)
                    guard let item = bulletItem(candidate) else { break }
                    items.append(item)
                    index += 1
                }
                blocks.append(.list(items, false))
                continue
            }
            if let _ = orderedItem(trimmed) {
                var items: [String] = []
                while index < lines.count {
                    let candidate = lines[index].trimmingCharacters(in: .whitespaces)
                    guard let item = orderedItem(candidate) else { break }
                    items.append(item)
                    index += 1
                }
                blocks.append(.list(items, true))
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
        case .list(let items, let ordered):
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(ordered ? "\(index + 1)." : "•")
                            .font(.system(size: fontSize))
                            .foregroundColor(colors.muted)
                            .frame(minWidth: ordered ? 20 : 10, alignment: .trailing)
                        piInlineMarkdown(item)
                            .font(.system(size: fontSize))
                            .foregroundColor(color)
                            .lineSpacing(4)
                            .fixedSize(horizontal: false, vertical: true)
                    }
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
                        ToolRowView(tool: tool)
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
                    ToolRowView(tool: tool)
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

struct ComposerView: View {
    @EnvironmentObject private var store: RelayChatStore
    @Environment(\.colorScheme) private var colorScheme

    private var hasText: Bool {
        !store.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        HStack(alignment: .bottom, spacing: 8) {
            Button {} label: {
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(colors.ink)
                    .frame(width: 32, height: 36)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Attach")

            TextField(
                "",
                text: $store.draft,
                prompt: Text("Ask Pi-Remote…").foregroundColor(colors.muted),
                axis: .vertical
            )
            .font(.system(size: PiTokens.fontSizeBase))
            .foregroundStyle(colors.ink)
            .tint(colors.accent)
            .lineLimit(1...5)
            .padding(.vertical, 8)

            Button {
                if store.isStreaming {
                    store.stop()
                } else if hasText {
                    store.send()
                }
            } label: {
                Image(systemName: store.isStreaming ? "stop.fill" : (hasText ? "arrow.up" : "mic"))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(colors.canvas)
                    .frame(width: 34, height: 34)
                    .background(colors.ink)
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(!hasText && !store.isStreaming)
            .accessibilityLabel(store.isStreaming ? "Stop" : (hasText ? "Send" : "Voice"))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .piGlassSurface(
            AnyShape(RoundedRectangle(cornerRadius: PiTokens.radiusComposer, style: .continuous)),
            fallbackFill: colors.composerBg,
            fallbackStroke: colors.strokeSoft,
            interactive: true
        )
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
    }
}
