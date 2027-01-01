import XCTest
@testable import MurmurCore
final class CoreTests: XCTestCase {
    func testProtectedReplacementAndLiteralDollar() {
        let values = [Vocabulary(spoken: "project cost", replacement: "$40, um", snippet: true)]
        XCTAssertEqual(Cleaner.format("um project cost new line thanks", preferences: Preferences(), vocabulary: values), "$40, um\nthanks")
    }
    func testWholeWordAndLongest() {
        let values = [Vocabulary(spoken: "cat", replacement: "dog"), Vocabulary(spoken: "cat food", replacement: "kibble")]
        XCTAssertEqual(Cleaner.format("cat food and category", preferences: Preferences(), vocabulary: values), "kibble and category")
    }
    func testVerbatim() {
        var prefs = Preferences(); prefs.style = .verbatim
        XCTAssertEqual(Cleaner.format(" um new line ", preferences:prefs, vocabulary:[]), "um new line")
    }
    func testLocaleAndFormatting() {
        var prefs = Preferences(); prefs.locale = "fr-FR"; prefs.style = .polished
        XCTAssertEqual(Cleaner.format("bonjour comma", preferences:prefs, vocabulary:[]), "Bonjour comma.")
    }
    func testOfflineFallbackOnlyForDocumentedLocalModelFailures() {
        for code in [102,201,300] { XCTAssertTrue(SpeechFailure.canTryModernOfflineEngine(domain:"kLSRErrorDomain",code:code)) }
        for code in [301,1700,1110,203] { XCTAssertFalse(SpeechFailure.canTryModernOfflineEngine(domain:"kLSRErrorDomain",code:code)) }
        XCTAssertFalse(SpeechFailure.canTryModernOfflineEngine(domain:"kAFAssistantErrorDomain",code:300))
        XCTAssertFalse(SpeechFailure.canTryModernOfflineEngine(domain:"NSPOSIXErrorDomain",code:300))
    }
    func testOldJournalDoesNotSilentlyEnableTinyASR() throws {
        let original = Journal(entries:[Dictation(locale:"en-GB",text:"Keep me",status:.complete)])
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with:JSONEncoder().encode(original)) as? [String:Any])
        var prefs = try XCTUnwrap(object["preferences"] as? [String:Any]); prefs.removeValue(forKey:"englishTinyASR");object["preferences"]=prefs
        var entries = try XCTUnwrap(object["entries"] as? [[String:Any]]);entries[0].removeValue(forKey:"recognitionEngine");object["entries"]=entries
        let old = try JSONDecoder().decode(Journal.self,from:JSONSerialization.data(withJSONObject:object))
        XCTAssertNil(old.preferences.englishTinyASR);XCTAssertNil(old.entries[0].recognitionEngine);XCTAssertEqual(old.entries[0].text,"Keep me")
        var updated = old;updated.preferences.englishTinyASR=true;updated.entries[0].recognitionEngine="TinyASR English (local)"
        XCTAssertEqual(try JSONDecoder().decode(Journal.self,from:JSONEncoder().encode(updated)),updated)
    }
    func testJournalRecoveryAndRoundTrip() throws {
        var journal = Journal(entries:[Dictation(locale:"en-GB"), Dictation(locale:"en-GB", status:.processing), Dictation(locale:"en-GB",text:"Keep me",status:.complete)])
        journal.recover()
        XCTAssertEqual(journal.entries.map(\.status), [.saved,.saved,.complete])
        XCTAssertEqual(journal.entries.last?.text, "Keep me")
        XCTAssertEqual(try JSONDecoder().decode(Journal.self, from:JSONEncoder().encode(journal)), journal)
    }
}
