import Foundation
struct Vocabulary: Codable, Identifiable, Equatable {
    var id = UUID()
    var spoken: String
    var replacement: String
    var snippet = false
}
enum WritingStyle: String, Codable, CaseIterable, Identifiable {
    case natural, polished, verbatim
    var id: String { rawValue }
}
enum EntryStatus: String, Codable { case capturing, saved, processing, complete }
struct Dictation: Codable, Identifiable, Equatable {
    var id = UUID()
    var created = Date()
    var duration: Double = 0
    var locale: String
    var audioName: String { id.uuidString + ".wav" }
    var raw = ""
    var text = ""
    var favourite = false
    var status = EntryStatus.capturing
    var note = ""
    // Optional for backwards-compatible journal decoding.
    var recognitionEngine: String? = nil
    var title: String { text.isEmpty ? "Saved recording" : String(text.prefix(72)) }
}
struct Preferences: Codable, Equatable {
    var locale = "en-GB"
    var style = WritingStyle.natural
    var removeFillers = true
    var spokenPunctuation = true
    // An explicit Settings choice; old journals default to the original Apple route.
    var englishTinyASR: Bool? = nil
}
struct Journal: Codable, Equatable {
    var entries: [Dictation] = []
    var vocabulary: [Vocabulary] = []
    var preferences = Preferences()
    mutating func recover() {
        for i in entries.indices where entries[i].status == .capturing || entries[i].status == .processing {
            entries[i].status = .saved
            entries[i].note = "Interrupted. Retry from the saved recording."
        }
    }
}
enum Cleaner {
    static func format(_ raw: String, preferences: Preferences, vocabulary: [Vocabulary]) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard preferences.style != .verbatim else { return text }
        var protected: [(String, String)] = []
        for item in vocabulary.sorted(by: { $0.spoken.count > $1.spoken.count }) {
            let term = item.spoken.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !term.isEmpty else { continue }
            let token = "\u{E000}" + UUID().uuidString + "\u{E001}"
            text = replacePhrase(text, term, with: token)
            protected.append((token, item.replacement))
        }
        if preferences.spokenPunctuation && preferences.locale.lowercased().hasPrefix("en") {
            for (phrase, value) in [("new paragraph","\n\n"),("new line","\n"),("full stop","."),("question mark","?"),("exclamation mark","!"),("comma",","),("colon",":"),("semicolon",";")] {
                text = replacePhrase(text, phrase, with: value)
            }
        }
        if preferences.removeFillers {
            text = text.replacingOccurrences(of: "(?i)(?<![\\p{L}\\p{N}_])(?:um+|uh+|erm+|hmm+)(?![\\p{L}\\p{N}_])", with: "", options: .regularExpression)
        }
        text = text.replacingOccurrences(of: "[^\\S\\n]+", with: " ", options: .regularExpression)
            .replacingOccurrences(of: " *\\n *", with: "\n", options: .regularExpression)
            .replacingOccurrences(of: " +([,.!?:;])", with: "$1", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if preferences.style == .polished, !text.isEmpty {
            if let first = text.first { text = first.uppercased() + text.dropFirst() }
            if let last = text.last, !".!?\u{061F}".contains(last) { text += "." }
        }
        for (token, value) in protected { text = text.replacingOccurrences(of: token, with: value) }
        return text
    }
    private static func replacePhrase(_ text: String, _ phrase: String, with replacement: String) -> String {
        let pattern = "(?<![\\p{L}\\p{N}_])" + NSRegularExpression.escapedPattern(for: phrase) + "(?![\\p{L}\\p{N}_])"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return text }
        return regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: NSRegularExpression.escapedTemplate(for: replacement))
    }
}

// Apple documents these local model/initialization failures. Do not retry
// cancellation, denied permission, or arbitrary errors using another engine.
enum SpeechFailure {
    static func canTryModernOfflineEngine(domain: String, code: Int) -> Bool {
        domain == "kLSRErrorDomain" && [102,201,300].contains(code)
    }
}
