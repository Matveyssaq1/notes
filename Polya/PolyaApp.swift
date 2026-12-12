import PencilKit
import PDFKit
import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

private enum PolyaColors {
    static let accent = adaptive(light: 0x424242, dark: 0xF2F2F4)
    static let background = adaptive(light: 0xF9F9F9, dark: 0x000000)
    static let panel = adaptive(light: 0xF0F0F0, dark: 0x1C1C1E)
    static let desk = adaptive(light: 0xEBEBEB, dark: 0x111112)
    static let shelfTint = adaptive(light: 0xF5F5F5, dark: 0x000000)
    static let border = adaptive(light: 0xDBDBDB, dark: 0x39393B)

    static var shelfBackground: some View {
        LinearGradient(colors: [shelfTint, background, background],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private static func adaptive(light: Int, dark: Int) -> Color {
        Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((hex >> 16) & 255) / 255,
                           green: CGFloat((hex >> 8) & 255) / 255,
                           blue: CGFloat(hex & 255) / 255, alpha: 1)
        })
    }
}

private enum AppAppearance: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: Self { self }

    var title: String {
        switch self {
        case .system: "Как в системе"
        case .light: "Светлая"
        case .dark: "Тёмная"
        }
    }

    var symbol: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max"
        case .dark: "moon.stars"
        }
    }

    var scheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

private struct AppearanceMenu: View {
    @AppStorage("notesAppearance") private var appearance = AppAppearance.system

    var body: some View {
        Menu("Тема оформления", systemImage: appearance.symbol) {
            Picker("Тема оформления", selection: $appearance) {
                ForEach(AppAppearance.allCases) { item in
                    Label(item.title, systemImage: item.symbol).tag(item)
                }
            }
        }
    }
}

private extension CoverColor {
    var color: Color {
        switch self {
        case .blue: Color(uiColor: .systemBlue)
        case .red: Color(uiColor: .systemRed)
        case .orange: Color(uiColor: .systemOrange)
        case .green: Color(uiColor: .systemGray)
        case .purple: Color(uiColor: .systemPurple)
        case .gray: Color(uiColor: .systemGray)
        }
    }
}

private struct GlassPanel: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        if reduceTransparency {
            content.background(PolyaColors.panel, in: Capsule())
        } else if #available(iOS 26, *) {
            content.glassEffect(.regular, in: Capsule())
        } else {
            content.background(.regularMaterial, in: Capsule())
                .overlay { Capsule().strokeBorder(.quaternary).allowsHitTesting(false) }
        }
    }
}

private enum LibraryLayout: String, CaseIterable, Identifiable {
    case grid, list, finder
    var id: Self { self }
    var title: String {
        switch self {
        case .grid: "Сетка"
        case .list: "Список"
        case .finder: "Папки, как в Finder"
        }
    }
    var symbol: String {
        switch self {
        case .grid: "square.grid.2x2"
        case .list: "list.bullet"
        case .finder: "folder"
        }
    }
}

private enum LibraryFilter: String, CaseIterable, Identifiable {
    case all, notebooks, boards, pdfs, folders
    var id: Self { self }
    var title: String {
        switch self {
        case .all: "Всё"
        case .notebooks: "Тетради"
        case .boards: "Доски"
        case .pdfs: "Импортированные PDF"
        case .folders: "Папки"
        }
    }
    func accepts(_ book: Notebook) -> Bool {
        switch self {
        case .all: true
        case .notebooks: !book.board
        case .boards: book.board
        case .pdfs: book.importedPages != nil
        case .folders: false
        }
    }
}

private enum LibrarySort: String, CaseIterable, Identifiable {
    case created, name, pages
    var id: Self { self }
    var title: String {
        switch self {
        case .created: "Сначала новые"
        case .name: "По названию"
        case .pages: "По числу листов"
        }
    }
    func ordered(_ lhs: Notebook, _ rhs: Notebook) -> Bool {
        switch self {
        case .created: lhs.created > rhs.created
        case .name: lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
        case .pages: lhs.pages.count > rhs.pages.count
        }
    }
}

private enum ExportFormat: String, CaseIterable, Identifiable {
    case pdf, png, jpeg, text, notion
    var id: Self { self }
    var title: String {
        switch self {
        case .pdf: "PDF"
        case .png: "PNG"
        case .jpeg: "JPEG"
        case .text: "Текст"
        case .notion: "Notion"
        }
    }
    var detail: String {
        switch self {
        case .pdf: "Вся тетрадь, с рукописью и текстом"
        case .png: "Текущий лист, без сжатия"
        case .jpeg: "Текущий лист, меньший размер"
        case .text: "Распечатанный текст всех листов"
        case .notion: "Создать страницу с PDF в Notion"
        }
    }
    var symbol: String {
        switch self {
        case .pdf: "doc.richtext"
        case .png: "photo"
        case .jpeg: "photo.on.rectangle"
        case .text: "doc.plaintext"
        case .notion: "arrow.up.right.square"
        }
    }
    var pageOnly: Bool { self == .png || self == .jpeg }
    var contentType: UTType {
        switch self {
        case .pdf, .notion: .pdf
        case .png: .png
        case .jpeg: .jpeg
        case .text: .plainText
        }
    }
}

private enum NotesWindow {
    static let library = "notes-library"
    static let notebook = "notes-notebook"
}

@main
struct PolyaApp: App {
    @StateObject private var library = Library()
    @AppStorage("notesAppearance") private var appearance = AppAppearance.system

    var body: some Scene {
        WindowGroup(id: NotesWindow.library) {
            LibraryView(library: library)
                .tint(PolyaColors.accent)
                .preferredColorScheme(appearance.scheme)
        }
        WindowGroup(id: NotesWindow.notebook, for: UUID.self) { $notebook in
            LibraryView(library: library, initialBook: notebook)
                .tint(PolyaColors.accent)
                .preferredColorScheme(appearance.scheme)
        }
    }
}

private struct LibraryView: View {
    @ObservedObject var library: Library
    @Environment(\.colorScheme) private var colorScheme
    private var dark: Bool { colorScheme == .dark }
    @State private var path: [UUID] = []
    @State private var openBooks: [UUID] = []
    @State private var positions: [UUID: UUID] = [:]

    init(library: Library, initialBook: UUID? = nil) {
        self.library = library
        _path = State(initialValue: initialBook.map { [$0] } ?? [])
    }

    var body: some View {
        NavigationStack(path: $path) {
            Shelf(library: library, dark: dark, path: $path)
                .navigationDestination(for: UUID.self) { id in
                    if let book = library.notebooks.first(where: { $0.id == id }) {
                        let key = "notes.lastPage." + id.uuidString
                        NotebookView(library: library, book: book, dark: dark, position: Binding(
                            get: {
                                let saved = positions[id] ?? UserDefaults.standard.string(forKey: key).flatMap(UUID.init(uuidString:))
                                return saved.flatMap { book.pages.contains($0) ? $0 : nil }
                            },
                            set: { page in
                                positions[id] = page
                                UserDefaults.standard.set(page?.uuidString, forKey: key)
                            }
                        ), tabs: openBooks.compactMap { tab in library.notebooks.first { $0.id == tab } },
                        showLibrary: { _ = path.popLast() },
                        selectTab: { tab in
                            guard path.last == id, tab != id else { return }
                            path[path.count - 1] = tab
                        }, closeTab: { tab in
                            openBooks.removeAll { $0 == tab }
                            if tab == id { _ = path.popLast() }
                        })
                        .id(id)
                        .onAppear {
                            if !openBooks.contains(id) { openBooks.append(id) }
                        }
                    } else if let folder = library.folders.first(where: { $0.id == id }) {
                        Shelf(library: library, dark: dark, path: $path, folder: folder)
                    }
                }
        }
        .onOpenURL { url in
            guard url.isFileURL else { return }
            do {
                let id = try library.importPDF(from: url)
                path = [id]
            } catch {
                library.error = "Не удалось импортировать PDF: \(error.localizedDescription)"
            }
        }
        .alert("Хранилище", isPresented: Binding(
            get: { library.error != nil },
            set: { if !$0 { library.error = nil } }
        )) {
            Button("OK") { library.error = nil }
        } message: {
            Text(library.error ?? "")
        }
    }
}

private extension Library {
    func importPDF(from url: URL, folderID: UUID? = nil) throws -> UUID {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        guard let document = PDFDocument(data: data), !document.isLocked, document.pageCount > 0 else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return try importPDF(title: url.deletingPathExtension().lastPathComponent,
                             data: data, count: document.pageCount, folderID: folderID)
    }
}

