import SwiftUI
import UIKit

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}

/// The look of the app: graphite surfaces with the cyan-to-violet light of the icon, and a light
/// counterpart for those who prefer it.
enum Theme {
    /// A color with one value for the dark appearance and another for the light one.
    private static func pair(_ dark: UInt32, _ light: UInt32, darkAlpha: CGFloat = 1, lightAlpha: CGFloat = 1) -> Color {
        func ui(_ hex: UInt32, _ alpha: CGFloat) -> UIColor {
            UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
        }
        return Color(UIColor { $0.userInterfaceStyle == .light ? ui(light, lightAlpha) : ui(dark, darkAlpha) })
    }

    static let bg = pair(0x0D0E12, 0xF2F3F8)
    static let surface = pair(0x181A21, 0xFFFFFF)
    static let surfaceHi = pair(0x23262F, 0xE7E9F1)
    static let stroke = pair(0xFFFFFF, 0x10131C, darkAlpha: 0.09, lightAlpha: 0.1)
    static let ink = pair(0xF4F5F8, 0x12141A)
    static let inkDim = pair(0xA6ABBB, 0x4B5163)
    static let inkFaint = pair(0x80859A, 0x666C80)
    /// Text and icons on top of the accent gradient.
    static let onAccent = pair(0x0B0C10, 0xFFFFFF)
    /// A dark plate that stays dark in both appearances, for showing a white piece on.
    static let plateDark = Color(hex: 0x23262F)
    static let plateLight = Color(hex: 0xD5D8E3)

    static let cyan = pair(0x41D6F7, 0x0A8FB3)
    static let violet = pair(0x9A80FF, 0x6B4AE8)
    static let gold = pair(0xECC267, 0xA9700F)
    static let good = pair(0x4ADE9A, 0x128A55)
    static let orange = pair(0xFB9A4B, 0xC2570C)
    static let danger = pair(0xF4707B, 0xD32F45)

    static let accent = LinearGradient(colors: [cyan, violet], startPoint: .topLeading, endPoint: .bottomTrailing)

    /// Rounded system type. It follows the text size chosen in iOS, up to a limit the layouts can take.
    static func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: scaled(size), weight: weight, design: .rounded)
    }

    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: scaled(size), weight: weight, design: .monospaced)
    }

    private static func scaled(_ size: CGFloat) -> CGFloat {
        min(UIFontMetrics.default.scaledValue(for: size), size * 1.3)
    }
}

// MARK: Buttons

/// The one main action of a screen.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.font(17, .bold))
            .foregroundColor(Theme.onAccent)
            .padding(.horizontal, 24)
            .padding(.vertical, 15)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.accent))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.35)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    var fullWidth = false
    var tint: Color = Theme.ink

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.font(15, .semibold))
            .foregroundColor(tint)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(configuration.isPressed ? Theme.surfaceHi.opacity(0.6) : Theme.surfaceHi)
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
            )
            .opacity(isEnabled ? 1 : 0.4)
    }
}

/// Cards and rows that are buttons: they sink a little under the finger.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// A round button holding one symbol, used in the top bars.
struct CircleIconButton: View {
    let symbol: String
    let label: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(Theme.ink)
                .frame(width: 40, height: 40)
                .background(Circle().fill(Theme.surfaceHi).overlay(Circle().stroke(Theme.stroke, lineWidth: 1)))
                .contentShape(Circle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(label)
    }
}

// MARK: Surfaces

extension View {
    /// The standard panel every screen is built from.
    func card(padding: CGFloat = 16, radius: CGFloat = 22, highlighted: Bool = false) -> some View {
        self.padding(padding)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Theme.surface)
                    .overlay(
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .stroke(highlighted ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.stroke), lineWidth: highlighted ? 1.5 : 1)
                    )
            )
    }

    /// Keeps reading width comfortable on iPad.
    func readable(_ width: CGFloat = 640) -> some View {
        frame(maxWidth: width).frame(maxWidth: .infinity)
    }
}

