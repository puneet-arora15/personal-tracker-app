import Foundation

/// Builds the message text from live speech results.
/// The recogniser sends the whole phrase again as it hears more. After a pause it may start over with only the
/// new words, so what was heard before the pause has to be kept here or it would vanish from the message.
public struct DictationText: Equatable, Sendable {
    private var kept: String
    private var phrase = ""
    private var phraseEnded = false

    /// [existing] is what was already typed; speech is added after it.
    public init(existing: String = "") {
        kept = existing.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var text: String { Self.join(kept, phrase) }

    /// [phraseEnded] is true when the recogniser says a pause closed the phrase.
    public mutating func hear(_ heard: String, phraseEnded ended: Bool = false) {
        let heard = heard.trimmingCharacters(in: .whitespacesAndNewlines)
        // An empty result carries no words, so it must not wipe the ones already heard.
        if !heard.isEmpty {
            if startsOver(heard) { kept = text }
            phrase = heard
            phraseEnded = false
        }
        if ended { phraseEnded = true }
    }

    private func startsOver(_ heard: String) -> Bool {
        let old = Self.words(phrase), new = Self.words(heard)
        guard let first = old.first else { return false }
        let differentStart = new.first != first
        if phraseEnded { return differentStart || new.count < old.count }
        // Without a pause marker only a sharp drop counts: the recogniser also rewrites words as it goes.
        return differentStart && new.count * 2 <= old.count
    }

    private static func words(_ s: String) -> [String] {
        s.lowercased().split { !$0.isLetter && !$0.isNumber && $0 != "'" && $0 != "’" }.map(String.init)
    }

    private static func join(_ a: String, _ b: String) -> String {
        a.isEmpty ? b : b.isEmpty ? a : a + " " + b
    }
}
