import Foundation

enum Policy: String, Codable, CaseIterable {
    case smart = "智能节能", continuous = "持续播放", paused = "手动暂停"
    func holds(onBattery: Bool) -> Bool { self == .paused || (self == .smart && onBattery) }
}

struct Selection: Codable {
    var file: String
    var title: String
    var slot: String
    var policy: Policy = .smart
    var speed: Float = 1
    var zoom: Double = 1
    var fit = false
    var token = UUID()
    static func load(_ directory: URL) -> Self? {
        guard let data = try? Data(contentsOf: directory.appendingPathComponent("selection.json")) else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }
    func save(_ directory: URL, notify: Bool = true) throws {
        try JSONEncoder().encode(self).write(to: directory.appendingPathComponent("selection.json"), options: .atomic)
        guard notify else { return }
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName("local.mova.selection" as CFString), nil, nil, true)
    }
}

struct GalleryItem: Codable {
    var id = UUID()
    var choice: String
    var preset: Selection
    var stem: String { id.uuidString }
    func video(_ root:URL) -> URL { root.appendingPathComponent("Gallery/\(stem).mov") }
    func cover(_ root:URL) -> URL { root.appendingPathComponent("Gallery/\(stem).jpg") }
}

struct Gallery: Codable {
    var items: [GalleryItem] = []
    static func load(_ root:URL) throws -> Gallery {
        let url = root.appendingPathComponent("gallery.json")
        if !FileManager.default.fileExists(atPath:url.path) { return Gallery() }
        return try JSONDecoder().decode(Self.self,from:Data(contentsOf:url))
    }
    func save(_ root:URL) throws {
        let url = root.appendingPathComponent("gallery.json")
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let data = try encoder.encode(self)
        if (try? Data(contentsOf:url)) != data {
            try data.write(to:url,options:.atomic)
            CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                CFNotificationName("local.mova.gallery" as CFString),nil,nil,true)
        }
    }
    // Keep the active system choice bound to the newly applied video without
    // restarting WallpaperAgent. Each other video still has exactly one card.
    mutating func bind(_ selection:Selection, to choice:String) {
        guard let index = items.firstIndex(where:{ $0.preset.file == selection.file }) else { return }
        if let other = items.firstIndex(where:{ $0.choice == choice }) {
            items[other].choice = items[index].choice
        }
        items[index].choice = choice
        items[index].preset = selection
    }
}
