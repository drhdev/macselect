import Foundation
import MacselectModel
import Testing

@testable import MacselectUI

@Suite("Options texts")
struct OptionsTextTests {
    private func english(_ resource: LocalizedStringResource) -> String {
        FrameText.string(resource, locale: Locale(identifier: "en_US"))
    }

    @Test func modeFootersDiffer() {
        let single = english(OptionsText.modeFooter(.newImageEachRun))
        let continuous = english(OptionsText.modeFooter(.continuousSparsebundle))
        #expect(single != continuous)
        #expect(continuous.contains("only changes"))
    }

    @Test func qualityFooterDescribesEveryCombination() {
        var texts: Set<String> = []
        for compression in [Action.Compression.automatic, .on, .off] {
            for verification in [Action.Verification.full, .quick, .off] {
                let text = english(OptionsText.qualityFooter(compression: compression, verification: verification))
                #expect(!text.isEmpty)
                texts.insert(text)
            }
        }
        // Automatic adds a sentence; "on" and "off" share the plain check sentences.
        #expect(texts.count == 6)
    }

    @Test func rootDropFooterShowsTheOriginalPathBelowHome() {
        let home = URL(filePath: "/Users/enrico", directoryHint: .isDirectory)
        #expect(english(OptionsText.rootDropFooter(.originalPath, home: home)).contains("“Users/enrico/.ssh”"))
        #expect(english(OptionsText.rootDropFooter(.flat, home: home)).contains("“.ssh”"))
    }
}
