import SwiftUI

/// 由许多细竖条组成的进度条：剩余部分为实色，已用部分为同色淡色。
/// 用 Shape 直接在 SwiftUI 主渲染树绘制，不依赖 Canvas 的独立绘图层。
struct SegmentedBar: View {
    let percent: Int
    let tint: Color

    private let segmentWidth: CGFloat = 3
    private let gap: CGFloat = 2

    var body: some View {
        ZStack {
            SegmentsShape(percent: percent, filled: false, segmentWidth: segmentWidth, gap: gap)
                .fill(tint.opacity(0.22))
            SegmentsShape(percent: percent, filled: true, segmentWidth: segmentWidth, gap: gap)
                .fill(tint)
        }
        .frame(maxWidth: .infinity, minHeight: 14, maxHeight: 14)
        .accessibilityElement()
        .accessibilityValue("\(percent)%")
    }
}

private struct SegmentsShape: Shape {
    let percent: Int
    let filled: Bool
    let segmentWidth: CGFloat
    let gap: CGFloat

    func path(in rect: CGRect) -> Path {
        let count = Int((rect.width + gap) / (segmentWidth + gap))
        guard count > 0 else { return Path() }
        let clamped = min(max(percent, 0), 100)
        let filledCount = Int((Double(count) * Double(clamped) / 100).rounded())
        let range = filled ? 0..<filledCount : filledCount..<count
        let cornerSize = CGSize(width: segmentWidth / 2, height: segmentWidth / 2)
        var path = Path()
        for index in range {
            let segment = CGRect(x: CGFloat(index) * (segmentWidth + gap), y: 0, width: segmentWidth, height: rect.height)
            path.addRoundedRect(in: segment, cornerSize: cornerSize, style: .circular)
        }
        return path
    }
}
