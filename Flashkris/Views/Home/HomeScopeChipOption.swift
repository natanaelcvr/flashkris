import Foundation
import FlashkrisCore

struct HomeScopeChipOption: Identifiable, Hashable {
    let id: String
    let title: String
    let count: Int
    let scope: StudyScope
}
