import Foundation

enum PresetEditorSheetMode: Identifiable {
    case new
    case edit(CategoryGroupModel)

    var id: String {
        switch self {
        case .new: "new"
        case .edit(let group): group.id
        }
    }
}
