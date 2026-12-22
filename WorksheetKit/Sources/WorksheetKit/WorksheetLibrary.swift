import Foundation

public struct WorksheetLibrary {
    public struct ListEntry: Codable, Equatable, Identifiable {
        public let id: UUID
        public let title: String
        let lessonKey: String?
        var lesson: StarterLesson? { lessonKey.flatMap { StarterLesson(key: $0) } }
    }

    public struct Child: Codable, Equatable, Identifiable {
        public let id: UUID
        public let nickname: String
        public let symbol: String
        public fileprivate(set) var lists: [ListEntry]

        func displayTitle(for entry: ListEntry) -> String {
            guard let lesson = entry.lesson else { return entry.title }
            let custom = Set(lists.filter { $0.lessonKey == nil }.map { $0.title.lowercased() })
            var title = lesson.title
            var suffix = 2
            while custom.contains(title.lowercased()) {
                title = lesson.title + " (\(suffix))"
                suffix += 1
            }
            return title
        }
    }

    public enum Failure: Error, Equatable {
        case invalidName, duplicateName, invalidCatalog, unknownList, unreadableList, stale
    }

    private struct Catalog: Codable {
        let version: Int
        var children: [Child]
    }

    private enum Contents: Codable {
        case blank
        case practice(WorksheetSession)
    }

    private struct Document: Codable {
        let version: Int
        let child: UUID
        let list: UUID
        let contents: Contents
    }

    public static let symbols = ["🐶", "🐱", "🐰", "🐼", "🐨", "🦊", "🐧", "🐯"]
    public let root: URL
    private var index: URL { root.appendingPathComponent("library.json") }
    private static let lock = NSLock()

    public init(directory: URL) {
        self.root = directory.standardizedFileURL
    }

    private func exclusive<T>(_ body: () throws -> T) rethrows -> T {
        Self.lock.lock()
        defer { Self.lock.unlock() }
        return try body()
    }

    private static func valid(_ name: String) -> Bool {
        !name.isEmpty && name == name.cleaned && name.count <= 48 &&
        name.rangeOfCharacter(from: .controlCharacters) == nil
    }

    private func catalog() throws -> Catalog {
        let manager = FileManager.default
        if !manager.fileExists(atPath: index.path) {
            if manager.fileExists(atPath: root.path),
               !(try manager.contentsOfDirectory(atPath: root.path)).isEmpty {
                throw Failure.invalidCatalog
            }
            return Catalog(version: 1, children: [])
        }
        guard let data = try? Data(contentsOf: index),
              let value = try? JSONDecoder().decode(Catalog.self, from: data),
              value.version == 1, !value.children.isEmpty else { throw Failure.invalidCatalog }
        var ids = Set<UUID>()
        var names = Set<String>()
        for child in value.children {
            guard ids.insert(child.id).inserted, Self.valid(child.nickname),
                  names.insert(child.nickname.lowercased()).inserted,
                  Self.symbols.contains(child.symbol) else { throw Failure.invalidCatalog }
            var titles = Set<String>()
            var lessons = Set<String>()
            for list in child.lists {
                if let key = list.lessonKey {
                    guard list.lesson != nil, lessons.insert(key).inserted else { throw Failure.invalidCatalog }
                }
                guard ids.insert(list.id).inserted, Self.valid(list.title),
                      titles.insert(list.title.lowercased()).inserted else { throw Failure.invalidCatalog }
            }
        }
        return value
    }

    private func write<T: Encodable>(_ value: T, to file: URL) throws {
        let data = try JSONEncoder().encode(value)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        #if os(iOS)
        try data.write(to: file, options: [.atomic, .completeFileProtection])
        #else
        try data.write(to: file, options: [.atomic])
        #endif
    }

    public func children() throws -> [Child] { try exclusive { try catalog().children } }

    @discardableResult
    public func addChild(_ name: String) throws -> Child {
        try createProfile(name, onlyWhenEmpty: false)
    }

    func newLearner(japanese: Bool) throws -> Child {
        try createProfile(japanese ? "しば" : "Pup", onlyWhenEmpty: true)
    }

    private func createProfile(_ name: String, onlyWhenEmpty: Bool) throws -> Child {
        try exclusive {
            var value = try catalog()
            guard !onlyWhenEmpty || value.children.isEmpty else { throw Failure.stale }
            let nickname = name.cleaned
            guard Self.valid(nickname) else { throw Failure.invalidName }
            guard !value.children.contains(where: { $0.nickname.lowercased() == nickname.lowercased() })
            else { throw Failure.duplicateName }
            let child = Child(id: UUID(), nickname: nickname,
                              symbol: Self.symbols[value.children.count % Self.symbols.count], lists: [])
            value.children.append(child)
            try write(value, to: index)
            return child
        }
    }

    func rename(_ id: UUID, to rawName: String) throws {
        try exclusive {
            var value = try catalog()
            let name = rawName.cleaned
            guard Self.valid(name) else { throw Failure.invalidName }
            guard let i = value.children.firstIndex(where: { $0.id == id }) else { throw Failure.stale }
            guard !value.children.contains(where: { $0.id != id && $0.nickname.lowercased() == name.lowercased() })
            else { throw Failure.duplicateName }
            let old = value.children[i]
            value.children[i] = Child(id: old.id, nickname: name, symbol: old.symbol, lists: old.lists)
            try write(value, to: index)
        }
    }