private struct Shelf: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private enum Creation: String, CaseIterable, Identifiable {
        case notebook = "Тетрадь", board = "Доска", folder = "Папка"
        var id: Self { self }
        var symbol: String {
            switch self {
            case .notebook: "book.closed"
            case .board: "rectangle.dashed"
            case .folder: "folder"
            }
        }
    }

    @ObservedObject var library: Library
    let dark: Bool
    @Binding var path: [UUID]
    var folder: NoteFolder?
    @State private var isSelecting = false
    @State private var selectedBooks: Set<UUID> = []
    @State private var targetedFolder: UUID?
    @State private var confirmsBulkDelete = false
    @State private var showsCreateMenu = false
    @State private var creation: Creation?
    @State private var pendingDeletion: (id: UUID, title: String, isFolder: Bool)?
    @State private var title = ""
    @State private var search = ""
    @State private var showsSearch = false
    @FocusState private var searchFocused: Bool
    @State private var notion = false
    @State private var importing = false
    @AppStorage("libraryFavorites") private var favoritesRaw = ""
    @Environment(\.horizontalSizeClass) private var horizontalSize
    @Environment(\.supportsMultipleWindows) private var supportsMultipleWindows
    @Environment(\.openWindow) private var openWindow
    @State private var favoritesOnly = false
    @AppStorage("libraryLayout") private var layout = LibraryLayout.grid
    @AppStorage("libraryFilter") private var filter = LibraryFilter.all
    @AppStorage("librarySort") private var sort = LibrarySort.created
    @AppStorage("libraryRailVisible") private var railVisible = true

    private var favorites: Set<String> { Set(favoritesRaw.split(separator: ",").map(String.init)) }

    private var heading: String {
        if let folder { return folder.title }
        if filter != .all { return filter.title }
        return favoritesOnly ? "Избранное" : "Библиотека"
    }

    private var books: [Notebook] {
        let scope = favoritesOnly ? library.notebooks.filter { favorites.contains($0.id.uuidString) } : library.notebooks
        let matching: [Notebook]
        if !search.isEmpty {
            matching = scope.filter { $0.title.localizedCaseInsensitiveContains(search) || ($0.pageText?.values.contains { $0.localizedCaseInsensitiveContains(search) } ?? false) || ($0.recognizedText?.values.contains { $0.localizedCaseInsensitiveContains(search) } ?? false) }
        } else {
            matching = favoritesOnly ? scope : scope.filter { $0.folderID == folder?.id }
        }
        return matching.filter { filter.accepts($0) }.sorted(by: sort.ordered)
    }

    private var folders: [NoteFolder] {
        guard filter == .all || filter == .folders else { return [] }
        let scope = favoritesOnly ? library.folders.filter { favorites.contains($0.id.uuidString) } : library.folders
        if !search.isEmpty { return scope.filter { $0.title.localizedCaseInsensitiveContains(search) } }
        return (favoritesOnly ? scope : scope.filter { $0.parent == folder?.id })
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    private var showsRail: Bool { folder == nil && horizontalSize == .regular && !showsSearch }

    var body: some View {
        shelf
        .alert(creation?.rawValue ?? "", isPresented: Binding(
            get: { creation != nil }, set: { if !$0 { creation = nil } }
        ), presenting: creation) { kind in
            TextField("Название", text: $title)
            Button("Отмена", role: .cancel) {}
            Button("Создать") {
                favoritesOnly = false
                search = ""
                if kind == .folder {
                    library.createFolder(title, parent: folder?.id)
                } else if let id = library.create(title, folderID: folder?.id, board: kind == .board) {
                    path.append(id)
                }
            }.disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .alert("Удалить «\(pendingDeletion?.title ?? "")»?", isPresented: Binding(
            get: { pendingDeletion != nil },
            set: { if !$0 { pendingDeletion = nil } }
        ), presenting: pendingDeletion) { item in
            Button("Отмена", role: .cancel) {}
            Button("Удалить", role: .destructive) {
                if item.isFolder ? library.deleteFolder(item.id) : library.delete(item.id) {
                    favoritesRaw = favorites.subtracting([item.id.uuidString]).sorted().joined(separator: ",")
                }
            }
        } message: { item in
            Text(item.isFolder ? "Содержимое переместится на уровень выше." : "Страницы и аудиозаписи будут удалены без возможности восстановления.")
        }
        .alert("Удалить выбранное (\(selectedBooks.count))?", isPresented: $confirmsBulkDelete) {
            Button("Отмена", role: .cancel) {}
            Button("Удалить", role: .destructive) {
                if library.deleteBooks(selectedBooks) {
                    favoritesRaw = favorites.subtracting(selectedBooks.map(\.uuidString)).sorted().joined(separator: ",")
                    endSelection()
                }
            }
        } message: {
            Text("Страницы и аудиозаписи будут удалены без возможности восстановления.")
        }
        .onChange(of: path) { _, _ in endSelection() }
        .onChange(of: books.map(\.id)) { _, visible in selectedBooks.formIntersection(visible) }
        .sheet(isPresented: $notion) { NotionSettings() }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.pdf], allowsMultipleSelection: true) { result in
            do {
                var imported: [UUID] = []
                var failures: [String] = []
                for url in try result.get() {
                    do {
                        imported.append(try library.importPDF(from: url, folderID: folder?.id))
                    } catch { failures.append(url.lastPathComponent) }
                }
                if !failures.isEmpty {
                    library.error = "Не удалось импортировать: " + failures.joined(separator: ", ")
                }
                if let last = imported.last {
                    favoritesOnly = false
                    search = ""
                    if imported.count == 1 { path.append(last) }
                }
            } catch { library.error = "Не удалось импортировать PDF: \(error.localizedDescription)" }
        }
    }

    private var shelf: some View {
        HStack(spacing: 0) {
            if showsRail && railVisible {
                rail
                    .transition(.move(edge: .leading).combined(with: .opacity))
                Divider()
            }
            content
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.36), value: showsRail && railVisible)
        .background { PolyaColors.shelfBackground.ignoresSafeArea() }
        .navigationTitle(heading)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if isSelecting { selectionBar }
        }
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            if showsRail {
                ToolbarItem(placement: .topBarLeading) {
                    Button(railVisible ? "Скрыть панель" : "Показать панель", systemImage: "sidebar.left") {
                        railVisible.toggle()
                    }
                }
            }
            if isSelecting {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("Удалить", systemImage: "trash", role: .destructive) {
                        confirmsBulkDelete = true
                    }
                    .disabled(selectedBooks.isEmpty)
                    Button("Готово", action: endSelection)
                }
            } else {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("Выбрать", systemImage: "checkmark.circle") { isSelecting = true }
                        .disabled(books.isEmpty)
                    Menu("Фильтр и сортировка", systemImage: "line.3.horizontal.decrease.circle") {
                        Picker("Показать", selection: $filter) {
                            ForEach(LibraryFilter.allCases) { Text($0.title).tag($0) }
                        }
                        Picker("Сортировка", selection: $sort) {
                            ForEach(LibrarySort.allCases) { Text($0.title).tag($0) }
                        }
                    }
                    .labelStyle(.iconOnly)
                    Menu("Вид", systemImage: layout.symbol) {
                        Picker("Вид", selection: $layout) {
                            ForEach(LibraryLayout.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
                        }
                    }
                    .labelStyle(.iconOnly)
                    Menu("Настройки", systemImage: "ellipsis.circle") {
                        if supportsMultipleWindows {
                            Button("Новое окно", systemImage: "macwindow.badge.plus") {
                                openWindow(id: NotesWindow.library)
                            }
                        }
                        AppearanceMenu()
                        Button("Настройки Notion", systemImage: "gearshape") { notion = true }
                    }
                    .labelStyle(.iconOnly)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    createMenu
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(showsSearch ? "Закрыть поиск" : "Поиск",
                           systemImage: showsSearch ? "xmark" : "magnifyingglass") {
                        showsSearch.toggle()
                        if !showsSearch { search = "" }
                    }
                    .labelStyle(.iconOnly)
                }
            }
        }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if folder == nil && horizontalSize != .regular {
                    Picker("Раздел библиотеки", selection: $favoritesOnly) {
                        Text("Документы").tag(false)
                        Text("Избранное").tag(true)
                    }.pickerStyle(.segmented)
                }
                if showsSearch {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        TextField("Название или текст", text: $search)
                            .focused($searchFocused)
                            .submitLabel(.search)
                            .onSubmit { searchFocused = false }
                        if !search.isEmpty {
                            Button("Очистить поиск", systemImage: "xmark.circle.fill") { search = "" }
                                .labelStyle(.iconOnly)
                                .frame(width: 44, height: 44)
                        }
                    }
                    .padding(.leading, 16)
                    .padding(.trailing, 8)
                    .frame(minHeight: 48)
                    .frame(maxWidth: 320)
                    .modifier(GlassPanel())
                    .frame(maxWidth: .infinity)
                    .task { searchFocused = true }
                }
                if books.isEmpty && folders.isEmpty {
                    ContentUnavailableView(
                        search.isEmpty ? "Здесь пока пусто" : "Ничего не найдено",
                        systemImage: search.isEmpty ? "books.vertical" : "magnifyingglass",
                        description: search.isEmpty ? Text("Создай тетрадь, доску или папку.") : nil
                    )
                    .frame(maxWidth: .infinity, minHeight: 300)
                } else {
                    cards
                }
            }
            .padding(28)
            .frame(maxWidth: 1100)
            .frame(maxWidth: .infinity)
        }
    }

    private var rail: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Notes")
                .font(.system(.largeTitle, design: .serif).bold())
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
                .accessibilityAddTraits(.isHeader)
            railButton("Библиотека", symbol: "tray.full", favorites: false)
            railButton("Избранное", symbol: "star", favorites: true)
            Spacer()
        }
        .padding(16)
        .padding(.top, 12)
        .frame(width: 218, alignment: .leading)
        .background { PolyaColors.panel.opacity(0.64).ignoresSafeArea() }
    }

    private func railButton(_ title: String, symbol: String, favorites: Bool) -> some View {
        Button {
            favoritesOnly = favorites
            search = ""
        } label: {
            Label(title, systemImage: symbol)
                .font(.body.weight(favoritesOnly == favorites ? .semibold : .regular))
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .padding(.horizontal, 12)
                .foregroundStyle(favoritesOnly == favorites ? PolyaColors.accent : .primary)
                .background(favoritesOnly == favorites ? PolyaColors.accent.opacity(0.14) : .clear,
                            in: RoundedRectangle(cornerRadius: 11))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(favoritesOnly == favorites ? .isSelected : [])
    }

    private var selectionBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) {
                Text("Выбрано: \(selectedBooks.count)").fontWeight(.semibold)
                Spacer()
                selectionControls
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Выбрано: \(selectedBooks.count)").fontWeight(.semibold)
                selectionControls
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(PolyaColors.panel)
        .overlay(alignment: .top) { Divider() }
    }

    private var selectionControls: some View {
        HStack(spacing: 12) {
            Button("Выбрать все") { selectedBooks = Set(books.map(\.id)) }
                .disabled(books.isEmpty || selectedBooks.count == books.count)
            Button("Снять выбор") { selectedBooks.removeAll() }
                .disabled(selectedBooks.isEmpty)
            Spacer(minLength: 0)
            Menu("Переместить", systemImage: "folder") {
                Button("В библиотеку") { moveSelection(to: nil) }
                ForEach(library.folders) { target in
                    Button(folderPath(target)) { moveSelection(to: target.id) }
                }
            }
            .buttonStyle(.bordered)
            .disabled(selectedBooks.isEmpty)
        }
    }

    private var createMenu: some View {
        Button("Создать", systemImage: showsCreateMenu ? "xmark" : "plus") {
            showsCreateMenu.toggle()
        }
        .accessibilityValue(showsCreateMenu ? "Меню открыто" : "")
        .popover(isPresented: $showsCreateMenu) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Создать")
                    .font(.system(.title2, design: .serif).bold())
                    .accessibilityAddTraits(.isHeader)
                ForEach(Creation.allCases) { kind in
                    Button {
                        showsCreateMenu = false
                        title = ""
                        creation = kind
                    } label: {
                        Label(kind.rawValue, systemImage: kind.symbol)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(.rect)
                    }
                }
                Button {
                    showsCreateMenu = false
                    importing = true
                } label: {
                    Label("Импорт PDF", systemImage: "doc.badge.plus")
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(.rect)
                }
            }
            .buttonStyle(.plain)
            .padding(20)
            .frame(width: 260)
            .presentationCompactAdaptation(.popover)
        }
    }

    private var cards: some View {
        LazyVGrid(columns: [GridItem(layout == .grid ? .adaptive(minimum: 164) : .flexible(), spacing: 16)],
                  alignment: .leading, spacing: layout == .grid ? 18 : 4) {
            if (layout == .finder || isSelecting), let folder {
                Button { _ = path.popLast() } label: {
                    Label("Вверх", systemImage: "arrow.turn.left.up")
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .padding(.horizontal, 12)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .modifier(folderDropTarget(id: folder.id, destination: folder.parent))
                .accessibilityLabel("Вверх, в папку уровнем выше")
            }
            ForEach(folders) { item in
                shelfItem(item.title, added: item.created, symbol: "folder.fill", id: item.id, folderTarget: true) {
                    favoriteButton(item.id)
                    Button("Удалить…", systemImage: "trash", role: .destructive) {
                        pendingDeletion = (item.id, item.title, true)
                    }
                    Menu("Переместить", systemImage: "folder") {
                        Button("В библиотеку") { _ = library.moveFolder(item.id, to: nil) }
                        ForEach(library.folders.filter { $0.id != item.id }) { target in
                            Button(folderPath(target)) { _ = library.moveFolder(item.id, to: target.id) }
                        }
                    }
                }
            }
            ForEach(books) { book in
                shelfItem(book.title, added: book.created,
                          symbol: book.board ? "rectangle.dashed" : "book.closed",
                          id: book.id, book: book) {
                    if supportsMultipleWindows {
                        Button("Открыть в новом окне", systemImage: "macwindow.badge.plus") {
                            openWindow(id: NotesWindow.notebook, value: book.id)
                        }
                    }
                    Button("Выбрать несколько", systemImage: "checkmark.circle") {
                        selectedBooks = [book.id]
                        isSelecting = true
                    }
                    favoriteButton(book.id)
                    Button("Удалить…", systemImage: "trash", role: .destructive) {
                        pendingDeletion = (book.id, book.title, false)
                    }
                    Menu("Переместить", systemImage: "folder") {
                        Button("В библиотеку") { library.move(book.id, to: nil) }
                        ForEach(library.folders) { folder in
                            Button(folderPath(folder)) { library.move(book.id, to: folder.id) }
                        }
                    }
                    Menu("Цвет обложки", systemImage: "paintpalette") {
                        Button("Без цвета") { library.setCover(nil, for: book.id) }
                        ForEach(CoverColor.allCases, id: \.self) { cover in
                            Button(cover.rawValue) { library.setCover(cover, for: book.id) }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func shelfItem<Actions: View>(_ title: String, added: Date?, symbol: String,
                                          id: UUID, book: Notebook? = nil, folderTarget: Bool = false,
                                          @ViewBuilder actions: () -> Actions) -> some View {
        let menu = actions()
        let label = shelfLabel(title, added: added, symbol: symbol, id: id, book: book)
        if isSelecting, book != nil {
            let selected = selectedBooks.contains(id)
            let toggle = label.overlay(alignment: layout == .grid ? .topLeading : .trailing) {
                Button {
                    if selected { selectedBooks.remove(id) } else { selectedBooks.insert(id) }
                } label: {
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundStyle(selected ? PolyaColors.accent : .secondary)
                        .frame(width: 44, height: 44)
                        .background(PolyaColors.panel, in: .circle)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(selected ? "Снять выбор: \(title)" : "Выбрать: \(title)")
                .accessibilityAddTraits(selected ? .isSelected : [])
                .padding(4)
            }
            if selected, let book {
                toggle.draggable(selectedDragPayload) {
                    selectionStack(front: book)
                }
            } else {
                toggle
            }
        } else if isSelecting, folderTarget {
            label.modifier(folderDropTarget(id: id, destination: id))
        } else {
            NavigationLink(value: id) { label }
                .buttonStyle(.plain)
                .contextMenu { menu }
                .overlay(alignment: .bottomTrailing) {
                    Menu {
                        menu
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.subheadline.weight(.semibold))
                            .frame(width: 44, height: 44)
                            .contentShape(.rect)
                    }
                    .accessibilityLabel("Действия: \(title)")
                }
                .draggable(id.uuidString)
                .modifier(folderDropTarget(id: id, destination: id, enabled: folderTarget))
        }
    }

    @ViewBuilder
    private func shelfLabel(_ title: String, added: Date?, symbol: String, id: UUID,
                            book: Notebook?) -> some View {

        if layout != .grid {
            HStack(spacing: 14) {
                Group {
                    if book == nil {
                        FolderCover().padding(3)
                    } else {
                        Image(systemName: symbol)
                            .foregroundStyle(dark ? PolyaColors.accent : book?.coverColor?.color ?? PolyaColors.accent)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(PolyaColors.panel, in: .rect(cornerRadius: 10))
                    }
                }
                .frame(width: 44, height: 44)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline)
                    if let added { Text(added, format: .dateTime.day().month().year()).font(.subheadline).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 0)
            }
            .padding(.trailing, 48)
            .frame(minHeight: 56)
            .contentShape(.rect)
        } else {
            card(title, added: added, symbol: symbol, id: id, book: book)
        }
    }

    private func endSelection() {
        isSelecting = false
        selectedBooks.removeAll()
        targetedFolder = nil
    }

    private func moveSelection(to folder: UUID?) {
        if library.moveBooks(selectedBooks, to: folder) { endSelection() }
    }

    private var selectedDragPayload: String {
        "notes-selection:" + selectedBooks.map(\.uuidString).sorted().joined(separator: ",")
    }

    private func selectionStack(front: Notebook) -> some View {
        let back = books.filter { $0.id != front.id && selectedBooks.contains($0.id) }.prefix(2)
        return ZStack(alignment: .topTrailing) {
            ForEach(Array(back.enumerated()), id: \.element.id) { index, book in
                dragCover(book)
                    .rotationEffect(.degrees(index == 0 ? -8 : 8))
                    .offset(x: index == 0 ? -9 : 9, y: -7)
            }
            dragCover(front)
            if selectedBooks.count > 1 {
                Text(selectedBooks.count, format: .number)
                    .font(.subheadline.bold().monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .frame(minHeight: 26)
                    .background(PolyaColors.accent, in: .capsule)
                    .offset(x: 8, y: -8)
            }
        }
        .padding(16)
        .contentShape(.dragPreview, .rect(cornerRadius: 16))
    }

    private func dragCover(_ book: Notebook) -> some View {
        VStack(spacing: 8) {
            Image(systemName: book.board ? "rectangle.dashed" : "book.closed.fill")
                .font(.title2)
                .foregroundStyle(dark ? PolyaColors.accent : book.coverColor?.color ?? PolyaColors.accent)
            Text(book.title)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .frame(width: 128, height: 96)
        .background(PolyaColors.panel, in: .rect(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14).strokeBorder(PolyaColors.border)
        }
        .shadow(color: .black.opacity(0.18), radius: 5, y: 3)
    }

    private func folderDropTarget(id: UUID, destination: UUID?, enabled: Bool = true) -> some ViewModifier {
        FolderDropTarget(enabled: enabled, highlighted: targetedFolder == id) { items in
            moveItems(items, into: destination)
        } isTargeted: { hovering in
            if hovering { targetedFolder = id }
            else if targetedFolder == id { targetedFolder = nil }
        }
    }

    private func moveItems(_ items: [String], into parent: UUID?) -> Bool {
        if isSelecting {
            guard !selectedBooks.isEmpty, items == [selectedDragPayload],
                  library.moveBooks(selectedBooks, to: parent) else { return false }
            endSelection()
            return true
        }

        var moved = false
        for raw in items {
            guard let id = UUID(uuidString: raw), id != parent else { continue }
            if library.folders.contains(where: { $0.id == id }) {
                moved = library.moveFolder(id, to: parent) || moved
            } else if library.notebooks.contains(where: { $0.id == id }) {
                moved = library.moveBooks([id], to: parent) || moved
            }
        }
        return moved
    }

    private func folderPath(_ folder: NoteFolder) -> String {
        guard let parent = library.folders.first(where: { $0.id == folder.parent }) else { return folder.title }
        return folderPath(parent) + " / " + folder.title
    }

    private func favoriteButton(_ id: UUID) -> some View {
        let marked = favorites.contains(id.uuidString)
        return Button(marked ? "Убрать из избранного" : "В избранное", systemImage: marked ? "star.slash" : "star") {
            var next = favorites
            if next.remove(id.uuidString) == nil { next.insert(id.uuidString) }
            favoritesRaw = next.sorted().joined(separator: ",")
        }
    }

    private func card(_ title: String, added: Date?, symbol: String, id: UUID, book: Notebook?) -> some View {
        let tint = dark ? PolyaColors.accent : book?.coverColor?.color ?? PolyaColors.accent
        return VStack(alignment: .leading, spacing: 8) {
            Color.clear
                .aspectRatio(Paper.size.width / Paper.size.height, contentMode: .fit)
                .overlay(alignment: .bottom) {
                    if book == nil {
                        FolderCover()
                    } else {
                        ZStack {
                            PolyaColors.panel
                            if let book, !book.board, let page = book.pages.first {
                                FirstPageCover(library: library, book: book, page: page, dark: dark,
                                               visible: path.last == folder?.id, fullBleed: true)
                                    .id(dark)
                            } else {
                                Image(systemName: symbol)
                                    .font(.system(size: 36, weight: .medium))
                                    .foregroundStyle(tint)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    .accessibilityHidden(true)
                            }
                        }
                        .overlay(alignment: .leading) {
                            if let cover = book?.coverColor {
                                Rectangle().fill(dark ? Color.secondary : cover.color).frame(width: 6)
                                    .accessibilityHidden(true)
                            }
                        }
                        .clipShape(.rect(cornerRadius: 8))
                        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(PolyaColors.border).allowsHitTesting(false) }
                        .shadow(color: .black.opacity(0.09), radius: 4, y: 2)
                    }
                }
            .overlay(alignment: .topTrailing) {
                if favorites.contains(id.uuidString) {
                    Image(systemName: "star.fill")
                        .font(.caption)
                        .foregroundStyle(PolyaColors.accent)
                        .padding(8)
                        .background(PolyaColors.panel, in: .circle)
                        .padding(6)
                        .accessibilityLabel("В избранном")
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline.weight(.semibold)).lineLimit(2, reservesSpace: true)
                if let added { Text(added, format: .dateTime.day().month().year()).font(.caption).foregroundStyle(.secondary) }
            }
            .frame(maxWidth: .infinity, minHeight: 43, alignment: .leading)
            .padding(.leading, 5)
            .padding(.trailing, 36)
        }
        .contentShape(.rect)
    }
}

private struct FolderCover: View {
    var body: some View {
        Color.clear
            .aspectRatio(1.24, contentMode: .fit)
            .overlay {
                GeometryReader { proxy in
                    let width = proxy.size.width
                    let height = proxy.size.height
                    let radius = width * 0.075

                    ZStack(alignment: .topLeading) {
                        RoundedRectangle(cornerRadius: radius)
                            .fill(Color(red: 0.26, green: 0.65, blue: 0.80))
                            .frame(width: width * 0.39, height: height * 0.34)
                        RoundedRectangle(cornerRadius: radius)
                            .fill(Color(red: 0.28, green: 0.68, blue: 0.82))
                            .frame(height: height * 0.88)
                            .offset(y: height * 0.08)
                        RoundedRectangle(cornerRadius: radius * 0.7)
                            .fill(Color(red: 0.92, green: 0.98, blue: 1))
                            .frame(width: width * 0.92, height: height * 0.25)
                            .offset(x: width * 0.04, y: height * 0.13)
                        RoundedRectangle(cornerRadius: radius)
                            .fill(.linearGradient(colors: [
                                Color(red: 0.47, green: 0.81, blue: 0.91),
                                Color(red: 0.25, green: 0.65, blue: 0.80)
                            ], startPoint: .top, endPoint: .bottom))
                            .frame(height: height * 0.82)
                            .offset(y: height * 0.18)
                    }
                }
            }
            .shadow(color: .black.opacity(0.18), radius: 3, y: 2)
            .accessibilityHidden(true)
    }
}

private struct FolderDropTarget: ViewModifier {
    let enabled: Bool
    let highlighted: Bool
    let drop: ([String]) -> Bool
    let isTargeted: (Bool) -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled {
            content
                .overlay {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(PolyaColors.accent.opacity(highlighted ? 0.14 : 0))
                        .overlay {
                            RoundedRectangle(cornerRadius: 14)
                                .strokeBorder(PolyaColors.accent.opacity(highlighted ? 1 : 0), lineWidth: 2)
                        }
                        .allowsHitTesting(false)
                }
                .dropDestination(for: String.self) { items, _ in
                    drop(items)
                } isTargeted: { hovering in
                    isTargeted(hovering)
                }
        } else {
            content
        }
    }
}

private struct FirstPageCover: View {
    let library: Library
    let book: Notebook
    let page: UUID
    let dark: Bool
    let visible: Bool
    var fullBleed = false
    @State private var preview: UIImage?

    var body: some View {
        Color.clear
            .overlay {
                if let preview {
                    Image(uiImage: preview)
                        .resizable()
                        .scaledToFit()
                        .clipShape(.rect(cornerRadius: fullBleed ? 0 : 4))
                        .shadow(color: .black.opacity(fullBleed ? 0 : 0.18), radius: 4, y: 2)
                        .padding(fullBleed ? 0 : 9)
                }
            }
            .accessibilityHidden(true)
            .task(id: [visible, dark]) {
                guard visible else { return }
                let pdf = (book.importedPages?[page]).flatMap { number in
                    PDFDocument(url: library.importedPDFURL(book.id))?.page(at: number)
                }
                let drawing = (try? library.drawing(page)).flatMap { try? PKDrawing(data: $0) }
                let format = UIGraphicsImageRendererFormat()
                format.scale = 1
                format.opaque = true
                let scale: CGFloat = 0.25
                let size = CGSize(width: Paper.size.width * scale, height: Paper.size.height * scale)
                let appearance = UITraitCollection(userInterfaceStyle: dark && pdf == nil ? .dark : .light)
                preview = UIGraphicsImageRenderer(size: size, format: format).image { renderer in
                    let context = renderer.cgContext
                    context.scaleBy(x: scale, y: scale)
                    Paper.paint(context, dark: dark && pdf == nil,
                                style: pdf == nil ? book.paperStyle ?? .grid : .plain)
                    if let pdf { Paper.drawPDFPage(pdf, in: context) }
                    Paper.drawText(book.pageText?[page] ?? "", dark: dark && pdf == nil)
                    if let drawing, !drawing.strokes.isEmpty {
                        appearance.performAsCurrent {
                            drawing.image(from: Paper.bounds, scale: scale).draw(in: Paper.bounds)
                        }
                    }
                }
            }
    }
}

private struct ExportFile: FileDocument {
    static var readableContentTypes: [UTType] { [.pdf, .png, .jpeg, .plainText] }
    let data: Data
    let type: UTType

    init(data: Data, type: UTType) {
        self.data = data
        self.type = type
    }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        self.data = data
        type = .pdf
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

private struct ExportSheet: View {
    @Environment(\.dismiss) private var dismiss
    let name: String
    let pageName: String
    let board: Bool
    let pages: [UUID]
    let currentPage: UUID?
    let dark: Bool
    let preview: (UUID) -> FirstPageCover
    let render: (ExportFormat) throws -> Data
    let renderPages: ([UUID]) throws -> Data
    let notion: () -> Void
    @State private var file: ExportFile?
    @State private var fileName = ""
    @State private var error: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if !board {
                        Button("Текущий лист в PDF", systemImage: "doc") {
                            if let currentPage { savePDFPages([currentPage], filename: pageName) }
                        }
                        .disabled(currentPage == nil)
                        NavigationLink {
                            ExportPagePicker(pages: pages, dark: dark, preview: preview) { ids in
                                savePDFPages(ids, filename: "\(name) — выбранные листы")
                            }
                            .alert("Не удалось сохранить PDF", isPresented: Binding(
                                get: { error != nil },
                                set: { if !$0 { error = nil } }
                            )) {
                                Button("OK") { error = nil }
                            } message: {
                                Text(error ?? "")
                            }
                        } label: {
                            Label("Выбрать листы для PDF", systemImage: "square.grid.2x2")
                        }
                    }
                    ForEach(ExportFormat.allCases.filter { $0 != .notion }) { format in
                        Button { save(format) } label: {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(format.title)
                                    Text(format.detail).font(.caption).foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: format.symbol)
                            }
                            .frame(minHeight: 44)
                        }
                        .disabled(board && format.pageOnly)
                    }
                } header: {
                    Text("Сохранить файл")
                } footer: {
                    if board { Text("Для доски доступен экспорт в PDF и текст.") }
                }
                Section {
                    Button("Отправить в Notion", systemImage: ExportFormat.notion.symbol) {
                        dismiss()
                        notion()
                    }
                } footer: {
                    Text(ExportFormat.notion.detail)
                }
                if let error { Text(error).foregroundStyle(.red) }
            }
            .navigationTitle("Экспорт")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } }
            }
        }
        .fileExporter(isPresented: Binding(get: { file != nil }, set: { if !$0 { file = nil } }),
                      document: file, contentType: file?.type ?? .pdf, defaultFilename: fileName) { result in
            if case .failure(let failure) = result { error = failure.localizedDescription }
            file = nil
        }
    }

    private func savePDFPages(_ ids: [UUID], filename: String) {
        error = nil
        do {
            let data = try renderPages(ids)
            fileName = filename
            file = ExportFile(data: data, type: .pdf)
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func save(_ format: ExportFormat) {
        error = nil
        do {
            let data = try render(format)
            fileName = format.pageOnly ? pageName : name
            file = ExportFile(data: data, type: format.contentType)
        } catch {
            self.error = error.localizedDescription
        }
    }
}

private struct ExportPagePicker: View {
    let pages: [UUID]
    let dark: Bool
    let preview: (UUID) -> FirstPageCover
    let save: ([UUID]) -> Void
    @State private var selection: Set<UUID> = []

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 122, maximum: 180), spacing: 16)], spacing: 18) {
                ForEach(Array(pages.enumerated()), id: \.element) { index, page in
                    tile(page, number: index + 1)
                }
            }
            .padding(20)
        }
        .background(PolyaColors.desk)
        .navigationTitle("Листы для PDF")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(selection.count == pages.count ? "Снять выбор" : "Выбрать все") {
                    selection = selection.count == pages.count ? [] : Set(pages)
                }
                .disabled(pages.isEmpty)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) {
                    counter
                    Spacer(minLength: 16)
                    saveButton
                }
                VStack(spacing: 8) {
                    counter
                    saveButton
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(.bar)
        }
    }

    private var counter: some View {
        Text("Выбрано: \(selection.count) из \(pages.count)")
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(.secondary)
    }

    private var saveButton: some View {
        Button {
            save(pages.filter { selection.contains($0) })
        } label: {
            Label("Сохранить PDF", systemImage: "square.and.arrow.down")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 10)
                .frame(minHeight: 36)
        }
        .buttonStyle(.borderedProminent)
        .disabled(selection.isEmpty)
    }

    private func tile(_ page: UUID, number: Int) -> some View {
        let selected = selection.contains(page)
        return Button {
            if selected { selection.remove(page) } else { selection.insert(page) }
        } label: {
            VStack(spacing: 8) {
                preview(page)
                    .frame(height: 160)
                    .frame(maxWidth: .infinity)
                    .background(selected ? PolyaColors.accent.opacity(dark ? 0.25 : 0.12) : PolyaColors.panel,
                                in: .rect(cornerRadius: 14))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14)
                            .strokeBorder(selected ? PolyaColors.accent : Color.primary.opacity(0.08),
                                          lineWidth: selected ? 2 : 1)
                    }
                    .overlay(alignment: .topTrailing) {
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 23, weight: .semibold))
                            .foregroundStyle(selected ? PolyaColors.accent : Color.secondary,
                                             selected ? Color.white : PolyaColors.panel)
                            .background(PolyaColors.panel, in: Circle())
                            .padding(8)
                            .accessibilityHidden(true)
                    }
                Text("Лист \(number)")
                    .font(.subheadline.weight(selected ? .semibold : .regular))
                    .foregroundStyle(selected ? PolyaColors.accent : Color.primary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private enum PageBrowserMode: String, Identifiable {
    case pages, outline
    var id: Self { self }

    var title: String { self == .pages ? "Листы" : "Оглавление" }
    var symbol: String { self == .pages ? "square.grid.2x2" : "list.bullet.indent" }
    var other: Self { self == .pages ? .outline : .pages }
}

private struct PageBrowserSheet<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    @State var mode: PageBrowserMode
    @ViewBuilder let content: (PageBrowserMode) -> Content

    var body: some View {
        NavigationStack {
            ScrollView {
                content(mode)
            }
            .background(PolyaColors.background)
            .navigationTitle(mode.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(mode.other.title, systemImage: mode.other.symbol) { mode = mode.other }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } }
            }
        }
    }
}

