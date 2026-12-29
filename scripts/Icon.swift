import SwiftUI
import AppKit

@main enum Icon {
    static func entry(_ type: String, _ bytes: Data) -> Data {
        var total = UInt32(bytes.count + 8).bigEndian
        return Data(type.utf8) + withUnsafeBytes(of: &total) { Data($0) } + bytes
    }

    @MainActor static func main() throws {
        var body = Data()
        for (type, pixels) in [("icp4", 16), ("icp5", 32), ("icp6", 64), ("ic07", 128),
                               ("ic08", 256), ("ic09", 512), ("ic10", 1024), ("ic11", 32),
                               ("ic12", 64), ("ic13", 256), ("ic14", 512)] {
            let n = CGFloat(pixels)
            let image = AppMark(size: n * 0.83).frame(width: n, height: n)
            let renderer = ImageRenderer(content: image)
            renderer.scale = 1
            guard let cg = renderer.cgImage,
                  let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) else {
                throw CocoaError(.fileWriteUnknown)
            }
            body.append(entry(type, png))
        }
        try entry("icns", body).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
    }
}
