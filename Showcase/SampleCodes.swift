// A Mac-only publishing tool. Use the same ProjectNames format as both apps.
// Visitors receive fixed, pre-checked pictures. No browser encoder or camera.
import Foundation
import CoreImage
import CoreImage.CIFilterBuiltins
import ImageIO
import Vision

@main
struct SampleCodes {
    enum Problem: Error { case usage, invalidSelection, rendering, mismatch(String) }

    static func main() throws {
        let args = CommandLine.arguments
        guard args.count == 3, ["--generate", "--verify"].contains(args[1]) else { throw Problem.usage }
        let folder = URL(fileURLWithPath:args[2],isDirectory:true)
        let samples = ["Wallet Studio", "Atlas Studio", "Beacon API"]
        let context = CIContext(options:[.useSoftwareRenderer:true,.cacheIntermediates:false])
        for mask in 1...7 {
            let names = samples.indices.filter { mask & (1 << $0) != 0 }.map { samples[$0] }
            guard let text = ProjectNames.code(for:names) else { throw Problem.invalidSelection }
            let file = folder.appendingPathComponent("sample-\(mask).png")
            if args[1] == "--generate" {
                let filter = CIFilter.qrCodeGenerator()
                filter.message = Data(text.utf8)
                filter.correctionLevel = "M"
                guard let qr = filter.outputImage else { throw Problem.rendering }
                let paper = CIImage(color:.white).cropped(to:qr.extent.insetBy(dx:-4,dy:-4))
                let image = qr.composited(over:paper).transformed(by:CGAffineTransform(scaleX:12,y:12))
                guard let bytes = context.pngRepresentation(of:image,format:.RGBA8,
                      colorSpace:CGColorSpaceCreateDeviceRGB()) else { throw Problem.rendering }
                try bytes.write(to:file,options:.withoutOverwriting)
            }
            let scan = VNDetectBarcodesRequest()
            scan.symbologies = [.qr]
            try VNImageRequestHandler(url:file,options:[:]).perform([scan])
            guard let results = scan.results, results.count == 1,
                  let decoded = results.first?.payloadStringValue,
                  decoded.utf8.elementsEqual(text.utf8),
                  try ProjectNames.readCode(decoded,existing:[]) == names else {
                throw Problem.mismatch(file.lastPathComponent)
            }
            print("PASS",file.lastPathComponent,"Apple Vision and ProjectNames",names.joined(separator:" / "))
        }
    }
}
