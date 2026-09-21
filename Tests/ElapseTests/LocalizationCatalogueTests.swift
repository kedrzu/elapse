import Foundation
import Testing
@testable import Elapse

/// What the shipped `Localizable.xcstrings` compiles down to, read back out of
/// the bundle.
///
/// These tests deliberately do not check a single translation. Whether `PRACA`
/// is best rendered `WORK` or `ARBEIT` is not a thing a test can hold, and
/// pinning one translation per language would only mean editing a test every
/// time a word is improved. What a test *can* hold is the shape of the
/// catalogue, and every failure mode this file guards against is silent:
///
/// * a key added to the code and translated into fourteen of the nineteen
///   languages, so five of them quietly fall back to Polish;
/// * a `%@` lost in translation, which turns a VoiceOver line into one that
///   never says the number it exists to say;
/// * two HUD labels that collide — which is not a wording problem but a
///   correctness one, because `HUDContentView.Column.label` doubles as the
///   column's identity in `HUDRenderState.interpolated`, and two columns that
///   answer to the same name cannot be told apart across a transition.
///
/// Reading the compiled `.strings` rather than the `.xcstrings` source is the
/// point: it is the artefact the running app actually looks in, so a catalogue
/// that parses but does not reach the bundle still fails here.
/// Empty only in a bundle that declares no development region at all — which
/// `shipsMoreThanOneLanguage` rejects, and every other test here then fails
/// loudly on rather than skipping past.
private let developmentLocalisation = Bundle.main.developmentLocalization ?? ""

/// Hosted tests run inside `Elapse.app`, so the main bundle is the app's.
private let localisations = Bundle.main.localizations.sorted()

/// The four that `HUDModel` hands to the pill as column identities.
private let hudLabelKeys = ["hud.label.work", "hud.label.break",
                            "hud.label.paused", "hud.label.today"]

private func strings(in localisation: String) throws -> [String: String] {
    let path = try #require(
        Bundle.main.path(forResource: "Localizable", ofType: "strings",
                         inDirectory: nil, forLocalization: localisation),
        "no compiled catalogue for \(localisation)")
    let data = try Data(contentsOf: URL(fileURLWithPath: path))
    let plist = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
    return try #require(plist as? [String: String], "\(localisation) is not a string table")
}

@Suite("Localisation catalogue")
struct LocalizationCatalogueTests {

    /// Polish is the source language, not English: `defaultValue` in the code is
    /// Polish, so a bundle that called itself English would hand a French user
    /// Polish words while insisting they were English ones.
    @Test("Polish is the source language, and it is not the only one")
    func shipsMoreThanOneLanguage() {
        #expect(developmentLocalisation == "pl")
        #expect(localisations.contains("pl"))
        #expect(localisations.count > 1)
    }

    @Test("Every language carries every key", arguments: localisations)
    func everyLanguageIsComplete(_ localisation: String) throws {
        let source = try strings(in: developmentLocalisation)
        let translated = try strings(in: localisation)

        let missing = Set(source.keys).subtracting(translated.keys).sorted()
        let unknown = Set(translated.keys).subtracting(source.keys).sorted()
        #expect(missing.isEmpty, "\(localisation) is missing \(missing)")
        #expect(unknown.isEmpty, "\(localisation) carries keys the source lacks: \(unknown)")
    }

    /// A blank translation is worse than a missing one: a missing key falls back
    /// to Polish and reads oddly, an empty string draws nothing at all.
    @Test("No language ships a blank string", arguments: localisations)
    func nothingIsBlank(_ localisation: String) throws {
        for (key, value) in try strings(in: localisation).sorted(by: { $0.key < $1.key }) {
            #expect(!value.trimmingCharacters(in: .whitespaces).isEmpty,
                    "\(localisation): \(key) is blank")
        }
    }

    @Test("Every placeholder survives translation", arguments: localisations)
    func placeholdersAreKept(_ localisation: String) throws {
        let source = try strings(in: developmentLocalisation)
        let translated = try strings(in: localisation)

        for (key, original) in source.sorted(by: { $0.key < $1.key }) {
            guard let value = translated[key] else { continue }
            #expect(value.components(separatedBy: "%@").count
                        == original.components(separatedBy: "%@").count,
                    "\(localisation): \(key) does not carry the same placeholders")
        }
    }

    /// The pill's labels are its column identities, so they have to be four
    /// different words in every language — even where the natural translation of
    /// "przerwa" and "pauza" is the same one.
    @Test("The four HUD labels stay distinct", arguments: localisations)
    func hudLabelsAreDistinct(_ localisation: String) throws {
        let table = try strings(in: localisation)
        let labels = try hudLabelKeys.map { try #require(table[$0]) }
        #expect(Set(labels).count == hudLabelKeys.count,
                "\(localisation) reuses a HUD label: \(labels)")
    }
}