private enum ToolbarEdge: String, CaseIterable {
    case top, bottom, leading, trailing

    var isVertical: Bool { self == .leading || self == .trailing }

    var popoverEdge: Edge {
        switch self {
        case .top: .top
        case .bottom: .bottom
        case .leading: .leading
        case .trailing: .trailing
        }
    }

    func distance(from point: CGPoint, in size: CGSize) -> CGFloat {
        switch self {
        case .top: point.y
        case .bottom: size.height - point.y
        case .leading: point.x
        case .trailing: size.width - point.x
        }
    }
}

private struct NotebookView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.supportsMultipleWindows) private var supportsMultipleWindows
    @Environment(\.openWindow) private var openWindow
    @State private var drawingSource = UUID()
    @ObservedObject var library: Library
    let book: Notebook
    let dark: Bool
    @AppStorage("notionParent") private var notionParent = ""
    @Binding var position: UUID?
    let tabs: [Notebook]
    let showLibrary: () -> Void
    let selectTab: (UUID) -> Void
    let closeTab: (UUID) -> Void
    @State private var writingMode = false
    @State private var hidesWritingToolbar = false
    @AppStorage("notesWritingToolbarEdge") private var toolbarEdge = ToolbarEdge.top
    @GestureState private var toolbarDrag: CGSize?
    private static let toolbarSpace = "writing-toolbar-dock"
    private static let toolbarButtonSize: CGFloat = 42
    private static let toolbarHandleLength: CGFloat = 26
    private static let toolbarInset: CGFloat = 6
    private static let toolbarThickness: CGFloat = 48
    private static let headerHeight: CGFloat = 56
    private static let headerButtonSize: CGFloat = 44
    private static let headerTabsWidth: CGFloat = 104
    @State private var pageBrowser: PageBrowserMode?
    @State private var showsPageSidebar = false
    @GestureState private var pageReordering = false
    @State private var pageDropTarget: UUID?
    @State private var pageDropAfter = false
    @State private var pageThumbnailFrames: [UUID: CGRect] = [:]
    private static let pageRailSpace = "page-sidebar-reorder"
    @State private var bookmarkToName: UUID?
    @State private var bookmarkName = ""
    @State private var pageJump: NotebookScrollRequest?
    @State private var textPage: UUID?
    @State private var textDraft = ""
    @State private var recognizing = false
    @State private var focusMode = false
    @State private var pageToDelete: UUID?
    @State private var unsaved: [UUID: PKDrawing] = [:]
    @State private var tool = WritingTool.pen
    @AppStorage("writingFigure") private var figure = DrawingFigure.rectangle
    @AppStorage("writingEraserMode") private var eraserMode = EraserMode.strokes
    @State private var ink = Color.black
    @State private var neutralInk = true
    @State private var previousTool = WritingTool.pen
    @State private var lastInkTool = WritingTool.pen
    @State private var paletteOpen = false
    @State private var pencilPalette: UnitPoint?
    @State private var lastPencilPaletteAnchor = UnitPoint.center
    @State private var squeezeAnchor: UnitPoint?
    @State private var paletteTool: WritingTool?
    @State private var toolsOpen = false
    @State private var ruler = false
    @AppStorage("straightenLines") private var straighten = false
    @AppStorage("scratchErase") private var scratchErase = true
    @AppStorage("pinnedWritingTools") private var pinnedRaw = WritingTool.defaults.map(\.rawValue).joined(separator: ",")
    @AppStorage("writingWidths") private var writingWidths = Data()
    @State private var canvases = NSMapTable<NSUUID, WritingCanvas>(keyOptions: .strongMemory, valueOptions: .weakMemory)
    @State private var renaming = false
    @State private var name = ""
    @State private var settings = false
    @State private var exporting = false
    @State private var exportError: String?
    @State private var notionURL: URL?
    @State private var exportSheet = false
    @State private var sourcePDF: PDFDocument?
    @State private var showAudio = false
    @StateObject private var audio = LectureAudio()

    private var pinned: [WritingTool] {
        pinnedRaw.split(separator: ",").compactMap { WritingTool(rawValue: String($0)) }
    }

    private var style: PaperStyle { book.paperStyle ?? (book.board ? .dots : .grid) }
    private var editorMotion: Animation? { reduceMotion ? nil : .smooth(duration: 0.32) }
    private var pageSidebarTransition: AnyTransition {
        reduceMotion ? .identity : .opacity.combined(with: .offset(x: -12))
    }
    private var activePage: UUID? { position ?? book.pages.first }
    private var pageNumber: Int { activePage.flatMap { book.pages.firstIndex(of: $0) }.map { $0 + 1 } ?? 1 }
    private var savedWidths: [String: CGFloat] { (try? JSONDecoder().decode([String: CGFloat].self, from: writingWidths)) ?? [:] }
    private var uiInk: UIColor { neutralInk ? .black : UIColor(ink) }
    private var displayedNeutralInk: Color {
        let usesDarkPaper = dark && activePage.flatMap { book.importedPages?[$0] } == nil
        return usesDarkPaper ? .white : .black
    }

    private func toolWidth(_ item: WritingTool) -> Binding<CGFloat> {
        let isEraser = item == .eraser
        let key = isEraser ? "eraser.\(eraserMode.rawValue)" : item.rawValue
        let widths = isEraser ? eraserMode.widths : item.inkWidths
        let fallback = isEraser ? eraserMode.defaultWidth : (item == .highlighter ? 15 : 3)
        return Binding {
            guard let saved = savedWidths[key], widths.contains(saved) else { return fallback }
            return saved
        } set: { size in
            var updated = savedWidths
            updated[key] = size
            if let data = try? JSONEncoder().encode(updated) { writingWidths = data }
        }
    }

    var body: some View {
        if #available(iOS 17.5, *) {
            editorScreen
                .onPencilDoubleTap { _ in pencilAction(UIPencilInteraction.preferredTapAction) }
                .onPencilSqueeze(perform: handleSqueeze)
        } else {
            editorScreen
        }
    }

    private var editorSurface: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: Self.headerHeight)
            if !unsaved.isEmpty {
                Button("Повторить сохранение", systemImage: "exclamationmark.triangle") { _ = flush() }
                    .padding(8)
            }
            if book.board, let id = book.pages.first {
                editor(id)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                GeometryReader { geometry in
                    let sidebarVisible = showsPageSidebar && !focusMode
                    let width = geometry.size.width
                    let sidebarWidth = min(320, max(148, width * 0.275), width * 0.46)
                    HStack(spacing: 0) {
                        if sidebarVisible {
                            pageSidebar
                                .frame(width: sidebarWidth)
                                .transition(pageSidebarTransition)
                        }
                        pages
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .overlay(alignment: .bottomTrailing) {
                                positionedPageNavigation
                            }
                    }
                    .animation(editorMotion, value: sidebarVisible)
                }
            }
            if !hidesWritingToolbar && toolbarEdge == .bottom {
                Color.clear.frame(height: Self.toolbarThickness + Self.toolbarInset + 14)
            }
        }
        .overlay {
            contextualToolbar(at: lastPencilPaletteAnchor, isVisible: pencilPalette != nil)
        }
        .overlay {
            dockedWritingToolbar
        }
        .overlay(alignment: .top) {
            GeometryReader { geometry in
                editorHeader(width: geometry.size.width)
            }
            .frame(height: Self.headerHeight)
        }
        .animation(editorMotion, value: focusMode)
        .animation(editorMotion, value: writingMode)
        .animation(editorMotion, value: hidesWritingToolbar)
    }

    private var editorScreen: some View {
        editorSurface
        .onChange(of: activePage) { _, _ in pencilPalette = nil }
        .toolbar(.hidden, for: .navigationBar)
        .persistentSystemOverlays(.hidden)
        .statusBarHidden(focusMode)
        .background { PolyaColors.desk.ignoresSafeArea() }
        .ignoresSafeArea(.container, edges: focusMode ? [.top, .bottom] : .bottom)
        .alert("Переименовать", isPresented: $renaming) {
            TextField("Название", text: $name)
            Button("Отмена", role: .cancel) {}
            Button("Сохранить") { library.rename(book.id, to: name) }
        }
        .sheet(isPresented: Binding(get: { textPage != nil }, set: { if !$0 { textPage = nil } })) {
            NavigationStack {
                VStack {
                    if !Paper.textFits(textDraft) {
                        Text("Текст не помещается на листе. Сократи его или перенеси часть на следующий лист.")
                            .font(.callout).foregroundStyle(.red).padding()
                    }
                    TextEditor(text: $textDraft).font(.body).padding()
                }
                    .accessibilityLabel("Текст текущего листа")
                    .navigationTitle("Текст на листе")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Отмена") { textPage = nil } }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Сохранить") {
                                if let page = textPage, library.setText(textDraft, book: book.id, page: page) { textPage = nil }
                            }.disabled(!Paper.textFits(textDraft))
                        }
                    }
            }
        }
        .confirmationDialog("Удалить лист?", isPresented: Binding(
            get: { pageToDelete != nil }, set: { if !$0 { pageToDelete = nil } }
        ), titleVisibility: .visible) {
            Button("Удалить лист", role: .destructive) {
                guard let id = pageToDelete, let index = book.pages.firstIndex(of: id),
                      book.pages.count > 1, flush() else { return }
                let current = activePage
                let neighbor = index + 1 < book.pages.count ? book.pages[index + 1] : book.pages[index - 1]
                if library.deletePage(book.id, page: id), current == id {
                    pageJump = NotebookScrollRequest(page: neighbor, animated: false)
                }
                pageToDelete = nil
            }
        } message: { Text("Рукопись на этом листе будет удалена без возможности отмены.") }
        .alert("Название в оглавлении", isPresented: Binding(
            get: { bookmarkToName != nil }, set: { if !$0 { bookmarkToName = nil } }
        )) {
            TextField("Например, «Интегралы»", text: $bookmarkName)
            Button("Отмена", role: .cancel) {}
            Button("Сохранить") {
                if let bookmarkToName { library.setBookmarkTitle(bookmarkName, book: book.id, page: bookmarkToName) }
            }
            .disabled(bookmarkName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .sheet(item: $pageBrowser) { mode in
            PageBrowserSheet(mode: mode) { mode in pageOverview(mode) }
        }
        .sheet(isPresented: $settings) { NotionSettings() }
        .sheet(isPresented: $showAudio) { AudioSheet(audio: audio, library: library, book: book.id) }
        .task(id: book.id) {
            guard book.importedPages != nil else { return }
            sourcePDF = PDFDocument(url: library.importedPDFURL(book.id))
            if sourcePDF == nil { library.error = "Не удалось открыть исходный PDF." }
        }
        .onDisappear { audio.stop() }
        .sheet(isPresented: $exportSheet) {
            ExportSheet(name: book.title, pageName: "\(book.title), лист \(pageNumber)", board: book.board,
                        pages: book.pages, currentPage: activePage, dark: dark,
                        preview: { id in FirstPageCover(library: library, book: book, page: id, dark: dark, visible: true) },
                        render: { try exportData($0) },
                        renderPages: { ids in
                            guard flush() else { throw CocoaError(.fileWriteUnknown) }
                            return try makePDF(pages: ids)
                        }, notion: { sendToNotion() })
        }
        .alert("Экспорт", isPresented: Binding(
            get: { exportError != nil },
            set: { if !$0 { exportError = nil } }
        )) {
            Button("OK") { exportError = nil }
        } message: { Text(exportError ?? "") }
    }

    private var toggleWritingToolbar: some View {
        Button(hidesWritingToolbar ? "Показать инструменты" : "Скрыть инструменты",
               systemImage: "pencil.tip") {
            hidesWritingToolbar.toggle()
            if hidesWritingToolbar {
                paletteTool = nil
                paletteOpen = false
                toolsOpen = false
                pencilPalette = nil
            }
        }
    }

    private var dockedWritingToolbar: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let vertical = toolbarEdge.isVertical
            let thickness = Self.toolbarThickness
            let inset = Self.toolbarInset
            let headerLeading = headerLeadingWidth(at: size.width) + inset * 2
            let headerTrailing = Self.headerButtonSize * 2 + inset * 2
            let bottom = max(14, geometry.safeAreaInsets.bottom)
            let available = vertical ? size.height - Self.headerHeight - bottom
                : toolbarEdge == .top ? size.width - headerLeading - headerTrailing
                : size.width - inset * 2
            let controls = CGFloat(pinned.count + 5) * Self.toolbarButtonSize
                + CGFloat(pinned.count + 4) * 2
            let length = max(1, min(controls, available - Self.toolbarHandleLength - 8))
            let panelLength = length + Self.toolbarHandleLength + 8
            let topCenterX = (headerLeading + size.width - headerTrailing) / 2
            let dock = toolbarCenter(in: size, topCenterX: topCenterX, bottom: bottom)
            let x = toolbarPosition(dock.x + (toolbarDrag?.width ?? 0),
                                    extent: vertical ? thickness : panelLength, limit: size.width)
            let y = toolbarPosition(dock.y + (toolbarDrag?.height ?? 0),
                                    extent: vertical ? panelLength : thickness, limit: size.height)
            let snap = reduceMotion ? nil : Animation.spring(response: 0.33, dampingFraction: 0.82)
            writingToolbar(for: toolbarEdge, length: length, in: size)
                .opacity(hidesWritingToolbar ? 0 : 1)
                .offset(y: hidesWritingToolbar && !reduceMotion ? -10 : 0)
                .allowsHitTesting(!hidesWritingToolbar)
                .accessibilityHidden(hidesWritingToolbar)
                .position(x: x, y: y)
                .animation(snap, value: toolbarDrag == nil)
                .animation(snap, value: toolbarEdge)
                .animation(editorMotion, value: hidesWritingToolbar)
        }
        .coordinateSpace(name: Self.toolbarSpace)
        .animation(reduceMotion ? nil : .spring(response: 0.33, dampingFraction: 0.82), value: toolbarEdge)
    }

    private func toolbarCenter(in size: CGSize, topCenterX: CGFloat, bottom: CGFloat) -> CGPoint {
        let half = Self.toolbarThickness / 2
        let midY = (Self.headerHeight + size.height - bottom) / 2
        switch toolbarEdge {
        case .top: return CGPoint(x: topCenterX, y: Self.headerHeight / 2)
        case .bottom: return CGPoint(x: size.width / 2, y: size.height - bottom - half)
        case .leading: return CGPoint(x: Self.toolbarInset + half, y: midY)
        case .trailing: return CGPoint(x: size.width - Self.toolbarInset - half, y: midY)
        }
    }

    private func toolbarPosition(_ position: CGFloat, extent: CGFloat, limit: CGFloat) -> CGFloat {
        let half = min(extent, limit) / 2
        return min(max(position, half), limit - half)
    }

    private func toolbarHandle(vertical: Bool, in size: CGSize) -> some View {
        Capsule()
            .fill(.secondary.opacity(0.65))
            .frame(width: vertical ? 18 : 4, height: vertical ? 4 : 18)
            .frame(width: vertical ? Self.toolbarButtonSize : Self.toolbarHandleLength,
                   height: vertical ? Self.toolbarHandleLength : Self.toolbarButtonSize)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 4, coordinateSpace: .named(Self.toolbarSpace))
                    .updating($toolbarDrag) { value, offset, _ in offset = value.translation }
                    .onEnded { value in
                        if let edge = ToolbarEdge.allCases.min(by: {
                            $0.distance(from: value.location, in: size) < $1.distance(from: value.location, in: size)
                        }) {
                            toolbarEdge = edge
                        }
                    }
            )
            .accessibilityLabel("Переместить панель инструментов")
            .accessibilityAction(named: Text("Закрепить сверху")) { toolbarEdge = .top }
            .accessibilityAction(named: Text("Закрепить снизу")) { toolbarEdge = .bottom }
            .accessibilityAction(named: Text("Закрепить слева")) { toolbarEdge = .leading }
            .accessibilityAction(named: Text("Закрепить справа")) { toolbarEdge = .trailing }
    }

    private var pages: some View {
        NotebookViewport(pages: book.pages, initialPage: position, request: pageJump, didShowPage: { page in
            if position != page { position = page }
        }, didPullPastEnd: appendPage) { page in
            editor(page)
        }
    }

    private func appendPage() {
        guard flush(), let next = library.addPage(book.id),
              let updated = library.notebooks.first(where: { $0.id == book.id }) else { return }
        go(to: updated.pages[next])
    }

    private func editor(_ id: UUID) -> some View {
        StoredPage(library: library, id: id, drawingSource: drawingSource, text: book.pageText?[id] ?? "", tool: tool, figure: figure,
                   eraserMode: eraserMode, dark: dark, style: style,
                   ink: uiInk, neutralInk: neutralInk, width: toolWidth(tool).wrappedValue,
                   ruler: ruler && id == activePage, straighten: straighten, scratchErase: scratchErase,
                   board: book.board, backgroundPage: background(id), onPencilTouch: {
            pencilPalette = nil
            paletteTool = nil
            paletteOpen = false
        }, onFingerTap: {
            pencilPalette = nil
            paletteTool = nil
            paletteOpen = false
        }, didChange: { changed in
            unsaved[id] = changed
            _ = flush()
        }, registerCanvas: { view in
            canvases.setObject(view, forKey: id as NSUUID)
        })
    }

    private func showsHeaderTabs(at width: CGFloat) -> Bool {
        !focusMode && !writingMode && !tabs.isEmpty && width >= 720
    }

    private func headerLeadingWidth(at width: CGFloat) -> CGFloat {
        guard !focusMode else { return 0 }
        let icons: CGFloat = book.board ? 1 : 2
        return icons * Self.headerButtonSize + (showsHeaderTabs(at: width) ? Self.headerTabsWidth : 0)
    }

    private func editorHeader(width: CGFloat) -> some View {
        HStack(spacing: 0) {
            if !focusMode {
                HStack(spacing: 0) {
                    Button("Открыть библиотеку", systemImage: "chevron.left") {
                        if flush() { showLibrary() }
                    }
                    .labelStyle(.iconOnly)
                    .frame(width: Self.headerButtonSize, height: Self.headerButtonSize)
                    .contentShape(.rect)
                    if !book.board {
                        pageSidebarToggle
                    }
                    if showsHeaderTabs(at: width) {
                        Menu {
                            notebookTabs
                        } label: {
                            HStack(spacing: 4) {
                                Text(book.title).lineLimit(1)
                                Image(systemName: "chevron.down")
                                    .font(.caption2.weight(.semibold))
                            }
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 6)
                            .frame(width: Self.headerTabsWidth, height: Self.headerButtonSize)
                            .contentShape(.rect)
                        }
                        .accessibilityLabel("Вкладки")
                        .accessibilityValue(book.title)
                    }
                }
                .modifier(GlassPanel())
            }
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                if focusMode {
                    Button("Выйти из полноэкранного режима", systemImage: "arrow.down.right.and.arrow.up.left") {
                        focusMode = false
                    }
                    .labelStyle(.iconOnly)
                    .frame(width: Self.headerButtonSize, height: Self.headerButtonSize)
                    .contentShape(.rect)
                    .keyboardShortcut(.cancelAction)
                } else {
                    Button("Аудиозаписи", systemImage: audio.recording ? "waveform.circle.fill" : "waveform") {
                        showAudio = true
                    }
                    .labelStyle(.iconOnly)
                    .frame(width: Self.headerButtonSize, height: Self.headerButtonSize)
                    .contentShape(.rect)
                }
                Menu {
                    if focusMode {
                        toggleWritingToolbar
                    } else {
                        notebookActions(includeTabs: !writingMode && !showsHeaderTabs(at: width))
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.body.weight(.semibold))
                        .frame(width: Self.headerButtonSize, height: Self.headerButtonSize)
                        .contentShape(.rect)
                }
                .accessibilityLabel("Действия")
            }
            .modifier(GlassPanel())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, Self.toolbarInset)
        .frame(height: Self.headerHeight)
    }

    @ViewBuilder
    private var notebookTabs: some View {
        ForEach(tabs) { tab in
            Button(tab.title, systemImage: tab.id == book.id ? "checkmark" : "book.closed") {
                if flush() { selectTab(tab.id) }
            }
            .accessibilityAddTraits(tab.id == book.id ? .isSelected : [])
        }
        Divider()
        Menu("Закрыть вкладку", systemImage: "xmark") {
            ForEach(tabs) { tab in
                Button(tab.title) {
                    if flush() { closeTab(tab.id) }
                }
            }
        }
    }

    @ViewBuilder
    private func notebookActions(includeTabs: Bool) -> some View {
        if includeTabs && !tabs.isEmpty {
            Menu("Вкладки", systemImage: "rectangle.on.rectangle") { notebookTabs }
        }
        if supportsMultipleWindows {
            Button("Новое окно библиотеки", systemImage: "macwindow.badge.plus") {
                guard flush() else { return }
                openWindow(id: NotesWindow.library)
            }
        }
        AppearanceMenu()
        toggleWritingToolbar
        Button(writingMode ? "Показать вкладки" : "Скрыть вкладки", systemImage: "rectangle.on.rectangle") {
            writingMode.toggle()
        }
        Button("На весь экран", systemImage: "arrow.up.left.and.arrow.down.right") { focusMode = true }
        Button("Переименовать", systemImage: "square.and.pencil") { name = book.title; renaming = true }
        Menu("Разметка бумаги", systemImage: "square.grid.3x3") {
            ForEach(PaperStyle.allCases, id: \.self) { kind in
                Button(kind.rawValue, systemImage: style == kind ? "checkmark" : "square") {
                    library.setPaper(kind, for: book.id)
                }
            }
        }
        Button("Текст на листе", systemImage: "textformat") {
            guard let page = activePage else { return }
            textDraft = book.pageText?[page] ?? ""
            textPage = page
        }.disabled(book.board)
        Button(recognizing ? "Распознавание…" : "Распознать текст листа", systemImage: "text.viewfinder") { recognizePage() }
            .disabled(recognizing || book.board)
        Button("Экспорт…", systemImage: "square.and.arrow.up") {
            guard flush() else { return }
            exportSheet = true
        }
        Button("Отправить в Notion", systemImage: "arrow.up.right.square") { sendToNotion() }
            .disabled(exporting || !unsaved.isEmpty)
        if exporting { Text("Отправка…") }
        if let notionURL { Link("Открыть в Notion", destination: notionURL) }
        Button("Настройки Notion", systemImage: "gearshape") { settings = true }
    }

    private func writingToolbar(for edge: ToolbarEdge, length: CGFloat, in size: CGSize) -> some View {
        let vertical = edge.isVertical
        let layout = vertical ? AnyLayout(VStackLayout(spacing: 2)) : AnyLayout(HStackLayout(spacing: 2))
        let buttonSize = Self.toolbarButtonSize
        return layout {
            toolbarHandle(vertical: vertical, in: size)
            ScrollView(vertical ? .vertical : .horizontal) {
                layout {
                    ForEach(pinned, id: \.self) { item in
                        Button {
                            let alreadySelected = tool == item
                            selectTool(item)
                            if alreadySelected && (item.drawsInk || item == .eraser) {
                                paletteOpen = false
                                paletteTool = item
                            }
                        } label: {
                            toolbarToolGlyph(item, size: buttonSize)
                                .animation(editorMotion, value: isSelected(item))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(item.title)
                        .accessibilityValue(item == .eraser ? eraserMode.title : "")
                        .accessibilityHint(isSelected(item) && (item.drawsInk || item == .eraser) ? "Нажмите ещё раз, чтобы настроить инструмент" : "")
                        .accessibilityAddTraits(isSelected(item) ? .isSelected : [])
                        .popover(isPresented: Binding(
                            get: { paletteTool == item },
                            set: { if !$0 && paletteTool == item { paletteTool = nil } }
                        ), arrowEdge: edge.popoverEdge) {
                            if item == .eraser { eraserOptions } else { palette(for: item) }
                        }
                    }
                    figureTool(size: buttonSize)
                    Button {
                        paletteTool = nil
                        paletteOpen.toggle()
                    } label: {
                        Circle()
                            .fill(neutralInk ? displayedNeutralInk : ink)
                            .frame(width: 18, height: 18)
                            .padding(3)
                            .overlay(Circle().strokeBorder(.secondary, lineWidth: 1))
                            .frame(width: buttonSize, height: buttonSize)
                    }
                    .accessibilityLabel("Палитра")
                    .popover(isPresented: $paletteOpen, arrowEdge: edge.popoverEdge) { palette(for: lastInkTool) }
                    Button("Настроить инструменты", systemImage: "plus.circle") { toolsOpen = true }
                        .labelStyle(.iconOnly)
                        .frame(width: buttonSize, height: buttonSize)
                        .popover(isPresented: $toolsOpen, arrowEdge: edge.popoverEdge) { tools }
                    Button("Отменить", systemImage: "arrow.uturn.backward") {
                        if let activePage { canvases.object(forKey: activePage as NSUUID)?.undoManager?.undo() }
                    }
                    .labelStyle(.iconOnly)
                    .frame(width: buttonSize, height: buttonSize)
                    Button("Повторить", systemImage: "arrow.uturn.forward") {
                        if let activePage { canvases.object(forKey: activePage as NSUUID)?.undoManager?.redo() }
                    }
                    .labelStyle(.iconOnly)
                    .frame(width: buttonSize, height: buttonSize)
                }
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .frame(width: vertical ? buttonSize : length, height: vertical ? length : buttonSize)
        }
        .padding(3)
        .background(PolyaColors.panel, in: .rect(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(PolyaColors.border).allowsHitTesting(false) }
        .shadow(color: .black.opacity(dark ? 0.22 : 0.08), radius: 10, y: 4)
    }

    private var eraserOptions: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Ластик").font(.headline)
            Picker("Режим ластика", selection: $eraserMode) {
                ForEach(EraserMode.allCases, id: \.self) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            widthPicker("Размер, пт", widths: eraserMode.widths, selection: toolWidth(.eraser), color: .secondary)
            Button("Готово") { paletteTool = nil }
        }
        .padding(20)
        .frame(width: 290)
        .presentationCompactAdaptation(.popover)
    }

    private func palette(for item: WritingTool) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Цвет чернил").font(.headline)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(42), spacing: 7), count: 5), spacing: 7) {
                ForEach(InkTone.allCases, id: \.self) { tone in
                    Button {
                        neutralInk = tone == .neutral
                        ink = Color(uiColor: tone.uiColor)
                    } label: {
                        Circle()
                            .fill(tone == .neutral ? displayedNeutralInk : Color(uiColor: tone.uiColor))
                            .frame(width: 30, height: 30)
                            .padding(3)
                            .overlay {
                                let selected = tone == .neutral ? neutralInk : !neutralInk && ink == Color(uiColor: tone.uiColor)
                                Circle().strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 2)
                            }
                            .frame(width: 42, height: 42)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tone.rawValue)
                }
            }
            ColorPicker("Свой цвет", selection: Binding(get: { ink }, set: { ink = $0; neutralInk = false }),
                        supportsOpacity: false)
            Divider()
            let previewColor = neutralInk && item != .highlighter ? displayedNeutralInk : Color(uiColor: item.inkColor(uiInk))
            widthPicker("Толщина, пт", widths: item.inkWidths, selection: toolWidth(item), color: previewColor)
            Button("Готово") { paletteOpen = false; paletteTool = nil }
        }
        .padding(20)
        .frame(width: 290)
        .presentationCompactAdaptation(.popover)
    }

    private func widthPicker(_ title: LocalizedStringKey, widths: [CGFloat], selection: Binding<CGFloat>, color: Color) -> some View {
        let previewScale = min(1, 28 / max(1, widths.last ?? 1))
        return VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline.weight(.semibold))
            HStack(spacing: 5) {
                ForEach(widths, id: \.self) { width in
                    let selected = selection.wrappedValue == width
                    let formatted = Double(width).formatted(.number.precision(.fractionLength(0...1)))
                    Button {
                        selection.wrappedValue = width
                    } label: {
                        VStack(spacing: 4) {
                            Capsule().fill(color)
                                .frame(width: 28, height: width * previewScale)
                                .frame(height: 28)
                            Text(formatted).font(.caption.monospacedDigit())
                                .lineLimit(1).minimumScaleFactor(0.75)
                        }
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .background(selected ? PolyaColors.accent.opacity(0.18) : PolyaColors.panel,
                                    in: .rect(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(formatted) пт")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private var tools: some View {
        Form {
            Section("На панели") {
                ForEach(WritingTool.allCases.filter { $0 != .figure }, id: \.self) { item in
                    Toggle(isOn: Binding(get: { pinned.contains(item) }, set: { visible in
                        var list = pinned
                        if visible {
                            if !list.contains(item) { list.append(item) }
                        } else {
                            list.removeAll { $0 == item }
                            if item == .ruler { ruler = false }
                            if tool == item { selectTool(.pen) }
                        }
                        pinnedRaw = list.map(\.rawValue).joined(separator: ",")
                    })) { Label(item.title, systemImage: item.icon) }
                    .disabled(item == .pen)
                }
            }
            Section("Геометрия") {
                Toggle("Выпрямлять почти прямые штрихи", isOn: $straighten)
                Toggle("Стирать зачёркиванием", isOn: $scratchErase)
            }
        }
        .frame(width: 340, height: 455)
        .presentationCompactAdaptation(.popover)
    }

    private func isSelected(_ item: WritingTool) -> Bool {
        item == .ruler ? ruler : tool == item
    }

    private func selectTool(_ item: WritingTool) {
        if item == .ruler {
            ruler.toggle()
            if ruler && (!tool.drawsInk || tool == .figure) { selectTool(lastInkTool) }
        } else if item != tool {
            previousTool = tool
            tool = item
            if item.drawsInk && item != .figure { lastInkTool = item }
            if !item.drawsInk || item == .figure { ruler = false }
        }
    }

    private func contextualToolbar(at anchor: UnitPoint, isVisible: Bool) -> some View {
        GeometryReader { proxy in
            let width = min(350, max(0, proxy.size.width - 16))
            let height: CGFloat = 108
            let x = anchor.x * proxy.size.width
            let y = anchor.y * proxy.size.height
            let centerX = min(max(x, width / 2 + 8), proxy.size.width - width / 2 - 8)
            let desiredY = y > height + 22 ? y - height / 2 - 14 : y + height / 2 + 14
            let centerY = min(max(desiredY, height / 2 + 8), proxy.size.height - height / 2 - 8)
            // Only the palette itself is hit-testable; the next Pencil contact on
            // the canvas dismisses it without losing a stroke, lasso or rotation.
            VStack(spacing: 0) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 2) { contextualTools }
                    ScrollView(.horizontal) { HStack(spacing: 2) { contextualTools } }.scrollIndicators(.hidden)
                }
                Divider().padding(.horizontal, 6)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 0) { contextualSettings }
                    ScrollView(.horizontal) { HStack(spacing: 0) { contextualSettings } }.scrollIndicators(.hidden)
                }
            }
            .padding(.horizontal, 8)
            .frame(width: width, height: height)
            .background(PolyaColors.panel, in: .rect(cornerRadius: 24))
            .overlay {
                RoundedRectangle(cornerRadius: 24)
                    .strokeBorder(PolyaColors.border)
                    .allowsHitTesting(false)
            }
            .shadow(color: .black.opacity(dark ? 0.42 : 0.20), radius: 14, y: 5)
            .opacity(isVisible ? 1 : 0)
            .offset(y: isVisible || reduceMotion ? 0 : (desiredY < y ? 6 : -6))
            .animation(editorMotion, value: isVisible)
            .allowsHitTesting(isVisible)
            .accessibilityHidden(!isVisible)
            .position(x: centerX, y: centerY)
            .accessibilityAction(.escape) { pencilPalette = nil }
        }
    }

    @ViewBuilder
    private var contextualTools: some View {
        ForEach([WritingTool.pen, .pencil, .highlighter, .eraser, .lasso, .ruler], id: \.self) { item in
            Button {
                selectTool(item)
            } label: {
                toolbarToolGlyph(item)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(item.title)
            .accessibilityAddTraits(isSelected(item) ? .isSelected : [])
        }
        figureTool()
    }

    private func figureTool(size: CGFloat = 44) -> some View {
        Menu {
            ForEach(DrawingFigure.allCases, id: \.self) { item in
                Button {
                    figure = item
                    selectTool(.figure)
                    pencilPalette = nil
                } label: {
                    Label(item.title, systemImage: tool == .figure && figure == item ? "checkmark" : item.icon)
                }
            }
        } label: {
            toolbarToolGlyph(.figure, size: size)
        }
        .accessibilityLabel("Фигуры")
        .accessibilityValue(tool == .figure ? figure.title : "")
        .accessibilityHint("Выберите фигуру, затем протяните карандаш по листу")
    }

    private func toolbarToolGlyph(_ item: WritingTool, size: CGFloat = 44) -> some View {
        Image(systemName: item == .figure && isSelected(item) ? figure.icon : item.icon)
            .font(.system(size: size == 44 ? 20 : 18, weight: isSelected(item) ? .semibold : .medium))
            .frame(width: size, height: size)
            .background(isSelected(item) ? PolyaColors.accent.opacity(0.15) : .clear,
                        in: .rect(cornerRadius: 12))
            .foregroundStyle(isSelected(item) ? PolyaColors.accent : Color.primary)
    }

    @ViewBuilder
    private var contextualSettings: some View {
        ForEach([InkTone.neutral, .blue, .red], id: \.self) { tone in
            let selected = tone == .neutral ? neutralInk : !neutralInk && ink == Color(uiColor: tone.uiColor)
            Button { applyContextualInk(tone) } label: {
                Circle()
                    .fill(tone == .neutral ? displayedNeutralInk : Color(uiColor: tone.uiColor))
                    .frame(width: 18, height: 18)
                    .padding(4)
                    .overlay {
                        Circle().strokeBorder(selected ? PolyaColors.accent : .clear, lineWidth: 2)
                    }
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tone.rawValue)
            .accessibilityAddTraits(selected ? .isSelected : [])
        }
        Menu {
            ForEach(InkTone.allCases, id: \.self) { tone in
                Button(tone.rawValue) { applyContextualInk(tone) }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.system(size: 20))
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel("Другие цвета")
        Divider().frame(height: 21).padding(.horizontal, 8)
        let item = tool.drawsInk || tool == .eraser ? tool : lastInkTool
        let thickness = toolWidth(item)
        let widths = item == .eraser ? eraserMode.widths : item.inkWidths
        Menu {
            ForEach(widths, id: \.self) { width in
                Button {
                    thickness.wrappedValue = width
                } label: {
                    let value = Double(width).formatted(.number.precision(.fractionLength(0...1)))
                    if thickness.wrappedValue == width { Label("\(value) пт", systemImage: "checkmark") }
                    else { Text("\(value) пт") }
                }
            }
        } label: {
            HStack(spacing: 6) {
                Capsule().frame(width: 16, height: min(9, max(2, thickness.wrappedValue)))
                Text(Double(thickness.wrappedValue), format: .number.precision(.fractionLength(0...1)))
                    .font(.caption.monospacedDigit())
            }
            .frame(minWidth: 64, minHeight: 44)
        }
        .accessibilityLabel("Толщина")
        .accessibilityValue("\(Double(thickness.wrappedValue).formatted()) пт")
    }

    private func applyContextualInk(_ tone: InkTone) {
        if !tool.drawsInk { selectTool(lastInkTool) }
        neutralInk = tone == .neutral
        ink = Color(uiColor: tone.uiColor)
    }

    @available(iOS 17.5, *)
    private func handleSqueeze(_ phase: PencilSqueezeGesturePhase) {
        switch phase {
        case .active(let value):
            if let hover = value.hoverPose { squeezeAnchor = hover.anchor }
        case .failed:
            squeezeAnchor = nil
        case .ended(let value):
            let anchor = value.hoverPose?.anchor ?? squeezeAnchor
            squeezeAnchor = nil
            let action = UIPencilInteraction.preferredSqueezeAction
            switch action {
            case .showContextualPalette, .showColorPalette, .showInkAttributes:
                if pencilPalette != nil {
                    pencilPalette = nil
                } else if let anchor {
                    paletteOpen = false
                    paletteTool = nil
                    lastPencilPaletteAnchor = anchor
                    pencilPalette = anchor
                }
            default:
                pencilPalette = nil
                pencilAction(action)
            }
        }
    }

    @available(iOS 17.5, *)
    private func pencilAction(_ action: UIPencilPreferredAction) {
        switch action {
        case .switchEraser: selectTool(tool == .eraser ? lastInkTool : .eraser)
        case .switchPrevious: selectTool(previousTool)
        case .showColorPalette, .showContextualPalette, .showInkAttributes:
            if paletteTool != nil { paletteTool = nil }
            else { paletteOpen.toggle() }
        case .ignore, .runSystemShortcut: break
        @unknown default: break
        }
    }

    private var pageSidebarToggle: some View {
        Button {
            showsPageSidebar.toggle()
        } label: {
            Image(systemName: "sidebar.left")
                .foregroundStyle(showsPageSidebar ? PolyaColors.accent : Color.primary)
                .padding(7)
                .background(showsPageSidebar ? PolyaColors.accent.opacity(0.13) : Color.clear,
                            in: .rect(cornerRadius: 8))
                .frame(width: Self.headerButtonSize, height: Self.headerButtonSize)
                .contentShape(.rect)
        }
        .accessibilityLabel(showsPageSidebar ? "Скрыть страницы" : "Показать страницы")
        .accessibilityAddTraits(showsPageSidebar ? .isSelected : [])
    }

    private var positionedPageNavigation: some View {
        let trailing: CGFloat = !hidesWritingToolbar && toolbarEdge == .trailing ? Self.toolbarThickness : 0
        return pageNavigation
            .padding(8)
            .padding(.trailing, trailing)
            .padding(.bottom, 12)
    }

    private var pageNavigation: some View {
        pageControls.modifier(GlassPanel())
    }

    private var pageSidebar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Text("Страницы")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Button("Закрыть страницы", systemImage: "xmark") {
                    showsPageSidebar = false
                }
                .labelStyle(.iconOnly)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
                .buttonStyle(.plain)
            }
            .padding(.leading, 14)
            .padding(.trailing, 4)
            Divider()
            ScrollViewReader { scroll in
                ScrollView(.vertical) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 10), count: 2),
                              alignment: .center, spacing: 14) {
                        ForEach(Array(book.pages.enumerated()), id: \.element) { index, id in
                            pageThumbnail(id, index: index)
                                .id(id)
                        }
                    }
                    .padding(12)
                }
                .coordinateSpace(name: Self.pageRailSpace)
                .onChange(of: pageReordering) { _, isReordering in
                    if !isReordering { pageDropTarget = nil }
                }
                .onChange(of: activePage, initial: true) { _, id in
                    guard let id else { return }
                    scroll.scrollTo(id, anchor: .center)
                }
                .task {
                    // Initial scroll waits until the lazy grid has been mounted.
                    await Task.yield()
                    if let id = activePage { scroll.scrollTo(id, anchor: .center) }
                }
            }
        }
        .background(PolyaColors.panel)
        .overlay(alignment: .trailing) {
            Rectangle().fill(PolyaColors.border).frame(width: 1).allowsHitTesting(false)
        }
        .clipped()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Страницы")
    }

    private func pageThumbnail(_ id: UUID, index: Int) -> some View {
        let selected = activePage == id
        let targeted = pageDropTarget == id
        return VStack(spacing: 0) {
            Button {
                go(to: id)
            } label: {
                VStack(spacing: 5) {
                    FirstPageCover(library: library, book: book, page: id, dark: dark,
                                   visible: true, fullBleed: true)
                        .aspectRatio(Paper.size.width / Paper.size.height, contentMode: .fit)
                        .background(PolyaColors.shelfBackground)
                        .clipShape(.rect(cornerRadius: 6))
                        .overlay {
                            RoundedRectangle(cornerRadius: 6)
                                .strokeBorder(selected ? PolyaColors.accent : PolyaColors.border,
                                              lineWidth: selected ? 2 : 1)
                        }
                    Text(index + 1, format: .number)
                        .font(.caption.monospacedDigit().weight(selected ? .semibold : .regular))
                        .foregroundStyle(selected ? PolyaColors.accent : Color.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Лист \(index + 1)")
            .accessibilityIdentifier("page-thumb-\(index + 1)")
            .accessibilityAddTraits(selected ? .isSelected : [])
            .contextMenu { pageActions(id, index: index) }

            if book.pages.count > 1 {
                Image(systemName: "line.3.horizontal")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 44, minHeight: 28)
                    .contentShape(Rectangle())
                    .highPriorityGesture(pageReorderGesture(for: id))
                    .accessibilityLabel("Перетащить лист \(index + 1)")
                    .accessibilityIdentifier("page-reorder-\(index + 1)")
            }
        }
        .overlay(alignment: pageDropAfter ? .bottom : .top) {
            if targeted {
                Capsule().fill(PolyaColors.accent).frame(height: 3)
                    .padding(.horizontal, 2)
                    .offset(y: pageDropAfter ? 5 : -5)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.pageRailSpace)) } action: { frame in
            pageThumbnailFrames[id] = frame
        }
        .onDisappear { pageThumbnailFrames[id] = nil }
    }

    private func pageReorderGesture(for source: UUID) -> some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .named(Self.pageRailSpace))
            .updating($pageReordering) { _, dragging, _ in dragging = true }
            .onChanged { value in
                guard let target = pageDrop(at: value.location, excluding: source) else {
                    pageDropTarget = nil
                    return
                }
                pageDropAfter = target.after
                pageDropTarget = target.id
            }
            .onEnded { value in
                defer { pageDropTarget = nil }
                guard let target = pageDrop(at: value.location, excluding: source), flush() else { return }
                _ = library.movePage(book.id, page: source, relativeTo: target.id, after: target.after)
            }
    }

    private func pageDrop(at point: CGPoint, excluding source: UUID) -> (id: UUID, after: Bool)? {
        // Slightly extend hit areas into grid gaps, but choose the nearest card if they overlap.
        guard let hit = pageThumbnailFrames
            .filter({ $0.key != source && $0.value.insetBy(dx: -4, dy: -5).contains(point) })
            .min(by: { hypot($0.value.midX - point.x, $0.value.midY - point.y) <
                       hypot($1.value.midX - point.x, $1.value.midY - point.y) })
        else { return nil }
        return (hit.key, point.y >= hit.value.midY)
    }

    @ViewBuilder
    private func pageActions(_ id: UUID, index: Int) -> some View {
        let marked = book.bookmarks?.contains(id) == true
        Button("Добавить лист перед", systemImage: "plus") {
            guard flush(), let inserted = library.insertPage(book.id, relativeTo: id, after: false) else { return }
            go(to: inserted)
        }
        Button("Добавить лист после", systemImage: "plus") {
            guard flush(), let inserted = library.insertPage(book.id, relativeTo: id, after: true) else { return }
            go(to: inserted)
        }
        Button("Дублировать лист", systemImage: "plus.square.on.square") {
            guard flush(), let copy = library.duplicatePage(book.id, page: id) else { return }
            go(to: copy)
        }
        Button("Переместить раньше", systemImage: "arrow.up") {
            guard flush() else { return }
            library.movePage(book.id, page: id, by: -1)
        }.disabled(index == 0)
        Button("Переместить позже", systemImage: "arrow.down") {
            guard flush() else { return }
            library.movePage(book.id, page: id, by: 1)
        }.disabled(index + 1 == book.pages.count)
        Button(marked ? "Убрать закладку" : "Добавить закладку", systemImage: marked ? "bookmark.fill" : "bookmark") {
            library.toggleBookmark(book.id, page: id)
        }
        Button(marked ? "Назвать закладку…" : "Добавить в оглавление…", systemImage: "text.badge.plus") {
            bookmarkName = book.bookmarkTitles?[id] ?? ""
            bookmarkToName = id
        }
        Button("Удалить лист…", systemImage: "trash", role: .destructive) {
            pageToDelete = id
        }.disabled(book.pages.count <= 1)
    }

    private var pageControls: some View {
        Menu {
            Button("Все листы", systemImage: "square.grid.2x2") {
                if flush() { pageBrowser = .pages }
            }
            Button("Оглавление", systemImage: "list.bullet.indent") {
                if flush() { pageBrowser = .outline }
            }
            Button("Добавить лист", systemImage: "plus", action: appendPage)
            if let activePage {
                Button("Вписать лист", systemImage: "arrow.down.right.and.arrow.up.left") {
                    pageJump = NotebookScrollRequest(page: activePage, animated: false, fit: true)
                }

            }
        } label: {
            HStack(spacing: 5) {
                Text("\(pageNumber) / \(book.pages.count)")
                    .font(.subheadline.monospacedDigit().weight(.medium))
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.semibold))
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
        }
        .accessibilityLabel("Действия с листами, \(pageNumber) из \(book.pages.count)")
    }

    @ViewBuilder
    private func pageOverview(_ mode: PageBrowserMode) -> some View {
        if mode == .outline {
            outlineRows
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 128), spacing: 16)], spacing: 16) {
                ForEach(Array(book.pages.enumerated()), id: \.element) { index, id in
                    Button {
                        go(to: id)
                        pageBrowser = nil
                    } label: {
                        VStack(spacing: 6) {
                            FirstPageCover(library: library, book: book, page: id, dark: dark, visible: true)
                                .frame(height: 156)
                                .background(PolyaColors.panel, in: .rect(cornerRadius: 12))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 12)
                                        .strokeBorder(activePage == id ? PolyaColors.accent : PolyaColors.border,
                                                      lineWidth: activePage == id ? 2 : 1)
                                }
                            Label("Лист \(index + 1)", systemImage: book.bookmarks?.contains(id) == true ? "bookmark.fill" : "doc")
                                .font(.subheadline)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(activePage == id ? .isSelected : [])
                }
            }
            .padding(20)
        }
    }

    private var outlineRows: some View {
        VStack(spacing: 8) {
            if book.bookmarks?.isEmpty != false {
                ContentUnavailableView("Оглавление пусто", systemImage: "bookmark",
                                       description: Text("Открой меню листов и выбери «Добавить в оглавление»"))
            } else {
                ForEach(Array(book.pages.enumerated()), id: \.element) { index, id in
                    if book.bookmarks?.contains(id) == true {
                        Button {
                            go(to: id)
                            pageBrowser = nil
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "bookmark.fill")
                                    .foregroundStyle(PolyaColors.accent)
                                    .frame(width: 32, height: 32)
                                    .background(PolyaColors.accent.opacity(0.13), in: .rect(cornerRadius: 9))
                                    .accessibilityHidden(true)
                                Text(book.bookmarkTitles?[id] ?? "Лист \(index + 1)")
                                    .font(.body.weight(.medium))
                                    .multilineTextAlignment(.leading)
                                Spacer()
                                if book.bookmarkTitles?[id] != nil {
                                    Text("Лист \(index + 1)")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                Image(systemName: "chevron.forward")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .accessibilityHidden(true)
                            }
                            .padding(10)
                            .frame(minHeight: 52)
                            .background(PolyaColors.panel, in: .rect(cornerRadius: 13))
                            .overlay { RoundedRectangle(cornerRadius: 13).strokeBorder(PolyaColors.border).allowsHitTesting(false) }
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(activePage == id ? .isSelected : [])
                    }
                }
            }
        }
        .padding(20)
    }

    private func go(to id: UUID) {
        guard flush() else { return }
        let index = book.pages.firstIndex(of: id)
        let animate = index.map { abs($0 - (pageNumber - 1)) <= 1 } ?? false
        pageJump = NotebookScrollRequest(page: id, animated: animate)
    }

    private func flush() -> Bool {
        do {
            for (id, drawing) in unsaved {
                try library.save(drawing.dataRepresentation(), page: id, source: drawingSource)
                unsaved.removeValue(forKey: id)
            }
            return true
        } catch {
            if library.error == nil { library.error = "Не удалось сохранить лист: \(error.localizedDescription)" }
            return false
        }
    }

    private func background(_ id: UUID) -> PDFPage? {
        book.importedPages?[id].flatMap { sourcePDF?.page(at: $0) }
    }

    private func makePDF(pages: [UUID]? = nil) throws -> Data {
        let ids = pages ?? book.pages
        guard !ids.isEmpty else { throw CocoaError(.fileReadNoSuchFile) }
        let backgrounds = try ids.map { id in
            let pdf = background(id)
            if book.importedPages?[id] != nil && pdf == nil { throw CocoaError(.fileReadCorruptFile) }
            return pdf
        }
        let drawings = try ids.map { id in
            try library.drawing(id).map { try PKDrawing(data: $0) } ?? PKDrawing()
        }
        return Paper.pdf(drawings, dark: dark, board: book.board, style: style,
                         backgrounds: backgrounds, texts: ids.map { book.pageText?[$0] ?? "" })
    }

    private func recognizePage() {
        guard let page = activePage, !recognizing, flush() else { return }
        do {
            let drawing = try library.drawing(page).map { try PKDrawing(data: $0) } ?? PKDrawing()
            if book.importedPages?[page] != nil && background(page) == nil { throw CocoaError(.fileReadCorruptFile) }
            let image = UIGraphicsImageRenderer(size: Paper.size).image { renderer in
                Paper.paint(renderer.cgContext, dark: false, style: .plain)
                if let pdf = background(page) { Paper.drawPDFPage(pdf, in: renderer.cgContext) }
                UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
                    drawing.image(from: Paper.bounds, scale: 2).draw(in: Paper.bounds)
                }
            }
            guard let cgImage = image.cgImage else { return }
            recognizing = true
            Task {
                defer { recognizing = false }
                do {
                    let result = try await Paper.recognize(cgImage)
                    guard library.setText(result, book: book.id, page: page, recognized: true) else { return }
                    let existing = library.notebooks.first { $0.id == book.id }?.pageText?[page] ?? ""
                    textDraft = [existing, result].filter { !$0.isEmpty }.joined(separator: "\n\n")
                    textPage = page
                } catch { exportError = error.localizedDescription }
            }
        } catch { exportError = error.localizedDescription }
    }

    private func exportData(_ format: ExportFormat) throws -> Data {
        guard flush() else { throw CocoaError(.fileWriteUnknown) }
        switch format {
        case .pdf, .notion:
            return try makePDF()
        case .png, .jpeg:
            guard let page = activePage else { throw CocoaError(.fileReadNoSuchFile) }
            let image = try pageImage(page)
            if format == .png {
                guard let data = image.pngData() else { throw CocoaError(.fileWriteUnknown) }
                return data
            }
            guard let data = image.jpegData(compressionQuality: 0.9) else { throw CocoaError(.fileWriteUnknown) }
            return data
        case .text:
            let text = book.pages.map { book.pageText?[$0] ?? "" }.filter { !$0.isEmpty }.joined(separator: "\n\n")
            return Data(text.utf8)
        }
    }

    private func pageImage(_ id: UUID) throws -> UIImage {
        let pdf = background(id)
        if book.importedPages?[id] != nil && pdf == nil { throw CocoaError(.fileReadCorruptFile) }
        let drawing = try library.drawing(id).map { try PKDrawing(data: $0) } ?? PKDrawing()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let appearance = UITraitCollection(userInterfaceStyle: dark && pdf == nil ? .dark : .light)
        return UIGraphicsImageRenderer(size: Paper.size, format: format).image { renderer in
            let context = renderer.cgContext
            Paper.paint(context, dark: dark && pdf == nil, style: pdf == nil ? style : .plain)
            if let pdf { Paper.drawPDFPage(pdf, in: context) }
            Paper.drawText(book.pageText?[id] ?? "", dark: dark && pdf == nil)
            if !drawing.strokes.isEmpty {
                appearance.performAsCurrent {
                    drawing.image(from: Paper.bounds, scale: 2).draw(in: Paper.bounds)
                }
            }
        }
    }

    private func sendToNotion() {
        guard !exporting, flush() else { return }
        do {
            let token = try Notion.token()
            guard !token.isEmpty, Notion.pageID(notionParent) != nil else {
                settings = true
                return
            }
            let pdf = try makePDF()
            exporting = true
            notionURL = nil
            Task {
                defer { exporting = false }
                do {
                    notionURL = try await Notion.export(pdf, title: book.title, parent: notionParent, token: token)
                } catch { exportError = error.localizedDescription }
            }
        } catch { exportError = error.localizedDescription }
    }
}

