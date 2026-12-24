import Carbon
import Foundation
import AppKit

func selectABC() {
    let sources = TISCreateInputSourceList(nil, false).takeRetainedValue() as! [TISInputSource]
    for source in sources {
        guard let pointer = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else { continue }
        let identifier = Unmanaged<CFString>.fromOpaque(pointer).takeUnretainedValue() as String
        if identifier == "com.apple.keylayout.ABC" {
            _ = TISSelectInputSource(source)
            return
        }
    }
}

func isMirror(_ app: NSRunningApplication) -> Bool {
    app.executableURL?.path == "/opt/homebrew/bin/scrcpy" || app.localizedName == "scrcpy"
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)

selectABC()
let center = NSWorkspace.shared.notificationCenter
let observer = center.addObserver(
    forName: NSWorkspace.didActivateApplicationNotification,
    object: nil,
    queue: .main
) { notification in
    guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
          isMirror(app) else { return }
    selectABC()
}

withExtendedLifetime(observer) {
    app.run()
}
