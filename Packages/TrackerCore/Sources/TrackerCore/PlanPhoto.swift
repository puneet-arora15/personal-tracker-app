import Foundation

/// A photo sent to the Plan chat, usually a notebook page with the day's plan.
public enum PlanPhoto {
    /// Servers that can read photos list this.
    public static let capability = "plan-photos"

    /// Sent when the user adds a photo without typing anything.
    public static let defaultMessage = "Here is my written plan. Update my schedule to match it."

    /// Large enough for small handwriting, small enough to upload quickly.
    static let maxSide = 2000.0

    /// The size to send a photo at: its longer side is at most `maxSide`, and small photos are not enlarged.
    public static func size(width: Double, height: Double) -> (width: Double, height: Double) {
        let scale = min(1, maxSide / max(width, height, 1))
        return ((width * scale).rounded(), (height * scale).rounded())
    }

    /// What to send as the message, or nil when there is nothing to send.
    public static func message(typed: String, hasPhoto: Bool) -> String? {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? (hasPhoto ? defaultMessage : nil) : text
    }
}