private enum InkTone: String, CaseIterable {
    case neutral = "Основной", red = "Красный", orange = "Оранжевый", yellow = "Жёлтый", green = "Зелёный"
    case teal = "Бирюзовый", blue = "Синий", purple = "Фиолетовый", pink = "Розовый", gray = "Серый"

    var uiColor: UIColor {
        switch self {
        case .neutral: .black
        case .red: .systemRed
        case .blue: .systemBlue
        case .green: .systemGreen
        case .orange: .systemOrange
        case .yellow: .systemYellow
        case .teal: .systemTeal
        case .purple: .systemPurple
        case .pink: .systemPink
        case .gray: .systemGray
        }
    }
}

private struct StoredPage: View {
    let library: Library
    let id: UUID
    let drawingSource: UUID
    var text = ""
    let tool: WritingTool
    let figure: DrawingFigure
    let eraserMode: EraserMode
    let dark: Bool
    let style: PaperStyle
    let ink: UIColor
    let neutralInk: Bool
    let width: CGFloat
    let ruler: Bool
    let straighten: Bool
    let scratchErase: Bool
    let board: Bool
    let backgroundPage: PDFPage?
    let onPencilTouch: () -> Void
    let onFingerTap: () -> Void
    let didChange: (PKDrawing) -> Void
    let registerCanvas: (WritingCanvas) -> Void
    @State private var drawing: PKDrawing?
    @State private var externalRevision = 0
    @State private var failure = false

