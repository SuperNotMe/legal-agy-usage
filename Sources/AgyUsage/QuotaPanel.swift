import AppKit
import SwiftUI

/// 面板的尺寸常量。卡片圆角由外框圆角推导，保证两者同心。
private enum Metrics {
    static let width: CGFloat = 320
    static let cornerRadius: CGFloat = 24
    static let padding: CGFloat = 12 // 卡片到外框的距离
    static let cardCornerRadius = cornerRadius - padding
    static let cardPadding: CGFloat = 14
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
            footer
        }
        .padding(Metrics.padding)
        .frame(width: Metrics.width)
        .background(.regularMaterial, in: panelShape)
        .overlay(panelShape.strokeBorder(.separator))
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

    /// 底栏左侧的状态。没有数据时，主体已经显示状态，底栏不重复。
    private var status: String? {
        guard !store.groups.isEmpty else { return nil }
        if store.isRefreshing { return "正在刷新…" }
        if let error = store.errorMessage {
            return [error, store.updatedAgo].compactMap { $0 }.joined(separator: " · ")
        }
        return store.updatedAgo
    }

    private var footer: some View {
        HStack {
            if let status {
                Text(status)
            }
            Spacer()
            settingsMenu
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, Metrics.cardPadding)
        .padding(.bottom, 2)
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
            Image(systemName: "ellipsis.circle")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }
}

private struct GroupCard: View {
    let group: QuotaGroup
    let menuBarEye: (QuotaRow) -> MenuBarEye?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 5) {
                if group.prefix == GroupPrefix.gemini {
                    Image(nsImage: GeminiLogo.color).resizable().frame(width: 15, height: 15)
                }
                Text(group.title)
            }
            .font(.headline)

            ForEach(group.rows) { QuotaRowView(row: $0, tint: tint, menuBarEye: menuBarEye($0)) }
        }
        .padding(Metrics.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quinary, in: RoundedRectangle(cornerRadius: Metrics.cardCornerRadius, style: .continuous))
    }

    private var tint: Color {
        switch group.prefix {
        case GroupPrefix.gemini: Color(red: 0x42 / 255, green: 0x85 / 255, blue: 0xF4 / 255)
        case GroupPrefix.thirdParty: Color(red: 0xD9 / 255, green: 0x77 / 255, blue: 0x57 / 255)
        default: .secondary
        }
    }
}

private struct QuotaRowView: View {
    let row: QuotaRow
    let tint: Color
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
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(row.window).foregroundStyle(.secondary)
                Spacer()
                remainingText
            }
            if let percent = row.percent {
                SegmentedBar(percent: percent, tint: tint)
            }
            if let resetText = row.resetText {
                Label(resetText, systemImage: "clock.arrow.circlepath")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .monospacedDigit()
    }

    private var remainingText: Text {
        switch row.remaining {
        case .unused: Text("未使用").foregroundStyle(.secondary)
        case .fraction(let fraction):
            Text("剩余 \(Text(toPercentText(fraction)).fontWeight(.semibold).foregroundStyle(.primary))").foregroundStyle(.secondary)
        case .amount(let amount): Text(amount).fontWeight(.semibold)
        }
    }
}

/// 选择菜单栏和 Dock 显示哪一项额度的按钮：点亮为实心眼睛，其他为淡色划线眼睛。
private struct MenuBarEye: View {
    static let width: CGFloat = 22

    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isOn ? "eye.fill" : "eye.slash")
                .foregroundStyle(isOn ? .primary : .tertiary)
                .frame(width: Self.width, height: Self.width)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("设为主要显示项")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
