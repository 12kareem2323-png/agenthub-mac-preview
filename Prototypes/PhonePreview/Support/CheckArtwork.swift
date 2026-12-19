import Foundation
import CoreGraphics
import ImageIO

// Xcode can store this PNG as optimised CgBI with alpha. Compare rendered
// sRGB pixels, rather than requiring identical container bytes.
enum ArtworkError:Error { case invalidImage, mismatch }
func rendered(_ path:String) throws -> Data {
    let url = URL(fileURLWithPath:path)
    guard let source = CGImageSourceCreateWithURL(url as CFURL,nil),
          let image = CGImageSourceCreateImageAtIndex(source,0,nil),
          image.width == 2400, image.height == 640,
          let space = CGColorSpace(name:CGColorSpace.sRGB),
          let canvas = CGContext(data:nil,width:image.width,height:image.height,
                                 bitsPerComponent:8,bytesPerRow:image.width * 4,
                                 space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)
    else { throw ArtworkError.invalidImage }
    canvas.interpolationQuality = .none
    canvas.draw(image,in:CGRect(x:0,y:0,width:image.width,height:image.height))
    guard let bytes = canvas.data else { throw ArtworkError.invalidImage }
    return Data(bytes:bytes,count:canvas.bytesPerRow * canvas.height)
}
guard CommandLine.arguments.count == 3,
      try rendered(CommandLine.arguments[1]) == rendered(CommandLine.arguments[2]) else {
    throw ArtworkError.mismatch
}
print("PASS Source and bundled artwork have identical 2400 by 640 sRGB pixels")
