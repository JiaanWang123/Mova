import AppKit
import ExtensionFoundation
import AVFoundation

let documents = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Documents")
private let logQueue = DispatchQueue(label: "local.mova.log")
func traceLog(_ text: String) {}
func extensionLog(_ text: String) {
    logQueue.async {
        let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Mova")
        let file = folder.appendingPathComponent("extension.log")
        if !FileManager.default.fileExists(atPath:folder.path) {
            try? FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        }
        let data = Data("\(Date()) \(getpid()) \(text)\n".utf8)
        guard let f = try? FileHandle(forWritingTo: file) else { try? data.write(to: file); return }
        defer { try? f.close() }
        if (try? f.seekToEnd()) ?? 0 > 131072 { try? f.truncate(atOffset: 0); try? f.seek(toOffset: 0) }
        try? f.write(contentsOf: data)
    }
}

@main
final class MovaWallpaper: NSObject, AppExtension {
    override required init() {
        super.init()
        _ = dlopen("/System/Library/PrivateFrameworks/WallpaperExtensionKit.framework/WallpaperExtensionKit", RTLD_LAZY)
        for name in ["local.frame-power.changed", "local.mova.selection"] {
            CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), nil, { _,_,_,_,_ in
                DispatchQueue.main.async { Engine.shared.sync() }
            }, name as CFString, nil, .deliverImmediately)
        }
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), nil, { _,_,_,_,_ in
            DispatchQueue.main.async { SettingsPush.libraryDidChange() }
        }, "local.mova.gallery" as CFString,nil,.deliverImmediately)
        extensionLog("started")
        DispatchQueue.main.async { SettingsPush.libraryDidChange() }
    }
    var configuration: some AppExtensionConfiguration { WallpaperExtensionConfig() }
}

private typealias Reply = (Any?, Error?) -> Void

private struct ScreenKey: Hashable {
    let display: UInt32
    let preview: Bool
    let fallback: String
    init(display: UInt32, preview: Bool, size: CGSize) {
        self.display = display
        self.preview = preview
        fallback = display == 0 ? String(describing: size) : ""
    }
}

// Remote contexts are display-specific. Only the clock and media are shared.
private final class Surface {
    let context: CAContext
    let root = CALayer()
    var replies: [Reply] = []

    init?(_ key: ScreenKey) {
        let remote: Any?
        if key.display != 0 {
            remote = CAContext.perform(NSSelectorFromString("remoteContextWithOptions:"),
                                       with: ["displayId":key.display])?.takeUnretainedValue()
        } else { remote = CAContext.remoteContext() }
        guard let value = remote as? CAContext, value.contextId != 0 else { return nil }
        context = value
        root.masksToBounds = true
        root.backgroundColor = CGColor.black
        context.layer = root
    }

    func finish(_ ok: Bool) {
        let pending = replies
        replies.removeAll()
        for reply in pending {
            if ok, let remote = createRemoteContextXPC(contextId:context.contextId) { reply(remote,nil) }
            else { reply(nil,NSError(domain:"Mova",code:1)) }
        }
    }
}

private final class Output {
    let layer: AVPlayerLayer
    var ready: NSKeyValueObservation?
    init(_ player: AVPlayer, surface: Surface, changed: @escaping () -> Void) {
        layer = AVPlayerLayer(player:player)
        layer.frame = surface.root.bounds
        surface.root.insertSublayer(layer,at:0)
        ready = layer.observe(\.isReadyForDisplay,options:[.initial,.new]) { layer,_ in
            if layer.isReadyForDisplay { DispatchQueue.main.async { changed() } }
        }
    }
    deinit {
        ready?.invalidate()
        layer.removeFromSuperlayer()
        layer.player = nil
    }
}

