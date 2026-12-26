// Temporary: photographs the card of a build in fixed states. shots <binary> <out prefix>
import CoreGraphics
import Foundation
let args = CommandLine.arguments
if ProcessInfo.processInfo.environment["LAB2X"] != nil {
    let modes = CGDisplayCopyAllDisplayModes(CGMainDisplayID(), [kCGDisplayShowDuplicateLowResolutionModes: true] as CFDictionary) as? [CGDisplayMode] ?? []
    if let mode = modes.filter({ $0.pixelWidth == 2 * $0.width && $0.width >= 800 && $0.height >= 600 }).min(by: { $0.width < $1.width }) {
        print("LAB 2x mode", mode.width, mode.height, CGDisplaySetDisplayMode(CGMainDisplayID(), mode, nil).rawValue)
        Thread.sleep(forTimeInterval: 3)
    } else { print("LAB no 2x mode among", modes.map { "\($0.width)x\($0.height)/\($0.pixelWidth)" }) }
}
let app = Process()
app.executableURL = URL(fileURLWithPath: args[1])
app.arguments = ["--bench"]
let input = Pipe(), output = Pipe()
app.standardInput = input
app.standardOutput = output
var buffer = Data()
func line() -> String {
    while true {
        if let n = buffer.firstIndex(of: 10) { let l = String(decoding: buffer[..<n], as: UTF8.self); buffer = Data(buffer[(n + 1)...]); return l }
        let chunk = output.fileHandleForReading.availableData
        if chunk.isEmpty { return "EOF" }
        buffer += chunk
    }
}
func send(_ s: String) -> String { input.fileHandleForWriting.write(Data((s + "\n").utf8)); return line() }
func sh(_ c: String) { let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/bash"); p.arguments = ["-c", c]; try? p.run(); p.waitUntilExit() }
try app.run()
_ = line()
_ = send("show")
Thread.sleep(forTimeInterval: 2)
for (name, commands) in [("start", ["new"]), ("typed", ["put 60"]), ("wrong", ["new", "put 60 x"]), ("far", ["new", "put 130"]), ("result", ["new", "put 999"]), ("ghost", ["new", "put 60"])] {
    for c in commands { _ = send(c) }
    Thread.sleep(forTimeInterval: 1.4)
    let w = send("window")
    print("LAB shot \(name) \(w)")
    sh("screencapture -x -o -l\(w.split(separator: " ")[1]) \(args[2])-\(name).png")
}
input.fileHandleForWriting.closeFile()
Thread.sleep(forTimeInterval: 0.5)
app.terminate()
