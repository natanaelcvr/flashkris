import Foundation
import SwiftData
import FlashkrisCore

@Model
final class CategoryGroupModel {
    @Attribute(.unique) var id: String
    var name: String
    var categoryPrefixesJSON: Data
    var updatedAt: String
    var deleted: Bool
    var synced: Bool = false

    init(
        id: String = UUID().uuidString,
        name: String,
        categoryPrefixes: [[String]],
        updatedAt: String = ISO8601.format(.now),
        deleted: Bool = false,
        synced: Bool = false
    ) {
        self.id = id
        self.name = name
        self.categoryPrefixesJSON = (try? JSONEncoder().encode(categoryPrefixes)) ?? Data("[]".utf8)
        self.updatedAt = updatedAt
        self.deleted = deleted
        self.synced = synced
    }

    var categoryPrefixes: [[String]] {
        (try? JSONDecoder().decode([[String]].self, from: categoryPrefixesJSON)) ?? []
    }

    func updatePrefixes(_ prefixes: [[String]]) {
        categoryPrefixesJSON = (try? JSONEncoder().encode(prefixes)) ?? Data("[]".utf8)
    }

    func markDirty(now: Date = .now) {
        updatedAt = ISO8601.format(now)
        synced = false
    }

    func apply(dto: CategoryGroupDTO, synced: Bool) {
        name = dto.name
        updatePrefixes(dto.categoryPrefixes)
        updatedAt = dto.updatedAt
        deleted = dto.deleted
        self.synced = synced
    }

    func toDTO() -> CategoryGroupDTO {
        CategoryGroupDTO(
            id: id,
            name: name,
            categoryPrefixes: categoryPrefixes,
            updatedAt: updatedAt,
            deleted: deleted
        )
    }
}
