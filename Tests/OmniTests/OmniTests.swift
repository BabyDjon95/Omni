import Foundation
import Testing
@testable import Omni

@Suite("Omni core")
struct OmniTests {
    @Test("Fuzzy corrector skips identity replacements")
    func fuzzyCorrectorSkipsIdentityReplacements() {
        let legacy = [GlossaryReplacement(spoken: "пришёл", written: "пришёл")]
        #expect(FuzzyWordCorrector.apply("прием", replacements: legacy) == "прием")
    }

    @Test("Default glossary has no identity pairs")
    func defaultGlossaryHasNoIdentityPairs() {
        #expect(GlossaryStore.defaults.allSatisfy { $0.spoken != $0.written })
    }

    @Test("Default glossary applies real replacements")
    func defaultGlossaryAppliesRealReplacements() {
        let result = FuzzyWordCorrector.apply("гроб и энвидиа", replacements: GlossaryStore.defaults)
        #expect(result.contains("Грок"))
        #expect(result.contains("NVIDIA"))
    }

    @Test("Localization has English strings")
    func localizationHasEnglishStrings() {
        #expect(L10n.englishTranslation(for: "Диктовка") == "Dictation")
        #expect(L10n.englishTranslation(for: "Настройки") == "Settings")
        #expect(L10n.englishTranslation(for: "Нет такого ключа") == nil)
    }

    @Test("Model catalog is complete")
    func modelCatalogIsComplete() {
        #expect(!ModelCatalog.all.isEmpty)
        #expect(Set(ModelCatalog.all.map(\.id)).count == ModelCatalog.all.count)
        for model in ModelCatalog.all {
            #expect(!model.name.isEmpty)
            #expect(!model.description.isEmpty)
            #expect(!model.tags.isEmpty)
            #expect(!model.sha256.isEmpty)
            #expect(model.sizeBytes > 0)
        }
    }

    @Test("Clipboard image preview keeps dimensions")
    func clipboardImagePreviewKeepsDimensions() {
        let entry = ClipboardEntry(
            kind: .image,
            textPreview: "Изображение 100×200",
            date: Date(),
            pinned: false,
            data: nil)
        #expect(entry.displayPreview.contains("100×200"))
    }
}
