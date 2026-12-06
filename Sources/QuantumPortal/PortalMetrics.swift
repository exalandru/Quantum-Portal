import SwiftUI
import QuantumUI

/// Sizes and colours the mockup (`qp-main.html`, layout B) states explicitly and `Theme` has no token for.
/// Each value is the literal of the mockup CSS rule named in its comment.
enum PortalMetrics {
    static let windowWidth: CGFloat = 1280          // .win
    static let windowHeight: CGFloat = 820
    static let listWidth: CGFloat = 300             // .bodyB
    static let rowIcon: CGFloat = 44                // .li .aicon
    static let heroIcon: CGFloat = 112              // .dhero .aicon
    static let heroHeight: CGFloat = 230            // .dhero
    static let heroName: CGFloat = 28               // .dhero .info .nm: 28px / 700
    static let heroNameTracking: CGFloat = -0.56    // letter-spacing -.02em of 28px
    static let sizeColumn: CGFloat = 72             // .mrow .sz
    static let stateColumn: CGFloat = 150           // .mrow grid
    static let gap3: CGFloat = 3                    // .li .t gap
    static let gap8: CGFloat = 8                    // .dhero .info gap, .h padding-bottom
    static let gap12: CGFloat = 12                  // .li gap / padding-x, .store padding-x
    static let rowPadY14: CGFloat = 14              // .mrow padding
    static let uappLeading: CGFloat = 4             // .uapp padding-left
    static let uappTrailing: CGFloat = 9            // .uapp padding-right
    static let cardGap10: CGFloat = 10              // .mc gap
    static let storageBig: CGFloat = 26             // .stor .big
    static let storageBigTracking: CGFloat = -0.52  // -.02em
    static let storageBarH: CGFloat = 12            // .stor .stbar
    static let storageBarRadius: CGFloat = 8
    static let storageRemainder: CGFloat = 1.15     // mockup: bar scale = used × 1.15 (free space compressed)
    static let legendSwatch: CGFloat = 10           // .legend i
    static let legendSwatchRadius: CGFloat = 3
    static let hoverInset: CGFloat = 12             // .mc .hov top/right
    static let hoverBackdropPad: CGFloat = 8        // .mc .hov padding-left
    static let sheetWidth: CGFloat = 720            // .sheet
    static let sheetMaxHeight: CGFloat = 720
    static let changelogWidth: CGFloat = 640        // D-d changelog sheet
    static let changelogBodyMaxHeight: CGFloat = 540   // 720 minus head and foot
    static let aboutTextWidth: CGFloat = 640        // D-c description max width
    static let notesMaxHeight: CGFloat = 14 * 18    // 14 lines of 13 pt text
    static let sheetIcon: CGFloat = 56              // .sh-head .aicon
    static let bannerPadX: CGFloat = 14             // .banner padding 12 14
    static let bannerPadY: CGFloat = 12
    static let checkbox: CGFloat = 18               // .cbx
    static let checkboxRadius: CGFloat = 5
    static let settingsLabel: CGFloat = 120         // label column of the Settings / Move Store sheets (no mockup)
    static let settingsBodyHeight: CGFloat = 540    // scroll area of the Settings sheet (sheet + toolbar + status bar fit 820)
    static let cardColumns = 2                      // .mcards

    static func rgb(_ v: UInt32, _ alpha: Double = 1) -> Color {
        Color(.sRGB, red: Double((v >> 16) & 0xff) / 255, green: Double((v >> 8) & 0xff) / 255,
              blue: Double(v & 0xff) / 255, opacity: alpha)
    }
    static let heroBase = rgb(0x0b0f15)             // .dhero background
    static let bannerWarnText = rgb(0xfde68a)       // .banner.warn
    static let bannerInfoText = rgb(0xcfe8ff)       // .banner.info
    static let bannerDownText = rgb(0xfecaca)       // .banner.down
    static let primaryHover = rgb(0x7cc6ff)         // .btn.primary:hover

    /// Per-app colour of the suite icons (`qp-icon-colors.html`, variant A); tints the hero glow.
    static func appColor(_ appId: String) -> Color {
        switch appId {
        case "qis": rgb(0x5eb8ff)
        case "qvu": rgb(0xa78bfa)
        case "qiu": rgb(0x2dd4bf)
        case "qfm": rgb(0xf472b6)
        case "qmc": rgb(0xfbbf24)
        case "qme": rgb(0xfb923c)
        default: Theme.accent
        }
    }
}
