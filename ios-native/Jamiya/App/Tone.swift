import SwiftUI

enum Tone {
    static let paper = Color(hex: 0xF6F4FB)
    static let ink = Color(hex: 0x1C1830)
    static let soft = Color(hex: 0x5D5875)
    static let line = Color(hex: 0xE3DDF1)
    static let brand = Color(hex: 0x4F35B8)
    static let deep = Color(hex: 0x31207F)
    static let tint = Color(hex: 0xECE7FD)
    static let gold = Color(hex: 0xE3AC3A)
    static let goldInk = Color(hex: 0x7A5406)
    static let goldTint = Color(hex: 0xFBEFD5)
    static let green = Color(hex: 0x12774D)
    static let greenTint = Color(hex: 0xDEF3E9)
    static let red = Color(hex: 0xB93232)
    static let redTint = Color(hex: 0xFBE8E8)
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

extension Font {
    enum Plex: String { case regular = "Regular", medium = "Medium", semibold = "SemiBold", bold = "Bold" }
    static func plex(_ weight: Plex = .regular, _ size: CGFloat) -> Font {
        .custom("IBMPlexSansArabic-\(weight.rawValue)", size: size, relativeTo: .body)
    }
}

struct MainButton: ButtonStyle {
    var plain = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.plex(.semibold, 17))
            .foregroundStyle(plain ? Tone.brand : .white)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(plain ? Tone.tint : Tone.brand, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .opacity(enabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
    }
}

struct Card<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

struct Tag: View {
    let text: String
    let ink: Color
    let fill: Color
    var body: some View {
        Text(text).font(.plex(.semibold, 13)).foregroundStyle(ink).padding(.horizontal, 10).padding(.vertical, 3).background(fill, in: Capsule())
    }
}

extension Jamiya.Status {
    var label: String {
        switch self {
        case .paid: return "دفع"
        case .partial: return "دفع جزءًا"
        case .due: return "موعده اليوم"
        case .late: return "متأخر"
        case .upcoming: return "لم يحن موعده"
        }
    }
    var ink: Color {
        switch self {
        case .paid: return Tone.green
        case .partial, .due: return Tone.goldInk
        case .late: return Tone.red
        case .upcoming: return Tone.soft
        }
    }
    var fill: Color {
        switch self {
        case .paid: return Tone.greenTint
        case .partial, .due: return Tone.goldTint
        case .late: return Tone.redTint
        case .upcoming: return Tone.paper
        }
    }
}

enum Feel {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func done() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func tick() { UISelectionFeedbackGenerator().selectionChanged() }
}
