import CoreGraphics
import Foundation

// Logs every transition of the session modifier state with durations.
// No TCC permission needed. Writes to /tmp/flagmon/log.txt as it goes.
let seconds = Double(CommandLine.arguments.dropFirst().first ?? "900") ?? 900
let path = "/tmp/flagmon/log.txt"
try? "".write(toFile: path, atomically: true, encoding: .utf8)
let handle = FileHandle(forWritingAtPath: path)
func emit(_ line: String) {
    handle?.write((line + "\n").data(using: .utf8)!)
    handle?.synchronizeFile()
}
let start = Date()
var wasDown = false
var downAt: Date?
var holds: [Double] = []
emit("START \(Date()) window=\(Int(seconds))s")
let deadline = start.addingTimeInterval(seconds)
while Date() < deadline {
    let cmd = CGEventSource.flagsState(.combinedSessionState).contains(.maskCommand)
    let now = Date()
    if cmd != wasDown {
        let t = String(format: "%.2f", now.timeIntervalSince(start))
        if cmd {
            downAt = now
            emit("CMD_DOWN  +\(t)s")
        } else {
            let d = now.timeIntervalSince(downAt ?? now)
            holds.append(d)
            emit("CMD_UP    +\(t)s  held \(String(format: "%.2f", d))s")
            downAt = nil
        }
        wasDown = cmd
    }
    usleep(20_000)
}
let longest = holds.max() ?? 0
emit("END holds=\(holds.count) longest=\(String(format: "%.2f", longest))s")
