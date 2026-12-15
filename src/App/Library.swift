import SwiftUI
import AVFoundation

let home = FileManager.default.homeDirectoryForCurrentUser
let base = home.appendingPathComponent("Library/Application Support/Mova")
let library = base.appendingPathComponent("Library")
let docs = home.appendingPathComponent("Library/Containers/local.mova.app.wallpaper/Data/Documents")

struct Movie: Identifiable, Hashable {
    let url: URL
    let name: String
    let image: URL?
    var id: String { url.path }
    init(_ url: URL, name: String? = nil, image: URL? = nil) {
        self.url = url.standardizedFileURL.resolvingSymlinksInPath()
        self.name = name ?? url.deletingPathExtension().lastPathComponent
        self.image = image
    }
}

struct Problem: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

enum Media {
    static func inspect(_ movie: Movie) async throws -> (NSImage,String) {
        let asset = AVURLAsset(url: movie.url)
        guard try await asset.load(.isPlayable),
              let track = try await asset.loadTracks(withMediaType:.video).first,
              try await asset.load(.duration).seconds > 0 else { throw Problem("无法播放此视频") }
        let size = try await track.load(.naturalSize)
        let fps = try await track.load(.nominalFrameRate)
        let generator = AVAssetImageGenerator(asset:asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width:1440,height:900)
        let frame = try await generator.image(at:.zero).image
        return (NSImage(cgImage:frame,size:.zero),"\(Int(size.width)) × \(Int(size.height))    ·    \(Int(fps.rounded())) fps")
    }

    // The extension reads a stable slot until the next one is ready. A failed
    // switch leaves the current inode untouched, including on another volume.
    static func commit(_ movie: Movie, _ draft: Selection) async throws {
        let fm = FileManager.default
        let lockFile = docs.appendingPathComponent("gallery.lock")
        let fd = open(lockFile.path,O_CREAT|O_RDWR,0o600)
        guard fd >= 0 else { throw Problem("无法打开媒体库") }
        defer { close(fd) }
        guard flock(fd, LOCK_EX|LOCK_NB) == 0 else { throw Problem("正在切换壁纸") }
        let saved = Selection.load(docs)
        if saved == nil && fm.fileExists(atPath:docs.appendingPathComponent("selection.json").path) {
            throw Problem("无法读取现有壁纸配置，请先检查备份")
        }
        let old = saved ?? Selection(file:"",title:"",slot:"b.mov")
        var next = draft
        next.title = movie.name
        next.file = movie.id
        next.token = UUID()
        next.slot = old.slot
        let source = try fm.attributesOfItem(atPath: movie.id)
        let live = try? fm.attributesOfItem(atPath:docs.appendingPathComponent(old.slot).path)
        if !(source[.systemNumber] as? NSNumber == live?[.systemNumber] as? NSNumber &&
             source[.systemFileNumber] as? NSNumber == live?[.systemFileNumber] as? NSNumber) {
            next.slot = old.slot == "a.mov" ? "b.mov" : "a.mov"
            let destination = docs.appendingPathComponent(next.slot)
            let temp = docs.appendingPathComponent(UUID().uuidString)
            defer { try? fm.removeItem(at:temp) }
            if link(movie.id,temp.path) != 0 { try fm.copyItem(at:movie.url,to:temp) }
            guard rename(temp.path,destination.path) == 0 else { throw Problem("无法准备视频") }
        }
        let original = try Data(contentsOf:WallpaperStore.index)
        let change = try WallpaperStore.replacement(original)
        let receipt = docs.appendingPathComponent("active")
        let previous = try Gallery.load(docs)
        var gallery = previous
        try await gallery.include(movie,staged:next)
        let expected = WallpaperStore.choice ?? "mova-live"
        gallery.bind(next,to:expected)
        do {
            try gallery.save(docs)
            try next.save(docs,notify:change == nil)
            if let change { try WallpaperStore.switchDesktop(from:original,to:change) }
            for _ in 0..<(change == nil ? 65 : 120) {
                try await Task.sleep(nanoseconds:100_000_000)
                guard WallpaperStore.selected, WallpaperStore.choice == expected else { throw Problem("系统墙纸已变化，已取消应用") }
                if let ack = try? String(contentsOf:receipt,encoding:.utf8).split(separator:" "),
                   ack.count == 5, ack[2] == next.token.uuidString, ack[3] == next.slot,
                   let pid = Int32(ack[0]), pid > 0, kill(pid,0) == 0 {
                    if saved != nil && next.slot != old.slot { try? fm.removeItem(at:docs.appendingPathComponent(old.slot)) }
                    return
                }
            }
            throw Problem("未收到播放确认，请在系统设置的「墙纸」中选择 Mova")
        } catch {
            try previous.save(docs)
            if let saved { try saved.save(docs) }
            else if Selection.load(docs)?.token == next.token {
                try fm.removeItem(at:docs.appendingPathComponent("selection.json"))
            }
            if let change, (try? Data(contentsOf:WallpaperStore.index)) == change {
                try original.write(to:WallpaperStore.index,options:.atomic)
                try WallpaperStore.reloadAgent()
            }
            throw error
        }
    }
}

