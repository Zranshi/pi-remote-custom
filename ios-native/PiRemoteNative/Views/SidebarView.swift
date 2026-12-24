import SwiftUI

struct SidebarRoom: Identifiable, Equatable {
    let id: String
    let title: String
    let subtitle: String
    var active: Bool = false
}

struct SidebarView: View {
    @Environment(\.colorScheme) private var colorScheme
    let rooms: [SidebarRoom]
    let onSelect: (SidebarRoom) -> Void
    let onNewChat: () -> Void
    let onSettings: () -> Void
    let onConnection: () -> Void

    private let navItems: [(icon: String, title: String)] = [
        ("bubble.left.and.bubble.right", "Chats"),
        ("clock", "Scheduled"),
        ("desktopcomputer", "Devices"),
        ("slider.horizontal.3", "Customize"),
        ("wifi", "Connection"),
        ("chart.bar", "Usage")
    ]

    var body: some View {
        let colors = PiTokens.colors(for: colorScheme)
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Pi-Remote")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(colors.ink)
                Spacer()
                Button(action: onSettings) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(colors.ink)
                        .frame(width: 40, height: 40)
                        .piGlassSurface(AnyShape(Circle()), fallbackFill: colors.surface, fallbackStroke: colors.stroke, interactive: true)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Search")
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, 18)

            VStack(spacing: 2) {
                ForEach(navItems, id: \.title) { item in
                    Button {
                        if item.title == "Customize" { onSettings() }
                        if item.title == "Connection" { onConnection() }
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: item.icon)
                                .font(.system(size: 18, weight: .medium))
                                .frame(width: 26)
                                .foregroundStyle(colors.ink)
                            Text(item.title)
                                .font(.system(size: PiTokens.fontSizeBase))
                                .foregroundStyle(colors.ink)
                            Spacer()
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 46)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    sectionLabel("Pinned", colors: colors)
                    Button {} label: {
                        HStack(spacing: 12) {
                            Image(systemName: "bubble.left")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(colors.ink)
                                .frame(width: 22)
                            Text("Pi-Remote 使用小贴士")
                                .font(.system(size: PiTokens.fontSizeBase))
                                .foregroundStyle(colors.ink)
                                .lineLimit(1)
                            Spacer()
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 42)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 8)

                    sectionLabel("Recents", colors: colors)
                    VStack(spacing: 4) {
                        ForEach(rooms) { room in
                            Button {
                                onSelect(room)
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "bubble.left")
                                        .font(.system(size: 16, weight: .medium))
                                        .foregroundStyle(colors.ink)
                                        .frame(width: 22)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(room.title)
                                            .font(.system(size: PiTokens.fontSizeBase, weight: room.active ? .semibold : .regular))
                                            .foregroundStyle(colors.ink)
                                            .lineLimit(1)
                                        Text(room.subtitle)
                                            .font(.system(size: PiTokens.fontSizeXs))
                                            .foregroundStyle(colors.muted)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .background(room.active ? colors.surfaceActive : Color.clear)
                                .clipShape(RoundedRectangle(cornerRadius: PiTokens.radiusControl, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 8)
                }
                .padding(.top, 4)
            }

            Spacer(minLength: 8)

            HStack {
                Button(action: onNewChat) {
                    HStack(spacing: 8) {
                        Image(systemName: "square.and.pencil")
                            .font(.system(size: 16, weight: .semibold))
                        Text("Chat")
                            .font(.system(size: PiTokens.fontSizeBase, weight: .semibold))
                    }
                    .foregroundStyle(colors.canvas)
                    .padding(.horizontal, 18)
                    .frame(height: 46)
                    .piGlassSurface(AnyShape(Capsule()), fallbackFill: colors.ink, fallbackStroke: .clear, interactive: true, tint: colors.ink)
                }
                .buttonStyle(.plain)

                Spacer()

                Button(action: onSettings) {
                    Text("π")
                        .font(.system(size: 19, weight: .bold, design: .serif))
                        .foregroundStyle(.white)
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
    }

    private func sectionLabel(_ title: String, colors: PiColorTokens) -> some View {
        Text(title)
            .font(.system(size: PiTokens.fontSizeMd, weight: .semibold))
            .foregroundStyle(colors.ink)
            .padding(.horizontal, 18)
            .padding(.top, 18)
            .padding(.bottom, 8)
    }
}