    var body: some View {
        Group {
            if let drawing {
                PaperEditor(drawing: drawing, externalRevision: externalRevision, text: text, tool: tool, figure: figure, eraserMode: eraserMode, dark: dark, style: style, ink: ink, neutralInk: neutralInk, width: width,
                            ruler: ruler, straighten: straighten, scratchErase: scratchErase, board: board,
                            backgroundPage: backgroundPage, onPencilTouch: onPencilTouch, onFingerTap: onFingerTap,
                            didChange: { newest in
                                self.drawing = newest
                                didChange(newest)
                            }, registerCanvas: registerCanvas)
            } else if failure {
                ContentUnavailableView("Лист недоступен", systemImage: "doc.badge.exclamationmark")
            } else {
                Rectangle()
                    .fill(Color(uiColor: dark && backgroundPage == nil ? Paper.darkPaper : Paper.lightPaper))
                    .accessibilityHidden(true)
            }
        }
        .onReceive(library.drawingUpdates) { update in
            guard update.page == id, update.source != drawingSource,
                  let latest = try? PKDrawing(data: update.data), latest != drawing else { return }
            drawing = latest
            externalRevision += 1
        }
        .task(id: id) {
            guard drawing == nil else { return }
            let url = library.pageURL(id)
            let load = Task.detached(priority: .userInitiated) {
                try Task.checkCancellation()
                return try Library.readDrawing(at: url).map { try PKDrawing(data: $0) } ?? PKDrawing()
            }
            do {
                let loaded = try await withTaskCancellationHandler {
                    try await load.value
                } onCancel: {
                    load.cancel()
                }
                if !Task.isCancelled && drawing == nil { drawing = loaded }
            } catch {
                if !Task.isCancelled { failure = true }
            }
        }
    }
}

