import AVFoundation
import AppKit

extension Gallery {
    // Reuse library inodes. Never duplicate an external-volume movie merely
    // because it was imported. It becomes eligible after explicit staging.
    mutating func include(_ movie:Movie, staged:Selection? = nil) async throws {
        let fm = FileManager.default
        try fm.createDirectory(at:docs.appendingPathComponent("Gallery"),withIntermediateDirectories:true)
        let index = items.firstIndex { $0.preset.file == movie.id }
        let item = index.map { items[$0] } ?? GalleryItem(choice:"mova-"+UUID().uuidString,
            preset:staged ?? Selection(file:movie.id,title:movie.name,slot:"a.mov"))
        let video = item.video(docs), cover = item.cover(docs)
        let source = staged.map { docs.appendingPathComponent($0.slot) } ?? movie.url
        var original = stat(), linked = stat()
        if staged != nil, stat(source.path,&original) == 0, stat(video.path,&linked) == 0,
           original.st_ino != linked.st_ino || original.st_dev != linked.st_dev {
            let temp = video.deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
            try fm.linkItem(at:source,to:temp)
            defer { try? fm.removeItem(at:temp) }
            guard rename(temp.path,video.path) == 0 else { throw Problem("无法更新视频链接") }
            try? fm.removeItem(at:cover)
        }
        var keep = index != nil
        defer {
            if !keep {
                try? fm.removeItem(at:video)
                try? fm.removeItem(at:cover)
            }
        }
        if !fm.fileExists(atPath:video.path) {
            try fm.linkItem(at:source,to:video)
        }
        if !fm.fileExists(atPath:cover.path) {
            if let image = movie.image, fm.fileExists(atPath:image.path) {
                try fm.linkItem(at:image,to:cover)
            } else {
                let generator = AVAssetImageGenerator(asset:AVURLAsset(url:video))
                generator.appliesPreferredTrackTransform = true
                generator.maximumSize = CGSize(width:480,height:300)
                let frame = try await generator.image(at:.zero).image
                guard let jpeg = NSBitmapImageRep(cgImage:frame).representation(using:.jpeg,properties:[:])
                    else { throw Problem("无法生成墙纸缩略图") }
                try jpeg.write(to:cover,options:.atomic)
            }
        }
        if index == nil { items.append(item); keep = true }
    }

    static func publish(_ movies:[Movie]) async throws {
        let fd = open(docs.appendingPathComponent("gallery.lock").path,O_CREAT|O_RDWR,0o600)
        guard fd >= 0 else { throw Problem("无法打开墙纸目录") }
        defer { close(fd) }
        guard flock(fd,LOCK_EX|LOCK_NB) == 0 else { return }
        let saved = Selection.load(docs)
        var gallery = try load(docs)
        let files = Set(movies.map(\.id)+[saved?.file].compactMap { $0 })
        let removed = gallery.items.filter { !files.contains($0.preset.file) }
        gallery.items.removeAll { !files.contains($0.preset.file) }
        for movie in movies {
            do { try await gallery.include(movie,staged:movie.id == saved?.file ? saved : nil) }
            catch where movie.id != saved?.file { continue }
        }
        if let saved, !gallery.items.contains(where:{ $0.choice == "mova-live" }) {
            gallery.bind(saved,to:WallpaperStore.choice ?? "mova-live")
        }
        try gallery.save(docs)
        for item in removed {
            try? FileManager.default.removeItem(at:item.cover(docs))
            try? FileManager.default.removeItem(at:item.video(docs))
        }
    }
}