private final class Clip {
    let player = AVQueuePlayer()
    let loop: AVPlayerLooper
    let file: String
    let slot: String
    var outputs: [ScreenKey:Output] = [:]
    init(_ selection: Selection) {
        file = selection.file
        slot = selection.slot
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        let item = AVPlayerItem(url: documents.appendingPathComponent(slot))
        loop = AVPlayerLooper(player: player, templateItem: item)
    }
    deinit {
        loop.disableLooping()
        player.pause()
        outputs.removeAll()
        player.removeAllItems()
    }
}

private final class Engine {
    static let shared = Engine()
    var surfaces: [ScreenKey:Surface] = [:]
    var requests: [UUID:ScreenKey] = [:]
    var active: Clip?
    var publishedToken: UUID?
    var incoming: Clip?
    init() {
        CGDisplayRegisterReconfigurationCallback({ display, flags, _ in
            guard flags.contains(.removeFlag) else { return }
            DispatchQueue.main.asyncAfter(deadline:.now()+1) {
                guard CGDisplayIsOnline(display) == 0 else { return }
                Engine.shared.disconnect(display)
            }
        },nil)
    }
    func disconnect(_ display: UInt32) {
        requests = requests.filter { $0.value.display != display }
        for key in surfaces.keys.filter({ $0.display == display }) { release(key) }
    }

    private func release(_ key: ScreenKey) {
        surfaces.removeValue(forKey:key)?.finish(false)
        active?.outputs[key] = nil
        incoming?.outputs[key] = nil
        extensionLog("removed display=\(key.display) preview=\(key.preview)")
        if surfaces.isEmpty { incoming = nil; active = nil }
        else { sync() }
    }

    func invalidate(_ id: UUID) {
        guard let key = requests.removeValue(forKey:id) else { return }
        // Lock/unlock and Spaces transitions can reacquire the same surface.
        DispatchQueue.main.asyncAfter(deadline:.now()+3) { [weak self] in
            guard let self, !self.requests.values.contains(key), self.surfaces[key] != nil else { return }
            self.release(key)
        }
    }

    func acquire(_ key: ScreenKey, id: UUID?, size: CGSize, reply: @escaping Reply) {
        if let id { requests[id] = key }
        guard let surface = surfaces[key] ?? Surface(key) else {
            reply(nil,NSError(domain:"Mova",code:2))
            return
        }
        surfaces[key] = surface
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        surface.root.frame = CGRect(origin:.zero,size:size)
        CATransaction.commit()
        extensionLog("acquire display=\(key.display) preview=\(key.preview) size=\(size) ctx=\(surface.context.contextId)")
        surface.replies.append(reply)
        sync()
        DispatchQueue.main.asyncAfter(deadline:.now()+6) { [weak surface] in
            if let surface, !surface.replies.isEmpty { surface.finish(false) }
        }
    }

