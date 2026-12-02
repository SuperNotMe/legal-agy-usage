import AppKit
import SwiftUI

/// 面板的尺寸常量。卡片圆角由外框圆角推导，保证两者同心。
private enum Metrics {
    static let width: CGFloat = 320
    static let cornerRadius: CGFloat = 30
    static let padding: CGFloat = 12 // 卡片到外框的距离
    static let cardCornerRadius = cornerRadius - padding
    static let cardPadding: CGFloat = 14
}

/// 面板的固定浅色调：银灰玻璃外框、更亮的卡片、黑色强调色。面板不跟随深色模式。
private enum Palette {
    static let ink = Color(white: 0.04)

    static let panelTint = LinearGradient(
        stops: [
            .init(color: Color(white: 0.93, opacity: 0.62), location: 0),
            .init(color: Color(white: 0.84, opacity: 0.58), location: 0.55),
            .init(color: Color(white: 0.81, opacity: 0.62), location: 1),
        ],
        startPoint: .top, endPoint: .bottom
    )
    static let cardFill = LinearGradient(
        stops: [
            .init(color: Color(white: 0.965, opacity: 0.94), location: 0),
            .init(color: Color(white: 0.89, opacity: 0.9), location: 0.6),
            .init(color: Color(white: 0.84, opacity: 0.92), location: 1),
        ],
        startPoint: .top, endPoint: .bottom
    )

    /// 玻璃边缘的高光：上边缘最亮，向下渐弱。
    static func rimLight(top: Double, bottom: Double) -> LinearGradient {
        LinearGradient(colors: [.white.opacity(top), .white.opacity(bottom)], startPoint: .top, endPoint: .bottom)
    }

    static let darkButton = LinearGradient(colors: [Color(white: 0.11), Color(white: 0.02)], startPoint: .top, endPoint: .bottom)
    static let lightButton = LinearGradient(colors: [.black.opacity(0.07), .black.opacity(0.11)], startPoint: .top, endPoint: .bottom)
}

/// 点击菜单栏按钮或 Dock 图标后弹出的面板。
struct QuotaPanel: View {
    let store: QuotaStore

    @AppStorage(SettingsKey.showInMenuBar) private var showInMenuBar = true
    @AppStorage(SettingsKey.showInDock) private var showInDock = true
    @AppStorage(SettingsKey.showThirdParty) private var showThirdParty = false
    @AppStorage(RefreshInterval.defaultsKey) private var refreshIntervalMinutes = RefreshInterval.defaultMinutes
    @AppStorage(MenuBarBucket.defaultsKey) private var menuBarBucket = MenuBarBucket.defaultID

    var body: some View {
        VStack(spacing: 0) {
            settingsMenu
            if let status {
                StatusCapsule(text: status).padding(.top, 4)
            }
            VStack(spacing: Metrics.padding) {
                if store.groups.isEmpty {
                    Text(emptyMessage)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                } else {
                    ForEach(visibleGroups(store.groups, showThirdParty: showThirdParty)) {
                        GroupCard(group: $0, menuBarEye: menuBarEye)
                    }
                }
            }
            .padding(.top, 14)
        }
        .padding(Metrics.padding)
        .frame(width: Metrics.width)
        .modifier(GlassPanelBackground(shape: panelShape))
    }

    /// 可以显示在菜单栏和 Dock 的行带一个眼睛按钮；点亮的是正在显示的额度。
    private func menuBarEye(for row: QuotaRow) -> MenuBarEye? {
        guard menuBarCandidates(store.groups).contains(where: { $0.id == row.id }) else { return nil }
        let shownID = menuBarRow(store.groups, selectedID: menuBarBucket)?.id
        return MenuBarEye(isOn: row.id == shownID) { menuBarBucket = row.id }
    }

