import AppKit
import IOKit.ps

func battery() -> Bool? {
    guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
          let power = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() else { return nil }
    switch power as String {
        case "Battery Power": return true
        case "AC Power": return false
        default: return nil
    }
}
import IOKit.pwr_mgt

// Keep the login window visible without faking input or changing authentication.
final class LockedDisplay {
    private var assertion: IOPMAssertionID = 0
    private(set) var locked = false
    private(set) var batteryDeadline: TimeInterval?
    private var batteryMode: Bool?
    private let limit: TimeInterval
    private let test: Bool
    init(limit: TimeInterval = 600, test: Bool = false) {
        self.limit = limit
        self.test = test
    }
    var active: Bool { assertion != 0 }
    func release() {
        if assertion != 0 {
            IOPMAssertionRelease(assertion)
            assertion = 0
        }
    }
    func refresh(locked newLock: Bool? = nil, power: Bool? = battery(), now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        if let value = newLock { locked = value }
        guard locked, let onBattery = power else {
            release()
            batteryMode = nil
            batteryDeadline = nil
            return
        }
        if batteryMode != onBattery {
            release()
            batteryMode = onBattery
            batteryDeadline = onBattery ? now + limit : nil
        }
        if let deadline = batteryDeadline, deadline <= now { release(); return }
        guard !active else {return}
        let remaining = batteryDeadline.map { max(0.1, $0 - now) } ?? 0
        let label = (test ? "Mova test" : "Mova locked display") + (onBattery ? " - battery" : " - AC")
        var id: IOPMAssertionID = 0
        let result = IOPMAssertionCreateWithDescription(
            kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString, label as CFString,
            nil, nil, nil, remaining, kIOPMAssertionTimeoutActionRelease as CFString, &id)
        if result == kIOReturnSuccess { assertion = id }
        else { NSLog("Mova: display assertion failed %d", result) }
    }
    deinit { release() }
}
func sessionLocked() -> Bool? {
    guard let session = CGSessionCopyCurrentDictionary() as? [String:Any] else {return nil}
    return (session["CGSSessionScreenIsLocked"] as? Bool) ?? false
}
if CommandLine.arguments.contains("--display-test") {
    let d=LockedDisplay(test:true)
    d.refresh(locked:false,power:false,now:0); precondition(!d.active)
    d.refresh(locked:true,power:false,now:1); precondition(d.active && d.batteryDeadline == nil)
    sleep(6)
    d.refresh(power:true,now:8); precondition(d.active && d.batteryDeadline == 608)
    d.refresh(power:true,now:570); precondition(d.batteryDeadline == 608)
    sleep(3)
    d.refresh(power:true,now:608); precondition(!d.active)
    d.refresh(power:true,now:609); precondition(!d.active)
    d.refresh(power:false,now:610); precondition(d.active && d.batteryDeadline == nil)
    d.refresh(locked:false,power:false,now:611); precondition(!d.active)
    d.refresh(locked:true,power:true,now:620); precondition(d.batteryDeadline == 1220)
    d.refresh(power:nil); precondition(!d.active)
    print("Display simulation OK, real session locked:",sessionLocked() as Any)
    exit(0)
}
let display = LockedDisplay()
let signalURL = try Backend.load().documents.appendingPathComponent("frame-power-battery")
func signalPlayback() {
    guard let state = battery(), state != FileManager.default.fileExists(atPath:signalURL.path) else { return }
    do {
        if state { try Data().write(to:signalURL, options:.atomic) }
        else { try FileManager.default.removeItem(at:signalURL) }
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName("local.frame-power.changed" as CFString),nil,nil,true)
    } catch { NSLog("Mova: %@",error.localizedDescription) }
}
let notices = DistributedNotificationCenter.default()
let lockToken = notices.addObserver(forName:Notification.Name("com.apple.screenIsLocked"),object:nil,queue:.main) { _ in
    display.refresh(locked:true)
    signalPlayback()
}
let unlockToken = notices.addObserver(forName:Notification.Name("com.apple.screenIsUnlocked"),object:nil,queue:.main) { _ in
    display.refresh(locked:false)
    signalPlayback()
}
display.refresh(locked:sessionLocked())

func refreshPower() {
    display.refresh()
    signalPlayback()
}
let wake = NSWorkspace.shared.notificationCenter.addObserver(forName:NSWorkspace.didWakeNotification,object:nil,queue:.main) { _ in
    display.refresh(locked:sessionLocked())
    signalPlayback()
}
guard let source = IOPSNotificationCreateRunLoopSource({ _ in refreshPower() }, nil)?.takeRetainedValue() else {exit(1)}
CFRunLoopAddSource(CFRunLoopGetMain(),source,.commonModes)
refreshPower()
RunLoop.main.run()
