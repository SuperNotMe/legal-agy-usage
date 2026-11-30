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

/// 点击菜单栏按钮后弹出的面板。
struct QuotaPanel: View {
    let store: QuotaStore

    @AppStorage("showThirdParty") private var showThirdParty = false

    var body: some View {
        VStack(spacing: Metrics.padding) {
            if store.groups.isEmpty {
                Text("运行一次 agy 后显示额度")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            } else {
                ForEach(visibleGroups(store.groups, showThirdParty: showThirdParty)) { GroupCard(group: $0) }
            }
            footer
        }
        .padding(Metrics.padding)
        .frame(width: Metrics.width)
        .background(.regularMaterial, in: panelShape)
        .overlay(panelShape.strokeBorder(.separator))
    }

    private var panelShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Metrics.cornerRadius, style: .continuous)
    }

    private var footer: some View {
        HStack {
            Toggle("显示 Claude / GPT", isOn: $showThirdParty)
                .toggleStyle(.switch)
                .controlSize(.mini)
            Spacer()
            Button("退出") { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q")
                .buttonStyle(.borderless)
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .padding(.horizontal, Metrics.cardPadding)
        .padding(.bottom, 2)
    }
}

private struct GroupCard: View {
    let group: QuotaGroup

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 5) {
                if group.prefix == GroupPrefix.gemini {
                    Image(nsImage: GeminiLogo.color).resizable().frame(width: 15, height: 15)
                }
                Text(group.title)
            }
            .font(.headline)

            ForEach(group.rows) { QuotaRowView(row: $0, tint: tint) }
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

    var body: some View {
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
        case .percent(let percent):
            Text("剩余 \(Text("\(percent)%").fontWeight(.semibold).foregroundStyle(.primary))").foregroundStyle(.secondary)
        case .amount(let amount): Text(amount).fontWeight(.semibold)
        }
    }
}
