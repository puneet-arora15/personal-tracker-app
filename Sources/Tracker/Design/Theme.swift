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
    static let dim = Color.white.opacity(0.6)
    /// Corner radius of fields, buttons and tiles. Cards use 20.
    static let radius: CGFloat = 14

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

extension View {
    /// The rounded box behind every text field. It lights up while the field has the keyboard.
    func inputBox(focused: Bool = false, height: CGFloat? = 52) -> some View {
        self.padding(.horizontal, 14)
            .frame(height: height)
            .background(Theme.cardRaised, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).stroke(focused ? Theme.accent : Theme.line, lineWidth: 1))
    }
}

/// The main action on a screen: full width, lime.
struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { FilledButton(configuration: configuration, fill: Theme.accent, text: .black) }
}

/// A quieter action, beside or below a primary one.
struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { FilledButton(configuration: configuration, fill: Theme.cardRaised, text: .white) }
}

private struct FilledButton: View {
    @Environment(\.isEnabled) private var isEnabled
    let configuration: ButtonStyleConfiguration
    let fill: Color
    let text: Color

    var body: some View {
        configuration.label
            .font(.headline)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .foregroundStyle(text)
            .background(fill, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.4)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// For cards, chips and ticks that are buttons: the whole shape responds, and it dims while pressed.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.55 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// A full-width row in a Form or List. A custom row background hides iOS's own pressed highlight, so this draws one.
struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(configuration.role == .destructive ? Theme.red : Theme.accent)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
            .contentShape(Rectangle())
            .background(Color.white.opacity(configuration.isPressed ? 0.14 : 0))
    }
}

/// What an `ActionRow` says when it finishes.
enum RowResult {
    case done(String)
    case problem(String)
}

/// A button that fills its Form row, shows a spinner while it works and then says what happened.
struct ActionRow: View {
    let title: String
    var icon: String?
    var role: ButtonRole?
    /// Return nil when the result is already visible, such as a dialog opening.
    let action: @MainActor () async -> RowResult?

    @State private var working = false
    @State private var result: RowResult?
    @State private var clear: Task<Void, Never>?

    var body: some View {
        Button(role: role) {
            guard !working else { return }
            Haptics.tick()
            clear?.cancel()
            result = nil
            working = true
            Task {
                let r = await action()
                working = false
                result = r
                guard r != nil else { return }
                clear = Task {
                    try? await Task.sleep(nanoseconds: 2_500_000_000)
                    if !Task.isCancelled { result = nil }
                }
            }
        } label: {
            HStack(spacing: 10) {
                if let icon { Image(systemName: icon) }
                Text(title)
                Spacer(minLength: 8)
                status
            }
        }
        .buttonStyle(RowButtonStyle())
        .listRowInsets(EdgeInsets())
    }

    @ViewBuilder private var status: some View {
        if working {
            ProgressView()
        } else if let result {
            switch result {
            case .done(let text): Label(text, systemImage: "checkmark.circle.fill").font(.footnote.weight(.semibold)).foregroundStyle(Theme.green)
            case .problem(let text): Label(text, systemImage: "exclamationmark.triangle.fill").font(.footnote.weight(.semibold)).foregroundStyle(Theme.amber)
            }
        }
    }
}

/// Heading above a card or a group of cards.
struct SectionLabel: View {
    let text: String
    var color: Color = .primary
    var body: some View {
        Text(text)
            .font(.system(.headline, design: .rounded))
            .foregroundStyle(color)
            .textCase(nil)
            .accessibilityAddTraits(.isHeader)
    }
}

/// An emoji on a rounded tile, used wherever a block is shown.
struct EmojiTile: View {
    let emoji: String
    var size: CGFloat = 40
    var body: some View {
        Text(emoji)
            .font(.system(size: size * 0.5))
            .frame(width: size, height: size)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// A menu row with a coloured icon, like the ones in iOS Settings.
struct IconLabel: View {
    let title: String
    let icon: String
    let color: Color
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.black)
                .frame(width: 30, height: 30)
                .background(color, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityHidden(true)
            Text(title).foregroundStyle(Color.primary)
        }
        .padding(.vertical, 4)
    }
}

struct Chip: View {
    let text: String
    var color: Color = Theme.accent
    var body: some View {
        Text(text)
            .font(.system(.caption2, design: .rounded, weight: .bold))
            .padding(.horizontal, 9).padding(.vertical, 4)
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