@MainActor
final class Library: ObservableObject {
    @Published var items: [Movie] = []
    @Published var selected = ""
    @Published var current: Selection?
    @Published var savedFile = Selection.load(docs)?.file
    @Published var applied = false
    private var monitor: DispatchSourceFileSystemObject?
    private var mediaMonitor: DispatchSourceFileSystemObject?
    private var selectionMonitor: DispatchSourceFileSystemObject?
    private var feedback: Task<Void,Never>?
    @Published var draft = Selection.load(docs) ?? Selection(file:"",title:"",slot:"a.mov")
    @Published var image: NSImage?
    @Published var detail = ""
    @Published var error: String?
    @Published var busy = false
    @Published var preview: AVPlayer?
    @Published var query = ""
    @Published var path = ""
    @Published var entering = false
    @Published var dragging = false
    private let imported = base.appendingPathComponent("paths.json")
    private var paths: [String] = []
    var movie: Movie? { items.first { $0.id == selected } }
    var filtered: [Movie] { items.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) } }

    init() {
        reload()
        selected = draft.file.isEmpty ? items.first?.id ?? "" : draft.file
        mediaMonitor = WallpaperStore.observe(in:library) { [weak self] in self?.reload() }
        selectionMonitor = WallpaperStore.observe(in:docs) { [weak self] in self?.refreshDesktop() }
        monitor = WallpaperStore.observe { [weak self] in self?.refreshDesktop() }
    }
    func refreshDesktop() {
        let saved = Selection.load(docs)
        if let saved, saved.token != draft.token, !busy {
            if selected == savedFile { selected = saved.file }
            draft = saved
        }
        savedFile = saved?.file
        current = WallpaperStore.selected ? saved : nil
        if current == nil { applied = false }
    }
    func reload() {
        refreshDesktop()
        do {
            let data = try Data(contentsOf: library.appendingPathComponent("library.json"))
            let json = try JSONSerialization.jsonObject(with:data) as? [String:Any]
            let entries = json?["wallpapers"] as? [[String:Any]] ?? []
            if FileManager.default.fileExists(atPath:imported.path) {
                paths = try JSONDecoder().decode([String].self,from:Data(contentsOf:imported))
            }
            items = paths.map { Movie(URL(fileURLWithPath:$0)) } + entries.compactMap { row in
                guard let file = row["file"] as? String, let name = row["title"] as? String else { return nil }
                return Movie(library.appendingPathComponent(file),name:name,
                             image:(row["thumbnail"] as? String).map { library.appendingPathComponent($0) })
            }
            let movies = items
            Task {
                do { try await Gallery.publish(movies) }
                catch { self.error = error.localizedDescription }
            }
        } catch { self.error = error.localizedDescription }
    }
    func add(_ url: URL) {
        let item = Movie(url)
        Task {
            do {
                _ = try await Media.inspect(item)
                if !items.contains(where: { $0.id == item.id }) {
                    try JSONEncoder().encode([item.id] + paths).write(to:imported,options:.atomic)
                    reload()
                }
                query = ""
                selected = item.id
            } catch { self.error = error.localizedDescription }
        }
    }
    func remove(_ item: Movie) {
        do {
            try JSONEncoder().encode(paths.filter { $0 != item.id }).write(to:imported,options:.atomic)
            reload()
            selected = savedFile ?? ""
        } catch { self.error = error.localizedDescription }
    }
    func show() async {
        stop()
        image = nil
        detail = ""
        guard let movie else { return }
        do {
            let result = try await Media.inspect(movie)
            guard !Task.isCancelled, selected == movie.id else { return }
            (image,detail) = result
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
    func stop() { preview?.pause(); preview = nil }
    func play() {
        guard let movie else { return }
        let player = AVPlayer(url:movie.url)
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        preview = player
        player.playImmediately(atRate:draft.speed)
    }
    func apply() {
        guard let movie, !busy else { return }
        stop()
        busy = true
        Task {
            defer { busy = false; refreshDesktop() }
            do {
                try await Media.commit(movie,draft)
                feedback?.cancel()
                applied = true
                feedback = Task {
                    try? await Task.sleep(nanoseconds:2_000_000_000)
                    if !Task.isCancelled { applied = false }
                }
            } catch { self.error = error.localizedDescription }
        }
    }
}