    @discardableResult
    public func addList(_ title: String, to child: UUID) throws -> ListEntry {
        try exclusive {
            var value = try catalog()
            let name = title.cleaned
            guard Self.valid(name) else { throw Failure.invalidName }
            guard let i = value.children.firstIndex(where: { $0.id == child }) else { throw Failure.unknownList }
            guard !value.children[i].lists.contains(where: { $0.title.lowercased() == name.lowercased() })
            else { throw Failure.duplicateName }
            let list = ListEntry(id: UUID(), title: name, lessonKey: nil)
            let file = documentURL(child: child, list: list.id)
            guard !FileManager.default.fileExists(atPath: file.path) else { throw Failure.stale }
            try write(Document(version: 1, child: child, list: list.id, contents: .blank), to: file)
            value.children[i].lists.append(list)
            try write(value, to: index)
            return list
        }
    }

    func open(_ lesson: StarterLesson, for child: UUID) throws -> ListEntry {
        try exclusive {
            var value = try catalog()
            guard let i = value.children.firstIndex(where: { $0.id == child }) else { throw Failure.unknownList }
            let lists = value.children[i].lists
            if let existing = lists.first(where: { $0.lessonKey == lesson.key }) {
                guard try current(child: child, list: existing.id) != nil else { throw Failure.unreadableList }
                return existing
            }
            var title = lesson.title
            let used = Set(lists.map { $0.title.lowercased() })
            var suffix = 2
            while used.contains(title.lowercased()) {
                title = lesson.title + " (\(suffix))"
                suffix += 1
            }
            let list = ListEntry(id: UUID(), title: title, lessonKey: lesson.key)
            let file = documentURL(child: child, list: list.id)
            guard !FileManager.default.fileExists(atPath: file.path) else { throw Failure.stale }
            let initial = WorksheetSession(try lesson.sheet())
            try write(Document(version: 1, child: child, list: list.id, contents: .practice(initial)), to: file)
            value.children[i].lists.append(list)
            try write(value, to: index)
            return list
        }
    }

    func documentURL(child: UUID, list: UUID) -> URL {
        root.appendingPathComponent("worksheets", isDirectory: true)
            .appendingPathComponent(child.uuidString, isDirectory: true)
            .appendingPathComponent(list.uuidString).appendingPathExtension("json")
    }

    private func current(child: UUID, list: UUID) throws -> WorksheetSession? {
        guard let entry = try catalog().children.first(where: { $0.id == child })?.lists.first(where: { $0.id == list })
        else { throw Failure.unknownList }
        let file = documentURL(child: child, list: list)
        guard let data = try? Data(contentsOf: file),
              let doc = try? JSONDecoder().decode(Document.self, from: data),
              doc.version == 1, doc.child == child, doc.list == list else { throw Failure.unreadableList }
        switch doc.contents {
        case .blank:
            guard entry.lessonKey == nil else { throw Failure.unreadableList }
            return nil
        case .practice(let session):
            if let lesson = entry.lesson {
                guard try lesson.sheet() == session.sheet else { throw Failure.unreadableList }
            }
            try session.validate()
            return session
        }
    }

    public func load(child: UUID, list: UUID) throws -> WorksheetSession? {
        try exclusive { try current(child: child, list: list) }
    }

    public func save(_ session: WorksheetSession, child: UUID, list: UUID,
                     replacing expected: WorksheetSession?) throws {
        try exclusive {
            guard try current(child: child, list: list) == expected else { throw Failure.stale }
            if expected?.sheet != session.sheet,
               try catalog().children.first(where: { $0.id == child })?.lists.first(where: { $0.id == list })?.lessonKey != nil {
                throw Failure.unreadableList
            }
            try session.validate()
            try write(Document(version: 1, child: child, list: list, contents: .practice(session)),
                      to: documentURL(child: child, list: list))
        }
    }
}

extension WorksheetLibrary {
    func gameURL(_ child: UUID) -> URL {
        root.appendingPathComponent("word-maker-v1", isDirectory: true)
            .appendingPathComponent(child.uuidString).appendingPathExtension("json")
    }

    private func currentGame(_ child: UUID) throws -> WordBook {
        guard try catalog().children.contains(where: { $0.id == child }) else { throw Failure.unknownList }
        let url = gameURL(child)
        guard FileManager.default.fileExists(atPath: url.path) else { return WordBook(owner: child) }
        guard let data = try? Data(contentsOf: url), data.count <= 2_000_000,
              let result = try? JSONDecoder().decode(WordBook.self, from: data),
              result.valid(for: child) else { throw Failure.unreadableList }
        return result
    }

    func game(for child: UUID) throws -> WordBook {
        try exclusive { try currentGame(child) }
    }

    func saveGame(_ next: WordBook, replacing old: WordBook) throws {
        try exclusive {
            guard next.valid(for: old.owner), try currentGame(old.owner) == old else { throw Failure.stale }
            if next != old { try write(next, to: gameURL(old.owner)) }
        }
    }
}