    private var panelShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Metrics.cornerRadius, style: .continuous)
    }

    private var emptyMessage: String {
        if store.isRefreshing {
            "正在获取额度…"
        } else if let error = store.errorMessage {
            error
        } else {
            "暂无额度数据"
        }
    }

    /// 顶部胶囊里的状态。没有数据时，主体已经显示状态，胶囊不重复。
    private var status: String? {
        guard !store.groups.isEmpty else { return nil }
        if store.isRefreshing { return "正在刷新…" }
        if let error = store.errorMessage {
            return [error, store.updatedAgo].compactMap { $0 }.joined(separator: " · ")
        }
        return store.updatedAgo
    }

    // macOS 27 默认隐藏菜单项图标，所以菜单项只用文字。
    private var settingsMenu: some View {
        Menu {
            Button("立即刷新") { store.refresh() }
                .keyboardShortcut("r")
                .disabled(store.isRefreshing)
            Divider()
            // 两处只剩一处显示时，禁用它的开关，避免应用无处可见。
            Toggle("在菜单栏显示", isOn: $showInMenuBar).disabled(!showInDock)
            Toggle("在 Dock 显示", isOn: $showInDock).disabled(!showInMenuBar)
            Divider()
            Toggle("显示 Claude / GPT", isOn: $showThirdParty)
            Picker("刷新间隔", selection: $refreshIntervalMinutes) {
                ForEach(RefreshInterval.choices, id: \.self) { Text("\($0) 分钟").tag($0) }
            }
            .pickerStyle(.menu)
            Divider()
            Button("退出") { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q")
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 15, weight: .heavy))
                .foregroundStyle(Palette.ink)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .padding(.vertical, 4)
        .accessibilityLabel("设置")
    }
}

/// 外框：macOS 26 起用原生 Liquid Glass，之前的系统用 material；两者都叠一层固定的银灰色调和边缘高光。
private struct GlassPanelBackground<S: InsettableShape>: ViewModifier {
    let shape: S

    func body(content: Content) -> some View {
        let tinted = content
            .background(Palette.panelTint, in: shape)
            .overlay(shape.strokeBorder(Palette.rimLight(top: 0.95, bottom: 0.35), lineWidth: 1))
            .overlay(shape.stroke(.black.opacity(0.12), lineWidth: 0.5))
        if #available(macOS 26, *) {
            // 透明窗口里的 glassEffect 会在窗口四角画出矩形边缘，按外框形状裁掉。
            tinted.glassEffect(.regular, in: shape).clipShape(shape)
        } else {
            tinted.background(.regularMaterial, in: shape)
        }
    }
}

private struct StatusCapsule: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 11.5))
            .foregroundStyle(Color(white: 0.13))
            .lineLimit(1)
            .padding(.horizontal, 12)
            .padding(.vertical, 3)
            .background(.black.opacity(0.11), in: Capsule())
            .overlay(Capsule().strokeBorder(Palette.rimLight(top: 0, bottom: 0.6), lineWidth: 0.5))
    }
}

private struct GroupCard: View {
    let group: QuotaGroup
    let menuBarEye: (QuotaRow) -> MenuBarEye?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                if let icon {
                    IconTile(content: icon)
                }
                Text(group.title).font(.system(size: 15, weight: .semibold))
            }
            .padding(.bottom, 4)

            ForEach(Array(group.rows.enumerated()), id: \.element.id) { index, row in
                if index > 0 {
                    Rectangle().fill(.black.opacity(0.08)).frame(height: 0.5)
                }
                QuotaRowView(row: row, menuBarEye: menuBarEye(row))
            }
        }
        .padding(Metrics.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.cardFill, in: cardShape)
        .overlay(cardShape.strokeBorder(Palette.rimLight(top: 1, bottom: 0.5), lineWidth: 1))
        .overlay(cardShape.stroke(.black.opacity(0.08), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.14), radius: 7, y: 4)
    }

    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Metrics.cardCornerRadius, style: .continuous)
    }

    /// Gemini 用彩色 logo；Claude / GPT 用黑色图标；未知分组不显示图标。
    private var icon: Image? {
        switch group.prefix {
        case GroupPrefix.gemini: Image(nsImage: GeminiLogo.color).resizable()
        case GroupPrefix.thirdParty: Image(systemName: "sparkle").resizable()
        default: nil
        }
    }
}

