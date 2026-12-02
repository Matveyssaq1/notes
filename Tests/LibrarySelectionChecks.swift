import Foundation

@main
struct LibrarySelectionChecks {
    @MainActor
    static func main() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }

        let library = Library(folder: directory)
        library.createFolder("Папка", parent: nil)
        let folder = library.folders[0].id
        let first = try library.importPDF(title: "PDF", data: Data([1]), count: 1, folderID: nil)
        let second = library.create("Тетрадь")!
        let untouched = library.create("Оставить")!
        let selected: Set<UUID> = [first, second]

        precondition(!library.moveBooks(selected, to: UUID()))
        precondition(library.moveBooks(selected, to: folder))
        let reloaded = Library(folder: directory)
        precondition(Set(reloaded.notebooks.filter { $0.folderID == folder }.map(\.id)) == selected)
        precondition(reloaded.moveBooks(selected, to: nil))
        precondition(reloaded.notebooks.allSatisfy { $0.folderID == nil })
        precondition(reloaded.deleteBooks(selected))
        precondition(!FileManager.default.fileExists(atPath: reloaded.importedPDFURL(first).path))
        precondition(Library(folder: directory).notebooks.map(\.id) == [untouched])
    }
}
