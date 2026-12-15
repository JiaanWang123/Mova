import AppKit
import CryptoKit

let windows = CGWindowListCopyWindowInfo(.optionAll, 0) as! [[String:Any]]
let host = CommandLine.arguments[1]
for w in windows where w["kCGWindowOwnerName"] as? String == host {
    if let layer = w["kCGWindowLayer"] as? Int, layer < -2_000_000_000 {
        print("Unexpected host desktop window", w["kCGWindowNumber"]!, "visible", w["kCGWindowIsOnscreen"] ?? false)
        exit(1)
    }
}
if CommandLine.arguments.count == 2 { print("No host desktop window"); exit(0) }
if let session = CGSessionCopyCurrentDictionary() as? [String:Any],
   session["CGSSessionScreenIsLocked"] as? Bool == true {
    print("Unlock the desktop before sampling")
    exit(2)
}
// Only sample the system desktop background, never a foreground window.
let wallpapers = windows.filter {
    $0["kCGWindowOwnerName"] as? String == "WindowManager" &&
    $0["kCGWindowLayer"] as? Int == Int(CGWindowLevelForKey(.desktopWindow)) - 1 &&
    $0["kCGWindowIsOnscreen"] as? Bool == true
}
guard !wallpapers.isEmpty else { print("No visible system wallpaper"); exit(2) }
for w in wallpapers {
func capture() throws {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
    defer { try? FileManager.default.removeItem(at: file) }
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    task.arguments = ["-x","-o","-l\(w["kCGWindowNumber"]!)",file.path]
    try task.run()
    task.waitUntilExit()
    guard task.terminationStatus == 0, let image = NSBitmapImageRep(data:try Data(contentsOf:file))?.cgImage,
          let c = CGContext(data:nil,width:256,height:144,bitsPerComponent:8,bytesPerRow:256,
                            space:CGColorSpaceCreateDeviceGray(),bitmapInfo:0) else { throw CocoaError(.fileReadUnknown) }
    c.draw(image,in:CGRect(x:0,y:0,width:256,height:144))
    let pixels = Data(bytes:c.data!,count:256*144)
    print(w["kCGWindowNumber"]!, SHA256.hash(data:pixels), "mean", pixels.reduce(0){$0+Int($1)}/pixels.count)
}
do { try capture() }
catch { print("Wallpaper unavailable:", error.localizedDescription); exit(2) }
}
