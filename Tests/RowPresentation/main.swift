import Foundation

// Pure view decisions and real localization resources. No app, media, preferences, or
// running processes are touched. Run from the project root.
var checks = 0
func expect(_ value: Bool, _ description: String) {
    guard value else { fatalError(description) }
    checks += 1
}

let cases: [(AppStatus?, Strings, Strings, Bool)] = [
    //                     switch off          switch on             warn on removal
    (nil,                  .checkingStatus,    .checkingStatus,       true),
    (.missing,             .missing,           .missing,              false),
    (.notOpen,             .notOpen,           .notOpen,              false),
    (.restarting,          .restarting,        .restarting,           true),
    (.gaveUp,              .gaveUp,            .gaveUp,               false),
    (.pillHidden,          .restartToShow,     .runningThroughUnpill, true),
    (.pillShowing,         .openedNormally,    .restartToHide,        false)
]
for (state, off, on, warn) in cases {
    expect(RowPresentation.detail(state, enabled: false) == off, "\(String(describing: state)) / off")
    expect(RowPresentation.detail(state, enabled: true) == on, "\(String(describing: state)) / on")
    expect(RowPresentation.explainRemoval(state) == warn, "\(String(describing: state)) / removal")
}

let expected = Set(Strings.allCases.map(\.rawValue))
let languages = try FileManager.default.contentsOfDirectory(atPath: "Localization").filter { $0.hasSuffix(".lproj") }.map { String($0.dropLast(6)) }.sorted()
expect(languages.contains("en") && languages.count > 1, "no translations found")
for language in languages {
    let path = URL(fileURLWithPath: "Localization/\(language).lproj/Localizable.strings")
    let table = try PropertyListSerialization.propertyList(from: Data(contentsOf: path), format: nil) as! [String: String]
    expect(Set(table.keys) == expected, "\(language) has the wrong keys")
    guard let question = table[Strings.removeQuestion.rawValue],
          let explanation = table[Strings.removalExplanation.rawValue] else { fatalError(language) }
    let name = "Audio 100% 🎙"
    let formatted = String(format: question, name)
    expect(formatted.components(separatedBy: name).count == 2, "\(language): missing or repeated app name")
    expect(!formatted.contains("%@"), "\(language): unresolved app name")
    expect(!explanation.isEmpty && (language == "en" || explanation != Strings.removalExplanation.rawValue),
           "\(language): missing explanation")
}
print("Passed \(checks) row state, removal, and localization checks.")
