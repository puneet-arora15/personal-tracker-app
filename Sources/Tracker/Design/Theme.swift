import SwiftUI
import TrackerCore

/// The tracker's palette (dark, lime accent) and a few reusable styles.
enum Theme {
    static let bg = Color(red: 0.04, green: 0.04, blue: 0.045)
    static let card = Color(red: 0.085, green: 0.085, blue: 0.095)
    static let cardRaised = Color(red: 0.12, green: 0.12, blue: 0.135)
    static let line = Color.white.opacity(0.08)
    static let accent = Color(red: 0.91, green: 1.0, blue: 0.28)       // #E8FF47
    static let green = Color(red: 0.28, green: 1.0, blue: 0.54)        // #47FF8A
    static let blue = Color(red: 0.28, green: 0.77, blue: 1.0)         // #47C5FF
    static let amber = Color(red: 1.0, green: 0.70, blue: 0.28)        // #FFB347
    static let purple = Color(red: 0.77, green: 0.50, blue: 1.0)       // #C47FFF
    static let red = Color(red: 1.0, green: 0.28, blue: 0.28)          // #FF4747
    static let dim = Color.white.opacity(0.5)

    static func typeColor(_ type: String) -> Color {
        switch type {
        case "meal": return green
        case "water": return blue
        case "supp": return amber
        case "gym": return purple
        case "pr": return accent
        default: return accent
        }
    }
}

extension View {
    /// A rounded card on the dark background.
    func card(padding: CGFloat = 14, fill: Color = Theme.card) -> some View {
        self.padding(padding)
            .background(fill, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Theme.line, lineWidth: 1))
    }

    func screenBackground() -> some View {
        self.background(Theme.bg.ignoresSafeArea())
    }
}

/// Small caps section label.
struct SectionLabel: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .tracking(1.4)
            .foregroundStyle(Theme.dim)
    }
}

struct Chip: View {
    let text: String
    var color: Color = Theme.accent
    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .padding(.horizontal, 8).padding(.vertical, 3)
            .foregroundStyle(color)
            .background(color.opacity(0.14), in: Capsule())
    }
}

/// Circular progress with a number in the middle.
struct Ring: View {
    var fraction: Double
    var lineWidth: CGFloat = 9
    var color: Color = Theme.accent
    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.08), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(max(fraction, 0), 1))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.5), value: fraction)
        }
    }
}

/// A tick box used everywhere something can be done.
struct TickBox: View {
    var done: Bool
    var color: Color = Theme.green
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(done ? color : Color.clear)
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(done ? color : Color.white.opacity(0.25), lineWidth: 1.5))
            if done { Image(systemName: "checkmark").font(.system(size: 12, weight: .heavy)).foregroundStyle(.black) }
        }
        .frame(width: 24, height: 24)
        .animation(.spring(duration: 0.25), value: done)
    }
}

/// A toast for errors, shown at the bottom of a screen.
struct BannerOverlay: ViewModifier {
    @Environment(AppModel.self) private var model
    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if let text = model.banner {
                Label(text, systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(Theme.red.opacity(0.92), in: Capsule())
                    .foregroundStyle(.white)
                    .padding(.bottom, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.3), value: model.banner)
    }
}

extension View {
    func errorBanner() -> some View { modifier(BannerOverlay()) }
}

extension TimeOfDay {
    /// A Date today carrying this time, for DatePicker bindings.
    func asDate(on key: String, calendar: Calendar = .current) -> Date { DateKey.instant(key, minutes: minutes, calendar: calendar) }
    init(date: Date, calendar: Calendar = .current) {
        self.init(minutes: calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date))
    }
}
