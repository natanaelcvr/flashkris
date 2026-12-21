import Foundation
import SwiftData

@Model
final class DeckModel {
    @Attribute(.unique) var id: String
    var name: String
    var descriptionText: String
    var language: String
    var version: Int
    var updatedAt: String

    init(id: String, name: String, descriptionText: String, language: String, version: Int, updatedAt: String) {
        self.id = id
        self.name = name
        self.descriptionText = descriptionText
        self.language = language
        self.version = version
        self.updatedAt = updatedAt
    }
}