private struct NotionSettings: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("notionParent") private var parent = ""
    @State private var address = ""
    @State private var token = ""
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Ссылка или ID страницы", text: $address)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Токен интеграции", text: $token)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } footer: {
                    Text("Добавьте внутреннюю интеграцию в меню подключений выбранной страницы Notion. Экспорт создаёт дочернюю страницу с PDF всей тетради.")
                }
                if let error { Text(error).foregroundStyle(.red) }
                Link("Управление интеграциями Notion", destination: URL(string: "https://www.notion.so/my-integrations")!)
            }
            .navigationTitle("Notion")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        guard let id = Notion.pageID(address) else { return }
                        do {
                            try Notion.saveToken(token.trimmingCharacters(in: .whitespacesAndNewlines))
                            parent = id
                            dismiss()
                        } catch { self.error = error.localizedDescription }
                    }
                    .disabled(Notion.pageID(address) == nil || token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                address = parent
                do { token = try Notion.token() }
                catch { self.error = error.localizedDescription }
            }
        }
    }
}

@MainActor
private final class LectureAudio: ObservableObject {
    @Published private(set) var recording = false
    @Published private(set) var files: [URL] = []
    @Published private(set) var playing: URL?
    @Published var error: String?
    private var recorder: AVAudioRecorder?
    private var player: AVAudioPlayer?
    private var monitor: Task<Void, Never>?

