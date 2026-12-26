// Temporary: runs one binary and prints what each step costs. drive <binary> <label> <mode: app|poc> [dump dir]
import Foundation
import IOKit

let timebase: Double = { var i = mach_timebase_info(); mach_timebase_info(&i); return Double(i.numer) / Double(i.denom) }()
func gpu(_ pid: pid_t) -> Double {
    let accelerator = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOAccelerator"))
    defer { IOObjectRelease(accelerator) }
    var it: io_iterator_t = 0
    guard IORegistryEntryCreateIterator(accelerator, kIOServicePlane, IOOptionBits(kIORegistryIterateRecursively), &it) == KERN_SUCCESS else { return 0 }
    defer { IOObjectRelease(it) }
    var total = 0.0
    while case let c = IOIteratorNext(it), c != 0 {
        defer { IOObjectRelease(c) }
        var props: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(c, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS, let d = props?.takeRetainedValue() as? [String: Any],
              let who = d["IOUserClientCreator"] as? String, who.hasPrefix("pid \(pid),") else { continue }
        for u in d["AppUsage"] as? [[String: Any]] ?? [] { total += Double((u["accumulatedGPUTime"] as? NSNumber)?.uint64Value ?? 0) / 1e6 }
    }
    return total
}
struct S { var t = Date(), cpu = 0.0, ram = 0.0, peak = 0.0, wake = 0.0, gpu = 0.0 }
let args = CommandLine.arguments
let app = Process()
app.executableURL = URL(fileURLWithPath: args[1])
app.arguments = ["--bench"]
let input = Pipe(), output = Pipe()
app.standardInput = input
app.standardOutput = output
func sample() -> S {
    var info = rusage_info_v6()
    _ = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(app.processIdentifier, RUSAGE_INFO_V6, $0) } }
    return S(t: Date(), cpu: Double(info.ri_user_time + info.ri_system_time) * timebase / 1e6, ram: Double(info.ri_phys_footprint) / 1_048_576,
             peak: Double(info.ri_lifetime_max_phys_footprint) / 1_048_576, wake: Double(info.ri_interrupt_wkups + info.ri_pkg_idle_wkups), gpu: gpu(app.processIdentifier))
}
var buffer = Data()
func line() -> String {
    while true {
        if let n = buffer.firstIndex(of: 10) { let l = String(decoding: buffer[..<n], as: UTF8.self); buffer = Data(buffer[(n + 1)...]); return l }
        let chunk = output.fileHandleForReading.availableData
        if chunk.isEmpty { return "EOF" }
        buffer += chunk
    }
}
func send(_ s: String) { input.fileHandleForWriting.write(Data((s + "\n").utf8)) }
func tool(_ cmd: String) { let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/bash"); p.arguments = ["-c", cmd]; try? p.run(); p.waitUntilExit() }
let label = args[2], dump = args.count > 3 ? args[3] : nil
try app.run()
let pid = app.processIdentifier
_ = line()
Thread.sleep(forTimeInterval: 4)
let ready = sample()
var profile: Process?
if let dump {
    let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/sample"); p.arguments = ["\(pid)", "4", "1", "-file", dump + "/\(label)-open.txt"]
    p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
    try? p.run(); Thread.sleep(forTimeInterval: 1.5); profile = p
}
send("show"); _ = line()
Thread.sleep(forTimeInterval: 6)
profile?.waitUntilExit()
let open = sample()
if let dump {
    tool("vmmap -summary \(pid) > \(dump)/\(label)-vmmap.txt 2>&1; footprint \(pid) > \(dump)/\(label)-footprint.txt 2>&1; heap \(pid) > \(dump)/\(label)-heap.txt 2>&1; screencapture -x \(dump)/\(label).png")
    let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/sample"); p.arguments = ["\(pid)", "10", "1", "-file", dump + "/\(label)-type.txt"]
    p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
    try? p.run(); profile = p
}
let t0 = sample()
send("type 80")
let typed = line()
let t1 = sample()
Thread.sleep(forTimeInterval: 3)
let end = sample()
profile?.waitUntilExit()
send("hide"); _ = line()
Thread.sleep(forTimeInterval: 4)
let hidden = sample()
send("show"); _ = line()
Thread.sleep(forTimeInterval: 3)
let again = sample()
let chars = typed.split(separator: " ").first { $0.hasPrefix("chars=") }.flatMap { Double($0.dropFirst(6)) } ?? 1
func f(_ v: Double, _ d: Int = 1) -> String { String(format: "%.\(d)f", v) }
print("LAB | \(label) | launch \(f(ready.cpu)) ms \(f(ready.ram)) MB | open \(f(open.cpu - ready.cpu)) ms gpu \(f(open.gpu - ready.gpu)) \(f(open.ram)) MB | type \(f((t1.cpu - t0.cpu) / (t1.t.timeIntervalSince(t0.t)) / 10, 2)) % \(f((t1.cpu - t0.cpu) / chars, 2)) ms/key gpu \(f(t1.gpu - t0.gpu)) wake \(f((t1.wake - t0.wake) / t1.t.timeIntervalSince(t0.t))) | results \(f(end.cpu - t1.cpu)) ms \(f(end.ram)) MB | hidden \(f(hidden.ram)) MB | again \(f(again.cpu - hidden.cpu)) ms \(f(again.ram)) MB | peak \(f(again.peak)) | \(typed)")
input.fileHandleForWriting.closeFile()
Thread.sleep(forTimeInterval: 0.5)
app.terminate()
