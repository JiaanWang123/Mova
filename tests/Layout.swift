import SwiftUI
import AppKit

@main struct LayoutTest {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let host = NSHostingController(rootView:Studio())
        host.sizingOptions = []
        let window = NSWindow(contentViewController:host)
        window.styleMask = [.titled,.closable,.resizable]
        window.appearance = NSAppearance(named:.darkAqua)
        window.orderBack(nil)
        for (w,h) in [(960,620),(680,460),(580,360),(1100,430)] {
            window.setContentSize(NSSize(width:w,height:h))
            RunLoop.main.run(until:Date().addingTimeInterval(0.55))
            let view = host.view
            view.layoutSubtreeIfNeeded()
            precondition(view.bounds.size == NSSize(width:w,height:h))
            print(w,h,view.bounds)
            guard let rep = view.bitmapImageRepForCachingDisplay(in:view.bounds) else {fatalError()}
            view.cacheDisplay(in:view.bounds,to:rep)
            try! rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:".build/layout-\(w).png"))
        }
        window.orderOut(nil)
    }
}