/// Soft colored light behind every screen.
struct AppBackground: View {
    var body: some View {
        ZStack {
            Theme.bg
            GeometryReader { geo in
                Circle().fill(Theme.cyan.opacity(0.13)).frame(width: 420, height: 420).blur(radius: 120)
                    .position(x: 20, y: 0)
                Circle().fill(Theme.violet.opacity(0.14)).frame(width: 460, height: 460).blur(radius: 130)
                    .position(x: geo.size.width, y: geo.size.height * 0.62)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

struct SectionLabel: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text.uppercased())
            .font(Theme.font(12, .bold))
            .tracking(0.8)
            .foregroundColor(Theme.inkFaint)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// The big title of a tab.
struct TabTitle: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(Theme.font(34, .heavy)).foregroundColor(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            Text(subtitle).font(Theme.font(15)).foregroundColor(Theme.inkDim)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Top bar of the screens opened from a tab: a way back and the name of the place.
struct ScreenHeader: View {
    @ObservedObject private var loc = Loc.shared
    let title: String
    var subtitle: String? = nil
    var onBack: () -> Void

    var body: some View {
        ZStack {
            VStack(spacing: 1) {
                Text(title).font(Theme.font(17, .bold)).foregroundColor(Theme.ink).lineLimit(1).minimumScaleFactor(0.75)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle).font(Theme.font(12)).foregroundColor(Theme.inkDim).lineLimit(1).minimumScaleFactor(0.75)
                }
            }
            .padding(.horizontal, 56)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            HStack(spacing: 8) {
                CircleIconButton(symbol: "chevron.left", label: loc.t("backToMenu"), action: onBack)
                    .accessibilityIdentifier("back")
                Spacer()
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

/// A percentage drawn as a ring in the accent gradient.
struct AccuracyRing: View {
    let value: Int
    var size: CGFloat = 84
    var lineWidth: CGFloat = 8

    var body: some View {
        ZStack {
            Circle().stroke(Theme.surfaceHi, lineWidth: lineWidth)
            Circle().trim(from: 0, to: CGFloat(max(0, min(100, value))) / 100)
                .stroke(Theme.accent, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(value)%").font(.system(size: size * 0.27, weight: .heavy, design: .rounded)).foregroundColor(Theme.ink)
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(value)%")
    }
}

/// A symbol on a tinted rounded square, the icon of cards and rows.
struct IconTile: View {
    let symbol: String
    var size: CGFloat = 44

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.44, weight: .semibold))
            .foregroundStyle(Theme.accent)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous).fill(Theme.surfaceHi))
            .accessibilityHidden(true)
    }
}

// MARK: Settings

/// The colors of the squares.
enum BoardTheme: String, CaseIterable, Identifiable {
    case aurora, classic, forest, ocean, graphite

    var id: String { rawValue }
    var nameKey: String { "board" + rawValue.prefix(1).uppercased() + rawValue.dropFirst() }

    var light: Color {
        switch self {
        case .aurora: return Color(hex: 0xE6E8F4)
        case .classic: return Color(hex: 0xF0D9B5)
        case .forest: return Color(hex: 0xEEEED2)
        case .ocean: return Color(hex: 0xDDE9F1)
        case .graphite: return Color(hex: 0xCDD0D8)
        }
    }

    var dark: Color {
        switch self {
        case .aurora: return Color(hex: 0x7C83BD)
        case .classic: return Color(hex: 0xB58863)
        case .forest: return Color(hex: 0x769656)
        case .ocean: return Color(hex: 0x5F8FB4)
        case .graphite: return Color(hex: 0x666B7A)
        }
    }
}

/// Choices the player makes once and keeps: how the board looks and what the app does on a move.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()
    private let defaults = UserDefaults.standard

    @Published var boardTheme: BoardTheme { didSet { defaults.set(boardTheme.rawValue, forKey: "xadrez-board-theme") } }
    @Published var showCoordinates: Bool { didSet { defaults.set(showCoordinates, forKey: "xadrez-coordinates") } }
    @Published var hapticsOn: Bool { didSet { defaults.set(hapticsOn, forKey: "xadrez-haptics") } }
    /// Dots and rings on the squares a selected piece can go to.
    @Published var showLegalMoves: Bool { didSet { defaults.set(showLegalMoves, forKey: "xadrez-legal-moves") } }
    /// On a shared device, turn the board to whoever is to move.
    @Published var autoFlip: Bool { didSet { defaults.set(autoFlip, forKey: "xadrez-auto-flip") } }
    /// "dark", "light" or "system". Dark is the look the app was designed around.
    @Published var appearance: String { didSet { defaults.set(appearance, forKey: "xadrez-appearance") } }

    var colorScheme: ColorScheme? {
        switch appearance {
        case "light": return .light
        case "system": return nil
        default: return .dark
        }
    }

    private init() {
        boardTheme = defaults.string(forKey: "xadrez-board-theme").flatMap(BoardTheme.init(rawValue:)) ?? .aurora
        showCoordinates = defaults.object(forKey: "xadrez-coordinates") as? Bool ?? true
        hapticsOn = defaults.object(forKey: "xadrez-haptics") as? Bool ?? true
        showLegalMoves = defaults.object(forKey: "xadrez-legal-moves") as? Bool ?? true
        autoFlip = defaults.object(forKey: "xadrez-auto-flip") as? Bool ?? false
        appearance = defaults.string(forKey: "xadrez-appearance") ?? "dark"
    }
}

extension BotDifficulty {
    var nameKey: String { "level" + rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
    var descKey: String { nameKey + "Desc" }
    /// 1 to 5, for the strength bars.
    var strength: Int { (BotDifficulty.allCases.firstIndex(of: self) ?? 0) + 1 }
}
