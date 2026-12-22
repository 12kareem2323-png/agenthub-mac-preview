// Run on the Mac after check-layout.sh. Read exported XCTest results only.
// Decode with the recorded orientation because landscape PNGs can have a
// portrait pixel buffer and an EXIF rotation. Never print paths or device IDs.
import Foundation
import ImageIO
import CoreGraphics

struct TestResult: Decodable {
    struct Attachment: Decodable {
        let deviceId: String
        let exportedFileName: String
        let suggestedHumanReadableName: String
        let isAssociatedWithFailure: Bool
    }
    let testIdentifier: String
    let attachments: [Attachment]
}

enum Failure: Error {
    case usage, wrongRun, wrongCase, unexpectedLink, incomplete, badAttachment, image, orientation, empty, inconsistentSize
}

func inspect(_ url: URL, landscape: Bool) throws -> [Int] {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          CGImageSourceGetType(source) as String? == "public.png",
          CGImageSourceGetCount(source) == 1,
          let values = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any],
          let w = values[kCGImagePropertyPixelWidth as String] as? Int,
          let h = values[kCGImagePropertyPixelHeight as String] as? Int,
          (480...6000).contains(w), (480...6000).contains(h) else { throw Failure.image }
    let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                     kCGImageSourceCreateThumbnailWithTransform: true,
                                     kCGImageSourceThumbnailMaxPixelSize: 180]
    guard let view = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
          CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete else { throw Failure.image }
    guard (view.width > view.height) == landscape, view.width != view.height else { throw Failure.orientation }
    let size = view.width * view.height
    var gray = [UInt8](repeating: 0, count: size)
    try gray.withUnsafeMutableBytes { pixels in
        guard let context = CGContext(data: pixels.baseAddress, width: view.width, height: view.height,
             bitsPerComponent: 8, bytesPerRow: view.width, space: CGColorSpaceCreateDeviceGray(),
             bitmapInfo: CGImageAlphaInfo.none.rawValue) else { throw Failure.image }
        context.draw(view, in: CGRect(x: 0, y: 0, width: view.width, height: view.height))
    }
    // A solid privacy cover or corrupt export is not evidence of an editor.
    let low = Int(gray.min() ?? 0)
    let high = Int(gray.max() ?? 0)
    guard high - low > 40, gray.lazy.filter({ Int($0) > low + 18 }).prefix(40).count == 40,
          gray.lazy.filter({ Int($0) < high - 18 }).prefix(40).count == 40 else { throw Failure.empty }
    return [w,h].sorted()
}

func check() throws {
    let args = CommandLine.arguments
    guard args.count == 4, ["phone", "ipad"].contains(args[2]), let device = UUID(uuidString: args[3]) else {
        throw Failure.usage
    }
    let root = URL(fileURLWithPath: args[1], isDirectory: true).resolvingSymlinksInPath()
    let suite = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../LayoutTests/LayoutChecks.swift").standardizedFileURL
    let source = try String(contentsOf: suite, encoding: .utf8)
    let labels = source.matches(of: #/frame\("([A-Za-z0-9]+)"\)/#).map { String($0.output.1) }
    var expected = Set(labels)
    guard !expected.isEmpty, expected.count == labels.count else { throw Failure.incomplete }
    if args[2] == "phone" { expected.subtract(["Focus", "FilteredDetail"]) }
    let wanted = Set(source.matches(of: #/func (test[A-Za-z0-9]+)\(\)/#).map { String($0.output.1) })
    var seen = Set<String>()
    var files = Set<String>()
    var cases = Set<String>()
    var size: [Int]?
    for folder in try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) {
        let attachments = folder.appendingPathComponent("attachments", isDirectory: true)
        let manifest = attachments.appendingPathComponent("manifest.json")
        guard FileManager.default.fileExists(atPath: manifest.path) else { continue }
        for item in [folder, attachments, manifest] {
            guard try item.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink == false else {
                throw Failure.unexpectedLink
            }
        }
        let results = try JSONDecoder().decode([TestResult].self, from: Data(contentsOf: manifest))
        for test in results {
            guard let match = test.testIdentifier.wholeMatch(of: #/LayoutChecks\/(test[A-Za-z0-9]+)\(\)/#),
                  cases.insert(String(match.output.1)).inserted else { throw Failure.wrongCase }
            for item in test.attachments {
                guard UUID(uuidString: item.deviceId) == device, !item.isAssociatedWithFailure else { throw Failure.wrongRun }
                let file = item.exportedFileName
                guard file.hasSuffix(".png") else { continue }
                guard UUID(uuidString: String(file.dropLast(4))) != nil, files.insert(file).inserted,
                      let first = item.suggestedHumanReadableName.split(separator: "_").first,
                      expected.contains(String(first)), seen.insert(String(first)).inserted else { throw Failure.badAttachment }
                let path = attachments.appendingPathComponent(file)
                guard try path.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink == false else {
                    throw Failure.unexpectedLink
                }
                let pixels = try inspect(path, landscape: first.hasSuffix("Landscape"))
                if let size, pixels != size { throw Failure.inconsistentSize }
                size = pixels
            }
        }
    }
    guard cases == wanted, seen == expected, let size else { throw Failure.incomplete }
    print("PASS",args[2],cases.count,"cases,",seen.count,"PNG captures at",size[0],"by",size[1],
          "including two landscape views. Visual review is separate.")
}

do {
    try check()
} catch let failure as Failure {
    print("Check the exported results and arguments.", failure)
    exit(1)
} catch {
    print("Could not read the test source or exported results.")
    exit(1)
}
