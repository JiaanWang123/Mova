import Foundation

/// Index2 can retain the screen saver choice after the desktop changes.
/// Only an explicit Apply can write the desktop index. Observers are read-only.
enum WallpaperStore {
    typealias Map = [String:Any]
    static let directory = home.appendingPathComponent("Library/Application Support/com.apple.wallpaper/Store")
    static let index = directory.appendingPathComponent("Index.plist")
    static let provider = "local.mova.app.wallpaper"
    static let live = Data("mova-live".utf8)

    static func read(_ data: Data) throws -> Map {
        guard let root = try PropertyListSerialization.propertyList(from:data,format:nil) as? Map
        else { throw Problem("无法读取系统墙纸配置") }
        return root
    }

    static func owns(_ section: Map) -> Bool { identifier(section) != nil }
    static var choice:String? {
        guard let root = try? read(Data(contentsOf:index)), let all = root["AllSpacesAndDisplays"] as? Map else { return nil }
        return identifier(all)
    }
    static func identifier(_ section: Map) -> String? {
        guard let desktop = section["Desktop"] as? Map, let content = desktop["Content"] as? Map,
              let choices = content["Choices"] as? [Map], choices.count == 1,
              choices[0]["Provider"] as? String == provider, let data = choices[0]["Configuration"] as? Data,
              let key = String(data:data,encoding:.utf8), key.hasPrefix("mova-"),
              key == "mova-live" || UUID(uuidString:String(key.dropFirst(5))) != nil else { return nil }
        return key
    }

    static var selected: Bool {
        guard let root = try? read(Data(contentsOf:index)), let all = root["AllSpacesAndDisplays"] as? Map,
              (root["Displays"] as? Map)?.isEmpty == true, (root["Spaces"] as? Map)?.isEmpty == true
        else { return false }
        return owns(all)
    }

    static func replacement(_ data:Data) throws -> Data? {
        var root = try read(data)
        guard (root["Displays"] as? Map)?.isEmpty == true, (root["Spaces"] as? Map)?.isEmpty == true,
              let all = root["AllSpacesAndDisplays"] as? Map else {
            throw Problem("检测到独立空间或显示器设置，请在系统设置的「墙纸」中为目标屏幕选择 Mova。")
        }
        if owns(all) { return nil }
        let choice:Map = ["Provider":provider, "Configuration":live, "Files":[]]
        let now = Date()
        for key in ["AllSpacesAndDisplays","SystemDefault"] {
            guard var section = root[key] as? Map, var desktop = section["Desktop"] as? Map,
                  var content = desktop["Content"] as? Map else { throw Problem("系统墙纸格式不兼容，请在系统设置中选择 Mova") }
            content["Choices"] = [choice]
            content["Shuffle"] = "$null"
            content.removeValue(forKey:"EncodedOptionValues")
            desktop["Content"] = content
            desktop["LastSet"] = now
            desktop["LastUse"] = now
            section["Desktop"] = desktop
            root[key] = section
        }
        return try PropertyListSerialization.data(fromPropertyList:root,format:.binary,options:0)
    }

    static func reloadAgent() throws {
        let task = Process()
        task.executableURL = URL(fileURLWithPath:"/usr/bin/killall")
        task.arguments = ["-u",NSUserName(),"WallpaperAgent"]
        try task.run()
        task.waitUntilExit()
        guard task.terminationStatus == 0 else { throw Problem("系统未重新载入墙纸") }
    }

    static func switchDesktop(from original:Data, to next:Data) throws {
        let backups = base.appendingPathComponent("backups")
        try FileManager.default.createDirectory(at:backups,withIntermediateDirectories:true)
        try original.write(to:backups.appendingPathComponent("last-desktop.plist"),options:.atomic)
        guard try Data(contentsOf:index) == original else { throw Problem("系统墙纸已变化，请重新应用") }
        try next.write(to:index,options:.atomic)
        try reloadAgent()
    }

    static func observe(in folder:URL = directory, _ update: @escaping () -> Void) -> DispatchSourceFileSystemObject? {
        let fd = open(folder.path,O_EVTONLY)
        guard fd >= 0 else { return nil }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor:fd,eventMask:.write,queue:.main)
        source.setEventHandler(handler:update)
        source.setCancelHandler { close(fd) }
        source.resume()
        return source
    }
}
