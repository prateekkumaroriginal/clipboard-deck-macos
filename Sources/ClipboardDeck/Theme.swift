import SwiftUI

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xff) / 255,
            green: Double((hex >> 8) & 0xff) / 255,
            blue: Double(hex & 0xff) / 255,
            opacity: alpha
        )
    }
}

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xff) / 255,
            green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255,
            alpha: alpha
        )
    }
}

/// sRGB values from the GNOME stylesheet (see DESIGN.md).
enum Palette {
    static let accent = Color(hex: 0xe7aa3d)
    static let accentHover = Color(hex: 0xf2bc58)
    static let onAccent = Color(hex: 0x211a0e)
    static let ink = Color(hex: 0xf2f2f6)
    static let muted = Color(hex: 0xabadb7)
    static let popup = Color(hex: 0x1c1e25)
    static let raised = Color(hex: 0x2b2e37)
    static let raisedHover = Color(hex: 0x363a45)
    static let headerIcon = Color(hex: 0xd7d8df)
    static let searchBorder = Color(hex: 0x40434e)
    static let item = Color(hex: 0x2b2e37)
    static let itemHover = Color(hex: 0x343741)
    static let itemSelected = Color(hex: 0x39352c)
    static let itemArchived = Color(hex: 0x272a31)
    static let itemArchivedHover = Color(hex: 0x30333b)
    static let thumbnail = Color(hex: 0x181a20)
    static let actionHover = Color(hex: 0x403a2e)
    static let dangerInk = Color(hex: 0xffc1bc)
    static let dangerHover = Color(hex: 0x66282f)
    static let backdrop = Color(hex: 0x07070a, alpha: 0.64)
    static let dialogScrim = Color(hex: 0x07070a, alpha: 0.72)
    static let recorderScrim = Color(hex: 0x0b0c0f, alpha: 0.76)
    static let dialog = Color(hex: 0x24262e)
    static let dialogBorder = Color(hex: 0x4a4d58)
    static let errorInk = Color(hex: 0xffb4ae)
    static let disabledOpacity = 96.0 / 255.0

    static let selection = NSColor(hex: 0x7c3d81)
}

enum Metrics {
    static let popupWidth: CGFloat = 440
    static let popupHeight: CGFloat = 580
    static let helpWidth: CGFloat = 300
    static let panelGap: CGFloat = 12
    static let settingsWidth: CGFloat = 680
    static let settingsHeight: CGFloat = 780
}

/// Popup placement on the active screen, matching the GNOME layout rules.
struct DeckLayout {
    var popup: CGRect
    var help: CGRect
    var settings: CGRect

    init(size: CGSize, showHelp: Bool) {
        let width = size.width
        let height = size.height
        let popupHeight = min(Metrics.popupHeight, max(420, height - 96))
        let popupY = max(48, (height * 0.42 - Metrics.popupHeight / 2).rounded())
        let hasSideRoom = width >= Metrics.popupWidth + Metrics.panelGap + Metrics.helpWidth + 40

        var popupX = ((width - Metrics.popupWidth) / 2).rounded()
        var helpWidth = Metrics.helpWidth
        var helpX = ((width - helpWidth) / 2).rounded()
        if showHelp && hasSideRoom {
            let groupWidth = Metrics.popupWidth + Metrics.panelGap + Metrics.helpWidth
            popupX = ((width - groupWidth) / 2).rounded()
            helpX = popupX + Metrics.popupWidth + Metrics.panelGap
        } else if showHelp {
            helpWidth = min(Metrics.popupWidth, width - 20)
            helpX = ((width - helpWidth) / 2).rounded()
        }

        let settingsWidth = min(Metrics.settingsWidth, max(420, width - 40))
        let settingsHeight = min(Metrics.settingsHeight, max(520, height - 56))

        popup = CGRect(x: popupX, y: popupY, width: Metrics.popupWidth, height: popupHeight)
        help = CGRect(x: helpX, y: popupY, width: helpWidth, height: popupHeight)
        settings = CGRect(
            x: ((width - settingsWidth) / 2).rounded(),
            y: ((height - settingsHeight) / 2).rounded(),
            width: settingsWidth,
            height: settingsHeight
        )
    }
}

extension View {
    /// Places a view at an absolute rectangle inside a top-leading ZStack.
    func place(_ rect: CGRect) -> some View {
        frame(width: rect.width, height: rect.height)
            .padding(.leading, rect.minX)
            .padding(.top, rect.minY)
    }
}
