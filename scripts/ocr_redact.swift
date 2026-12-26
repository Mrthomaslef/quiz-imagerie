import Foundation
import Vision
import AppKit

// Usage: swift scripts/ocr_redact.swift <image_path>
let args = CommandLine.arguments
guard args.count > 1 else { exit(1) }
let imagePath = args[1]

guard let nsImage = NSImage(contentsOfFile: imagePath),
      let cgImage = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    exit(1)
}

var boxes: [[String: Double]] = []

func collect(_ image: CGImage, border: Double) {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.usesLanguageCorrection = false
    try? VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
    let fullW = Double(image.width), fullH = Double(image.height)
    let srcW = fullW - 2 * border, srcH = fullH - 2 * border
    for obs in request.results ?? [] where obs.topCandidates(1).first != nil {
        let bb = obs.boundingBox
        // Retour aux proportions de l'image d'origine (sans la bordure ajoutée)
        let x0 = max(0, (Double(bb.minX) * fullW - border) / srcW)
        let y0 = max(0, ((1 - Double(bb.maxY)) * fullH - border) / srcH)
        let x1 = min(1, (Double(bb.maxX) * fullW - border) / srcW)
        let y1 = min(1, ((1 - Double(bb.minY)) * fullH - border) / srcH)
        if x1 > x0 && y1 > y0 {
            boxes.append(["x": x0, "y": y0, "w": x1 - x0, "h": y1 - y0])
        }
    }
}

collect(cgImage, border: 0)

// Second passage agrandi, avec bordure noire : retrouve les textes petits ou coupés par le bord
let scale = 3, border = 60
if let ctx = CGContext(data: nil, width: cgImage.width * scale + 2 * border, height: cgImage.height * scale + 2 * border,
                       bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) {
    ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: ctx.width, height: ctx.height))
    ctx.interpolationQuality = .high
    ctx.draw(cgImage, in: CGRect(x: border, y: border, width: cgImage.width * scale, height: cgImage.height * scale))
    if let bigger = ctx.makeImage() { collect(bigger, border: Double(border)) }
}

if let data = try? JSONSerialization.data(withJSONObject: boxes, options: []),
   let str = String(data: data, encoding: .utf8) {
    print(str)
}
