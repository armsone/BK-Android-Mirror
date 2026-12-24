import AppKit

final class Delegate: NSObject, NSApplicationDelegate {
    var child: Process?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let dir = Bundle.main.executableURL!.deletingLastPathComponent()
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/zsh")
        p.arguments = [dir.appendingPathComponent("BKAndroidMirror.sh").path]
        p.terminationHandler = { proc in
            DispatchQueue.main.async { exit(proc.terminationStatus) }
        }
        do { try p.run() } catch { exit(1) }
        child = p
        for sig in [SIGTERM, SIGINT, SIGHUP] {
            signal(sig, SIG_IGN)
            let s = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            s.setEventHandler { [weak self] in
                if let c = self?.child, c.isRunning { c.terminate() } else { exit(0) }
            }
            s.resume()
            sources.append(s)
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if let c = child, c.isRunning { c.terminate(); return .terminateCancel }
        return .terminateNow
    }
    var sources: [DispatchSourceSignal] = []
}

let app = NSApplication.shared
let delegate = Delegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