    func reload(library: Library, book: UUID) {
        do { files = try library.recordings(book) }
        catch { self.error = error.localizedDescription }
    }

    func start(library: Library, book: UUID) async {
        error = nil
        guard !recording else { return }
        guard await AVAudioApplication.requestRecordPermission() else {
            error = "Разреши доступ к микрофону для «Полей» в настройках iPad."
            return
        }
        player?.stop()
        playing = nil
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setActive(true)
            let date = Date.now.ISO8601Format().replacingOccurrences(of: ":", with: "-")
            let name = date + "_" + UUID().uuidString + ".m4a"
            let url = try library.recordingFolder(book).appendingPathComponent(name)
            let device = try AVAudioRecorder(url: url, settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 44_100,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 64_000
            ])
            guard device.record() else { throw CocoaError(.fileWriteUnknown) }
            recorder = device
            recording = true
            monitor?.cancel()
            monitor = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(500))
                    guard let self, !Task.isCancelled else { return }
                    if self.recorder?.isRecording != true {
                        self.stop()
                        self.reload(library: library, book: book)
                        return
                    }
                }
            }
        } catch {
            try? AVAudioSession.sharedInstance().setActive(false)
            self.error = error.localizedDescription
        }
    }

    func stop() {
        monitor?.cancel()
        monitor = nil
        recorder?.stop()
        player?.stop()
        if recording || playing != nil {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
        recording = false
        playing = nil
    }

    func play(_ file: URL) {
        error = nil
        guard !recording else { return }
        if playing == file { stop(); return }
        stop()
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback)
            try session.setActive(true)
            let playback = try AVAudioPlayer(contentsOf: file)
            guard playback.play() else { throw CocoaError(.fileReadUnknown) }
            player = playback
            playing = file
            monitor = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(500))
                    guard let self, !Task.isCancelled else { return }
                    if self.player?.isPlaying != true { self.stop(); return }
                }
            }
        } catch {
            try? AVAudioSession.sharedInstance().setActive(false)
            self.error = error.localizedDescription
        }
    }
}

