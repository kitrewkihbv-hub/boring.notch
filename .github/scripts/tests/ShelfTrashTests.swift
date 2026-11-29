import AppKit
import Foundation

// Isolated models keep this test focused on the production trash and drag logic
// without persisting or modifying any real Shelf data.
enum ShelfItemKind {
    case file(bookmark: Data)
    case text(string: String)
    case link(url: URL)
}
struct ShelfItem: Identifiable {
    let id: UUID
    let kind: ShelfItemKind
    init(_ kind: ShelfItemKind) { id = UUID(); self.kind = kind }
}
struct Bookmark {
    let data: Data
    func resolveURL() -> URL? {
        guard let path = String(data: data, encoding: .utf8), !path.isEmpty else { return nil }
        return URL(fileURLWithPath: path)
    }
}
@MainActor
final class ShelfStateViewModel {
    static let shared = ShelfStateViewModel()
    var items: [ShelfItem] = []
    func remove(_ item: ShelfItem) { items.removeAll { $0.id == item.id } }
}

@main
struct ShelfTrashTests {
    @MainActor static func main() async {
        let good = ShelfItem(.file(bookmark: Data("/tmp/island-good-test-file".utf8)))
        let failed = ShelfItem(.file(bookmark: Data("/tmp/island-failed-test-file".utf8)))
        let missing = ShelfItem(.file(bookmark: Data()))
        let text = ShelfItem(.text(string: "not a file"))
        let shelf = ShelfStateViewModel.shared
        let selection = ShelfSelectionModel.shared
        shelf.items = [good, failed, missing, text]
        selection.selectSingle(good)
        selection.toggle(failed)
        selection.toggle(missing)
        let ids: Set<UUID> = [good.id, failed.id, missing.id]
        selection.beginDrag(ids: ids)
        precondition(selection.isDragging && selection.draggedIDs == ids && !selection.droppedOnTrash)
        selection.markTrashDrop()
        precondition(selection.droppedOnTrash)
        selection.endDrag()
        precondition(!selection.isDragging && selection.draggedIDs.isEmpty && !selection.droppedOnTrash)

        var attempted: [String] = []
        let failures = await ShelfActionService.trash([good, failed, missing, text]) { url in
            attempted.append(url.lastPathComponent)
            return url.lastPathComponent.contains("good") ? (true, nil) : (false, "Denied")
        }
        precondition(attempted == ["island-good-test-file", "island-failed-test-file"])
        precondition(failures.count == 2)
        precondition(shelf.items.map(\.id) == [failed.id, missing.id, text.id], "Only confirmed successes should leave the Shelf")
        precondition(selection.selectedIDs == [failed.id, missing.id], "Failed files must remain selected")
        print("Shelf trash checks passed: drag snapshot, partial failures, missing files and non-file items.")
    }
}
