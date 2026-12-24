import Foundation
import Gherkin
import PropertyLawKit

/// A law that failed, and what the check did about it.
struct BrokenLaw: Hashable {
    let name: String
    let tier: String
    /// `throws` or `warns`.
    let outcome: String

    /// One the check threw for.
    init(thrown result: CheckResult) {
        name = result.protocolLaw
        tier = LawSteps.tier(result.tier)
        outcome = "throws"
    }

    /// One the check warned of, in a message that starts `<law> failed at <tier> tier`. The tier may be written
    /// `.conventional`.
    init(warning: String) throws {
        let words = warning.split(whereSeparator: \.isWhitespace).prefix(4).map(String.init)
        guard words.count == 4, words[1] == "failed", words[2] == "at" else {
            throw StepFailure("The kit warned of something other than a law: \(warning)")
        }
        name = words[0]
        tier = words[3].trimmingCharacters(in: CharacterSet(charactersIn: ".")).capitalized
        outcome = "warns"
    }
}
