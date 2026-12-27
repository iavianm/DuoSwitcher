import Foundation
import Testing

extension Trait where Self == ConditionTrait {
    static var needsUkrainianAndBulgarian: Self {
        .disabled(
            if: ProcessInfo.processInfo.environment["CI"] != nil,
            "GitHub runners have no Ukrainian and Bulgarian dictionaries"
        )
    }
}