    func attach(_ clip: Clip, _ s: Selection) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (key,surface) in surfaces {
            if clip.outputs[key] == nil {
                clip.outputs[key] = Output(clip.player,surface:surface) { [weak self, weak clip] in
                    guard let self, let clip, self.active === clip || self.incoming === clip else { return }
                    self.sync()
                }
            }
            let bounds = surface.root.bounds
            let z = min(2,max(1,s.zoom))
            let layer = clip.outputs[key]!.layer
            layer.frame = bounds.insetBy(dx:bounds.width*(1-z)/2,dy:bounds.height*(1-z)/2)
            layer.videoGravity = s.fit ? .resizeAspect : .resizeAspectFill
        }
        CATransaction.commit()
        CATransaction.flush()
    }

    func sync() {
        guard !surfaces.isEmpty, let s = Selection.load(documents), ["a.mov","b.mov"].contains(s.slot) else { return }
        if active?.slot == s.slot && active?.file == s.file { incoming = nil }
        else {
            if incoming?.slot != s.slot || incoming?.file != s.file {
                let clip = Clip(s)
                incoming = clip
                DispatchQueue.main.asyncAfter(deadline:.now()+5) { [weak self,weak clip] in
                    guard let self, let clip, self.incoming === clip else { return }
                    self.incoming = nil
                    extensionLog("load failed \(clip.player.error?.localizedDescription ?? "timeout")")
                    for surface in self.surfaces.values { surface.finish(false) }
                }
            }
            guard let next = incoming else { return }
            attach(next,s)
            guard next.outputs.values.allSatisfy({ $0.layer.isReadyForDisplay }) else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            active = next
            incoming = nil
            CATransaction.commit()
            extensionLog("ready \(s.slot) outputs=\(surfaces.count)")
        }
        guard let clip = active else { return }
        attach(clip,s)
        let battery = FileManager.default.fileExists(atPath: documents.appendingPathComponent("frame-power-battery").path)
        let rate: Float = s.policy.holds(onBattery: battery) ? 0 : min(2,max(0.25,s.speed))
        if clip.player.rate != rate {
            if rate == 0 { clip.player.pause() } else { clip.player.playImmediately(atRate: rate) }
            extensionLog("rate=\(rate) time=\(clip.player.currentTime().seconds)")
        }
        let ids = surfaces.values.map { $0.context.contextId }.sorted().map(String.init).joined(separator:",")
        let receipt = "\(getpid()) \(ids) \(s.token) \(s.slot) \(rate)"
        if publishedToken != s.token { publishedToken = s.token; SettingsPush.libraryDidChange() }
        let file = documents.appendingPathComponent("active")
        let data = Data(receipt.utf8)
        if surfaces.keys.contains(where:{ !$0.preview && clip.outputs[$0]?.layer.isReadyForDisplay == true }),
           (try? Data(contentsOf:file)) != data { try? data.write(to:file,options:.atomic) }
        for (key,surface) in surfaces where clip.outputs[key]?.layer.isReadyForDisplay == true {
            clip.outputs[key]?.ready = nil
            surface.finish(true)
        }
    }
}

private func field(_ name: String, _ value: Any, _ depth: Int = 0) -> Any? {
    guard depth < 5 else { return nil }
    for child in Mirror(reflecting:value).children {
        if child.label == name { return child.value }
        if let match = field(name,child.value,depth+1) { return match }
    }
    return nil
}

final class WallpaperXPCHandler: NSObject, WallpaperExtensionXPCProtocol {
    var agentProxy: (any WallpaperExtensionProxyXPCProtocol)?
    func acquire(withId id: Any?, request: Any?, reply: @escaping @Sendable (Any?, Error?) -> Void) {
        let size = request.flatMap { field("size",$0) as? CGSize } ?? CGSize(width:1470,height:956)
        let preview = request.flatMap { field("isPreview",$0) as? Bool } ?? false
        let display = request.flatMap { field("directDisplayID",$0) as? UInt32 } ?? 0
        let key = ScreenKey(display:display,preview:preview,size:size)
        let uuid = extractWallpaperUUID(fromID:id)
        let data = request.flatMap { field("descriptor",$0) }.flatMap { field("configuration",$0) as? Data }
        let choice = data.flatMap { String(data:$0,encoding:.utf8) }
        DispatchQueue.main.async {
            if !preview, let choice {
                do { try activateCard(choice) }
                catch { extensionLog("gallery failed \(error)"); reply(nil,error); return }
            }
            Engine.shared.acquire(key,id:uuid,size:size,reply:reply)
        }
    }
    func update(withId id: Any?, request: Any?, reply: @escaping @Sendable (Error?) -> Void) {
        let mode = request.flatMap { field("presentationMode",$0) }.map { String(describing:$0) } ?? "-"
        DispatchQueue.main.async {
            extensionLog("mode=\(mode) time=\(Engine.shared.active?.player.currentTime().seconds ?? -1)")
            reply(nil)
        }
    }
    func invalidate(withId id: Any?, reply: @escaping @Sendable (Error?) -> Void) {
        if let uuid = extractWallpaperUUID(fromID:id) {
            DispatchQueue.main.async { Engine.shared.invalidate(uuid) }
        }
        reply(nil)
    }
    func snapshot(withId id: Any?, reply: @escaping @Sendable (Any?, Error?) -> Void) { reply(nil,nil) }
}
