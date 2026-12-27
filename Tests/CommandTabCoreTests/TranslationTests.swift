import Foundation
import Testing

/// Checks the files in Resources/Localization against each other and against the source code.
@Suite struct TranslationTests {
    private static let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    private static let folder = root.appending(path: "Resources/Localization")

    static let languages: [String] = ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [])
        .filter { $0.hasSuffix(".lproj") }.map { String($0.dropLast(6)) }.sorted()

    private func strings(_ language: String) throws -> [String: String] {
        let data = try Data(contentsOf: Self.folder.appending(path: "\(language).lproj/Localizable.strings"))
        return try PropertyListDecoder().decode([String: String].self, from: data)
    }

    /// Every text the app asks for: L("…").
    private func keysInCode() throws -> Set<String> {
        let sources = Self.root.appending(path: "Sources/CommandTab")
        let call = /\bL\("((?:[^"\\]|\\.)*)"\)/
        return try FileManager.default.contentsOfDirectory(atPath: sources.path).reduce(into: []) { keys, file in
            let code = try String(contentsOf: sources.appending(path: file), encoding: .utf8)
            for match in code.matches(of: call) { keys.insert(String(match.1)) }
        }
    }

    @Test func englishHasExactlyTheTextsInTheCode() throws {
        let english = try strings("en")
        #expect(try keysInCode() == Set(english.keys))
        #expect(english.allSatisfy { $0 == $1 })
    }

    @Test(arguments: languages) func everyTextIsTranslated(_ language: String) throws {
        let translated = try strings(language)
        #expect(Set(translated.keys) == Set(try strings("en").keys))
        #expect(translated.values.allSatisfy { !$0.isEmpty })
        for (key, text) in translated {
            for part in ["⌘", "⌥", "⌃", "⇧", "CommandTab", "AltTab"] where key.contains(part) {
                #expect(text.contains(part), "\(language): \(text)")
            }
        }
    }
}
