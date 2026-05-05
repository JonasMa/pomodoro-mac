import AppKit
import Foundation

func diagLog(_ message: String) {
    let line = "[\(Date())] \(message)\n"
    let path = "/tmp/pomodoro.log"
    if let data = line.data(using: .utf8) {
        if let fh = FileHandle(forWritingAtPath: path) {
            fh.seekToEndOfFile()
            fh.write(data)
            try? fh.close()
        } else {
            try? data.write(to: URL(fileURLWithPath: path))
        }
    }
    NSLog("%@", message)
}

@main
enum PomodoroApp {
    private static let delegate = AppDelegate()

    static func main() {
        diagLog("Pomodoro: main() entered")
        let app = NSApplication.shared
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        diagLog("Pomodoro: about to call app.run()")
        app.run()
        diagLog("Pomodoro: app.run() returned")
    }
}
