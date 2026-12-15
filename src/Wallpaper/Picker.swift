import AppKit
import AVFoundation

extension WallpaperXPCHandler {
    func provideSettingsViewModels(withContentTypes _: Any?, reply: @escaping @Sendable (Any?, (any Error)?) -> Void) {
        Task { reply(await buildSettingsViewModelsXPC(), nil) }
    }
}

private actor Cover {
    static let shared = Cover()

    func thumbnail(_ s: Selection) async throws -> URL {
        let movie = documents.appendingPathComponent(s.slot)
        let info = try FileManager.default.attributesOfItem(atPath:movie.path)
        let inode = info[.systemFileNumber] as? NSNumber ?? 0
        let folder = FileManager.default.urls(for:.cachesDirectory,in:.userDomainMask)[0].appendingPathComponent("Mova/Picker")
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        let url = folder.appendingPathComponent("\(inode).jpg")
        if !FileManager.default.fileExists(atPath:url.path) {
            let generator = AVAssetImageGenerator(asset:AVURLAsset(url:movie))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width:640,height:360)
            let image = try await generator.image(at:.zero).image
            guard Selection.load(documents)?.token == s.token,
                  let data = NSBitmapImageRep(cgImage:image).representation(using:.jpeg, properties:[:])
            else { throw CancellationError() }
            try data.write(to:url,options:.atomic)
            for other in try FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil)
                where other.pathExtension == "jpg" && other.lastPathComponent != url.lastPathComponent {
                try? FileManager.default.removeItem(at:other)
            }
        }
        return url
    }
}

func buildSettingsViewModelsXPC() async -> AnyObject? {
    guard let bundle = Bundle.main.bundleIdentifier else { return nil }
    do {
        let catalog = try Gallery.load(documents)
        let provider = ChoiceProviderID(rawValue:bundle)
        var items: [SettingsItem] = []
        func append(_ name:String, _ title:String, _ url:URL) {
            let id = ChoiceID(id:name,descriptor:ChoiceIDDescriptor(provider:provider,identifier:name,
                files:[],configuration:Data(name.utf8)))
            let descriptor = ChoiceDescriptor(id:id,provider:provider,identifier:name,name:title,
                localizedDescription:"Mova 动态墙纸",thumbnail:.image(url:url),isDownloaded:true,options:[])
            items.append(SettingsItem(id:id,localizedName:title,thumbnail:.image(url:url),choice:descriptor,
                contentBadge:.video,showInTopLevel:true,sortOrder:items.count,disposability:.none,contextMenu:nil))
        }
        for item in catalog.items where FileManager.default.fileExists(atPath:item.video(documents).path)
            && FileManager.default.fileExists(atPath:item.cover(documents).path) {
            append(item.choice,item.preset.title,item.cover(documents))
        }
        if items.isEmpty, let s = Selection.load(documents) { append("mova-live",s.title,try await Cover.shared.thumbnail(s)) }
        extensionLog("gallery cards=\(items.count)")
        let group = SettingsGroup(id:GroupID(id:"mova-videos"),items:items,localizedName:"Mova 动态墙纸",
            disposability:.none,sortOrder:-100,sortID:GroupSortID(id:"com.apple.wallpaper.aerials"),
            allChoiceID:nil,shouldHideItemLabels:false,contextMenu:nil,thumbnail:nil)
        let model = SettingsViewModel(groups:[group],refreshPolicy:.default,isModificationDisabled:false)
        return remapToRealXPC(SettingsViewModels(desktop:model,screenSaver:model))
    } catch { extensionLog("Picker: \(error)"); return nil }
}

// Only a real acquisition can change playback. Settings preview requests
// must never select a video, even when the panel is opened on another screen.
func activateCard(_ choice:String) throws {
    let fd = open(documents.appendingPathComponent("gallery.lock").path,O_CREAT|O_RDWR,0o600)
    guard fd >= 0 else { throw CocoaError(.fileWriteNoPermission) }
    defer { close(fd) }
    let current = Selection.load(documents)
    guard flock(fd,LOCK_EX|LOCK_NB) == 0,
          let item = try Gallery.load(documents).items.first(where:{ $0.choice == choice }),
          current?.file != item.preset.file else { return }
    var next = item.preset
    next.token = UUID()
    next.slot = current?.slot == "a.mov" ? "b.mov" : "a.mov"
    let temp = documents.appendingPathComponent(next.token.uuidString)
    try FileManager.default.linkItem(at:item.video(documents),to:temp)
    defer { try? FileManager.default.removeItem(at:temp) }
    guard rename(temp.path,documents.appendingPathComponent(next.slot).path) == 0 else {
        throw CocoaError(.fileWriteUnknown)
    }
    try next.save(documents,notify:false)
    extensionLog("gallery activated \(choice) \(next.title)")
}
