// Temporary: compares two pictures. compare <a.png> <b.png> [crops prefix]
import AppKit
func load(_ p: String) -> (Int, Int, [UInt8])? {
    guard let i = NSImage(contentsOfFile: p)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
    var px = [UInt8](repeating: 0, count: i.width * i.height * 4)
    let c = CGContext(data: &px, width: i.width, height: i.height, bitsPerComponent: 8, bytesPerRow: i.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.draw(i, in: CGRect(x: 0, y: 0, width: i.width, height: i.height))
    return (i.width, i.height, px)
}
let a = CommandLine.arguments
guard let x = load(a[1]), let y = load(a[2]) else { print("LAB missing \(a[1]) \(a[2])"); exit(0) }
guard x.0 == y.0, x.1 == y.1 else { print("LAB size \(x.0)x\(x.1) \(y.0)x\(y.1)"); exit(0) }
var rows = [Int: (n: Int, big: Int, x0: Int, x1: Int)]()
var over = [0, 0, 0], big = 0
for i in 0..<(x.0 * x.1) {
    let d = (0..<4).map { abs(Int(x.2[i * 4 + $0]) - Int(y.2[i * 4 + $0])) }.max()!
    big = max(big, d)
    if d > 2 { over[0] += 1 }
    if d > 16 { over[1] += 1 }
    if d > 64 { over[2] += 1 }
    if d > 8 {
        let band = i / x.0 / 20, col = i % x.0
        var r = rows[band] ?? (0, 0, .max, 0)
        r = (r.n + 1, max(r.big, d), min(r.x0, col), max(r.x1, col))
        rows[band] = r
    }
}
print("LAB diff \((a[2] as NSString).lastPathComponent) \(x.0)x\(x.1) >2: \(over[0]) >16: \(over[1]) >64: \(over[2]) max \(big) | " +
      rows.sorted { $0.key < $1.key }.map { "y\($0.key * 20): \($0.value.n)/\($0.value.big) x\($0.value.x0)-\($0.value.x1)" }.joined(separator: "; "))
