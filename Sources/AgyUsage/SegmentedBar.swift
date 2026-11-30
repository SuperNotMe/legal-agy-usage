import SwiftUI

/// 由许多细竖条组成的进度条：剩余部分为实色，已用部分为同色淡色。
struct SegmentedBar: View {
    let percent: Int
    let tint: Color

    private let segmentWidth: CGFloat = 3
    private let gap: CGFloat = 2

    var body: some View {
        Canvas { context, size in
            let count = Int((size.width + gap) / (segmentWidth + gap))
            let filled = Int((Double(count) * Double(percent) / 100).rounded())
            for index in 0..<count {
                let rect = CGRect(x: CGFloat(index) * (segmentWidth + gap), y: 0, width: segmentWidth, height: size.height)
                let color = index < filled ? tint : tint.opacity(0.22)
                context.fill(Path(roundedRect: rect, cornerRadius: segmentWidth / 2), with: .color(color))
            }
        }
        .frame(height: 14)
        .accessibilityElement()
        .accessibilityValue("\(percent)%")
    }
}
