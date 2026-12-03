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

        try checkPagePlacement(in: directory)
        print("Library selection and page placement checks passed")
    }

    @MainActor
    static func checkPagePlacement(in directory: URL) throws {
        let library = Library(folder: directory)
        let pdfData = Data([37, 80, 68, 70])
        let book = try library.importPDF(title: "PDF reorder", data: pdfData, count: 3, folderID: nil)
        let single = library.create("One page")!
        let board = library.create("Board", board: true)!
        func current(_ id: UUID) -> Notebook { library.notebooks.first { $0.id == id }! }
        let originals = current(book).pages
        let singlePage = current(single).pages[0]
        let boardPage = current(board).pages[0]
        let first = originals[0], second = originals[1], third = originals[2]
        let drawing = Data([10, 20, 30])
        try library.save(drawing, page: second)
        precondition(library.setText("Page body", book: book, page: second))
        precondition(library.setText("OCR index", book: book, page: second, recognized: true))
        precondition(library.setBookmarkTitle("Bookmark", book: book, page: second))

        let head = library.insertPage(book, relativeTo: first, after: false)!
        let middle = library.insertPage(book, relativeTo: first, after: true)!
        let tail = library.insertPage(book, relativeTo: third, after: true)!
        precondition(current(book).pages == [head, first, middle, second, third, tail])
        precondition(current(book).importedPages?[middle] == nil)
        let blank = try library.drawing(middle)
        precondition(blank == nil)
        precondition(library.insertPage(book, relativeTo: singlePage, after: true) == nil)
        precondition(library.insertPage(book, relativeTo: UUID(), after: false) == nil)
        precondition(library.insertPage(board, relativeTo: boardPage, after: true) == nil)
        precondition(library.insertPage(UUID(), relativeTo: first, after: false) == nil)

        precondition(library.movePage(book, page: second, relativeTo: head, after: false)) // upward, before
        precondition(current(book).pages == [second, head, first, middle, third, tail])
        precondition(library.movePage(book, page: first, relativeTo: tail, after: true)) // downward, after
        precondition(current(book).pages == [second, head, middle, third, tail, first])
        precondition(library.movePage(book, page: tail, relativeTo: head, after: true)) // upward, after
        precondition(current(book).pages == [second, head, tail, middle, third, first])
        precondition(library.movePage(book, page: second, relativeTo: first, after: false)) // downward, before
        precondition(current(book).pages == [head, tail, middle, third, second, first])

        let unchanged = current(book).pages
        precondition(!library.movePage(book, page: first, relativeTo: first, after: false))
        precondition(!library.movePage(book, page: tail, relativeTo: head, after: true))
        precondition(!library.movePage(book, page: head, relativeTo: tail, after: false))
        precondition(!library.movePage(book, page: first, relativeTo: singlePage, after: false))
        precondition(!library.movePage(book, page: boardPage, relativeTo: first, after: true))
        precondition(!library.movePage(book, page: first, relativeTo: UUID(), after: true))
        precondition(!library.movePage(UUID(), page: first, relativeTo: second, after: true))
        precondition(!library.movePage(board, page: boardPage, relativeTo: first, after: true))
        library.movePage(book, page: head, by: -1)
        library.movePage(book, page: first, by: 1)
        library.movePage(book, page: head, by: 0)
        precondition(current(book).pages == unchanged)
        library.movePage(book, page: third, by: 1)
        precondition(current(book).pages == [head, tail, middle, second, third, first])
        precondition(!library.deletePage(single, page: singlePage))
        precondition(current(single).pages == [singlePage])
        precondition(library.addPage(single) == 1)

        let reopened = Library(folder: directory)
        let preserved = reopened.notebooks.first { $0.id == book }!
        precondition(preserved.pages == [head, tail, middle, second, third, first])
        precondition(Set(preserved.pages) == Set(originals + [head, middle, tail]))
        precondition(preserved.importedPages == [first: 0, second: 1, third: 2])
        precondition(preserved.pageText == [second: "Page body"])
        precondition(preserved.recognizedText == [second: "OCR index"])
        precondition(preserved.bookmarks == [second] && preserved.bookmarkTitles == [second: "Bookmark"])
        let persisted = try reopened.drawing(second)
        precondition(persisted == drawing)
        let imported = try Data(contentsOf: reopened.importedPDFURL(book))
        precondition(imported == pdfData)
    }
}
