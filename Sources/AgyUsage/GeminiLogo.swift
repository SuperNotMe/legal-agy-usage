import AppKit

/// Gemini 官方 logo，来自 lobehub/lobe-icons（MIT 许可，见 THIRD_PARTY_NOTICES）。
/// 原 SVG 的弧线命令是紧凑写法（例：`0 01-4.45`），CoreSVG 不能解析；这里只把数字之间改为空格分隔，数值不变。
@MainActor
enum GeminiLogo {
    private static let path = "M 20.616 10.835 a 14.147 14.147 0 0 1 -4.45 -3.001 14.111 14.111 0 0 1 -3.678 -6.452 .503 .503 0 0 0 -.975 0 14.134 14.134 0 0 1 -3.679 6.452 14.155 14.155 0 0 1 -4.45 3.001 c -.65 .28 -1.318 .505 -2.002 .678 a .502 .502 0 0 0 0 .975 c .684 .172 1.35 .397 2.002 .677 a 14.147 14.147 0 0 1 4.45 3.001 14.112 14.112 0 0 1 3.679 6.453 .502 .502 0 0 0 .975 0 c .172 -.685 .397 -1.351 .677 -2.003 a 14.145 14.145 0 0 1 3.001 -4.45 14.113 14.113 0 0 1 6.453 -3.678 .503 .503 0 0 0 0 -.975 13.245 13.245 0 0 1 -2.003 -.678 z"

    /// 单色模板图，用于菜单栏，自动跟随菜单栏文字颜色。
    static let template: NSImage = {
        let image = makeImage(#"<path d="\#(path)"/>"#)
        image.isTemplate = true
        return image
    }()

    /// 带官方渐变的彩色图，用于面板。
    static let color = makeImage("""
        <defs>
          <linearGradient id="green" gradientUnits="userSpaceOnUse" x1="7" x2="11" y1="15.5" y2="12">
            <stop stop-color="#08B962"/><stop offset="1" stop-color="#08B962" stop-opacity="0"/>
          </linearGradient>
          <linearGradient id="red" gradientUnits="userSpaceOnUse" x1="8" x2="11.5" y1="5.5" y2="11">
            <stop stop-color="#F94543"/><stop offset="1" stop-color="#F94543" stop-opacity="0"/>
          </linearGradient>
          <linearGradient id="yellow" gradientUnits="userSpaceOnUse" x1="3.5" x2="17.5" y1="13.5" y2="12">
            <stop stop-color="#FABC12"/><stop offset=".46" stop-color="#FABC12" stop-opacity="0"/>
          </linearGradient>
        </defs>
        <path d="\(path)" fill="#3186FF"/>
        <path d="\(path)" fill="url(#green)"/>
        <path d="\(path)" fill="url(#red)"/>
        <path d="\(path)" fill="url(#yellow)"/>
        """)

    private static func makeImage(_ body: String) -> NSImage {
        let svg = #"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24">\#(body)</svg>"#
        return NSImage(data: Data(svg.utf8))!
    }
}