private struct AudioSheet: View {
    @ObservedObject var audio: LectureAudio
    let library: Library
    let book: UUID
    @Environment(\.dismiss) private var dismiss
    @State private var starting = false
    @State private var recordingToDelete: URL?

    var body: some View {
        NavigationStack {
            List {
                Button(audio.recording ? "Остановить запись" : "Записать лекцию",
                       systemImage: audio.recording ? "stop.circle" : "record.circle") {
                    if audio.recording {
                        audio.stop()
                        audio.reload(library: library, book: book)
                    } else {
                        starting = true
                        Task {
                            await audio.start(library: library, book: book)
                            starting = false
                        }
                    }
                }
                .disabled(starting)
                ForEach(audio.files, id: \.self) { file in
                    Button(label(file), systemImage: audio.playing == file ? "stop.fill" : "play.fill") { audio.play(file) }
                        .disabled(audio.recording)
                        .swipeActions {
                            Button("Удалить", systemImage: "trash", role: .destructive) { recordingToDelete = file }
                                .disabled(audio.recording || starting)
                        }
                }
                if let error = audio.error { Text(error).foregroundStyle(.red) }
            }
            .alert("Удалить аудиозапись?", isPresented: Binding(
                get: { recordingToDelete != nil }, set: { if !$0 { recordingToDelete = nil } }
            ), presenting: recordingToDelete) { file in
                Button("Отмена", role: .cancel) {}
                Button("Удалить", role: .destructive) {
                    if audio.playing == file { audio.play(file) }
                    do {
                        try FileManager.default.removeItem(at: file)
                        audio.reload(library: library, book: book)
                    } catch { audio.error = error.localizedDescription }
                }
            }
            .navigationTitle("Аудиозаписи")
            .toolbar { Button("Готово") { dismiss() } }
            .onAppear { if !audio.recording { audio.reload(library: library, book: book) } }
        }
    }

    private func label(_ file: URL) -> String {
        let value = String(file.deletingPathExtension().lastPathComponent.prefix(20))
        guard let separator = value.firstIndex(of: "T"),
              let date = ISO8601DateFormatter().date(from: String(value[..<separator]) + "T" +
                  value[value.index(after: separator)...].replacingOccurrences(of: "-", with: ":")) else { return value }
        return date.formatted(date: .abbreviated, time: .shortened)
    }
}
