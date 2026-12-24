import Foundation

/// Limits for typed numbers: reps 0–99, weight up to 99.99, weigh-in up to 999.9.
/// These truncate (not reject) so pasted text is handled too.
public enum InputRules {
    public static func digits(_ s: String, max maxLen: Int) -> String {
        String(s.filter(\.isNumber).prefix(maxLen))
    }

    /// Digits with at most one decimal point: `intDigits` before it and `decDigits` after. A comma counts as a point.
    public static func decimal(_ s: String, intDigits: Int, decDigits: Int) -> String {
        let cleaned = s.replacingOccurrences(of: ",", with: ".").filter { $0.isNumber || $0 == "." }
        let parts = cleaned.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        let head = String((parts.first ?? "").prefix(intDigits))
        guard parts.count > 1 else { return head }
        return head + "." + String(parts.dropFirst().joined().prefix(decDigits))
    }

    public static func reps(_ s: String) -> String { digits(s, max: 2) }
    public static func weight(_ s: String) -> String { decimal(s, intDigits: 2, decDigits: 2) }
    public static func distance(_ s: String) -> String { decimal(s, intDigits: 5, decDigits: 2) }
    public static func bodyWeight(_ s: String) -> String { decimal(s, intDigits: 3, decDigits: 1) }

    /// 32.0 → "32", 38.75 → "38.75".
    public static func format(_ v: Double) -> String {
        var s = String(format: "%.2f", v)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s
    }

    /// Empty or zero falls back to the plan value, like the web app.
    public static func repsValue(_ s: String, plan: Int) -> Int {
        let v = Int(s) ?? 0
        return v == 0 ? plan : v
    }
    public static func weightValue(_ s: String, plan: Double) -> Double {
        let v = Double(s) ?? 0
        return v == 0 ? plan : v
    }

    /// Weigh-in must be 0 < kg < 300; rounded to one decimal. Nil means invalid.
    public static func bodyWeightValue(_ s: String) -> Double? {
        guard let v = Double(s), v > 0, v < 300 else { return nil }
        return (v * 10).rounded() / 10
    }
}