/// 白色圆角方块里的分组图标。
private struct IconTile: View {
    let content: Image

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        content
            .aspectRatio(contentMode: .fit)
            .foregroundStyle(Palette.ink)
            .frame(width: 16, height: 16)
            .frame(width: 32, height: 32)
            .background(LinearGradient(colors: [.white, Color(white: 0.945)], startPoint: .top, endPoint: .bottom), in: shape)
            .overlay(shape.stroke(.black.opacity(0.12), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.08), radius: 1, y: 1)
    }
}

private struct QuotaRowView: View {
    let row: QuotaRow
    let menuBarEye: MenuBarEye?

    var body: some View {
        HStack(spacing: 12) {
            details
            // 没有眼睛按钮的行也留出同宽空位，所有卡片的进度条右端才能对齐。
            if let menuBarEye {
                menuBarEye
            } else {
                Color.clear.frame(width: MenuBarEye.width)
            }
        }
        .padding(.top, 12)
        .padding(.bottom, 2)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(row.window).font(.system(size: 13)).foregroundStyle(.secondary)
                Spacer()
                remainingText
            }
            if let percent = row.percent {
                ThinBar(percent: percent).padding(.top, 9)
            }
            if let resetText = row.resetText {
                Label(resetText, systemImage: "clock.arrow.circlepath")
                    .labelStyle(ResetLabelStyle())
                    .padding(.top, 8)
            }
        }
        .padding(.bottom, 8)
    }

    private var remainingText: Text {
        switch row.remaining {
        case .unused: Text("未使用").font(.system(size: 12)).foregroundStyle(.secondary)
        case .fraction(let fraction):
            Text("剩余 \(Text(toPercentText(fraction)).font(.system(size: 13, weight: .semibold, design: .monospaced)).foregroundStyle(Palette.ink))")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        case .amount(let amount):
            Text(amount).font(.system(size: 13, weight: .semibold, design: .monospaced)).foregroundStyle(Palette.ink)
        }
    }
}

/// 重置倒计时：小号等宽字体，图标与文字间距紧凑。
private struct ResetLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon.font(.system(size: 10)).foregroundStyle(.tertiary)
            configuration.title.font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
        }
    }
}

/// 3pt 黑色细线进度条：黑色为剩余部分，浅灰轨道为已用部分。
private struct ThinBar: View {
    let percent: Int

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(.black.opacity(0.16))
            LeadingFraction(fraction: Double(min(max(percent, 0), 100)) / 100).fill(Palette.ink)
        }
        .frame(height: 3)
        .accessibilityElement()
        .accessibilityValue("\(percent)%")
    }
}

/// 从左端开始、占总宽度 `fraction` 的胶囊。用 Shape 绘制，宽度直接取布局给出的矩形。
private struct LeadingFraction: Shape {
    let fraction: Double

    func path(in rect: CGRect) -> Path {
        let filled = CGRect(x: rect.minX, y: rect.minY, width: rect.width * fraction, height: rect.height)
        return Path(roundedRect: filled, cornerRadius: rect.height / 2)
    }
}

/// 选择菜单栏和 Dock 显示哪一项额度的按钮：点亮为黑色实心圆，其他为浅灰圆。
private struct MenuBarEye: View {
    static let width: CGFloat = 26

    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isOn ? "eye.fill" : "eye.slash")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(isOn ? Color.white : Color(white: 0.45))
                .frame(width: Self.width, height: Self.width)
                .background(isOn ? Palette.darkButton : Palette.lightButton, in: Circle())
                .overlay(Circle().strokeBorder(Palette.rimLight(top: isOn ? 0.18 : 0.5, bottom: 0), lineWidth: 0.5))
                .shadow(color: .black.opacity(isOn ? 0.25 : 0), radius: 2.5, y: 2)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("设为主要显示项")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
