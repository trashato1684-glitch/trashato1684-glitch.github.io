import SwiftUI
import AVFoundation

/// Vidéo de story (1080 × 1920, 10 s en boucle) : les résultats posés sur le dégradé de la carte qui bouge.
/// Le mouvement fait un aller-retour : la vidéo boucle sans à-coup dans Instagram.
enum StoryVideo {
    private static let fps: Int32 = 24
    /// Images de l'aller (le retour les rejoue à l'envers) : 121 + 119 = 240 images, soit 10 s à 24 images/s.
    private static let half = 121
    private static let width = 1080
    private static let height = 1920

    @MainActor
    static func make(sticker: AnyView, palette: CardPalette, progress: @escaping (Double) -> Void) async -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("cardeo-story.mp4")
        try? FileManager.default.removeItem(at: url)
        guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mp4) else { return nil }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height
        ])
        guard writer.canAdd(input) else { return nil }
        writer.add(input)
        guard writer.startWriting() else { return nil }
        writer.startSession(atSourceTime: .zero)

        // Aller puis retour (sans répéter les deux extrémités).
        let order = Array(0..<half) + Array((1..<(half - 1)).reversed())
        for (frame, step) in order.enumerated() {
            // Le dégradé avance deux fois plus vite que dans l'appli, pour que le mouvement se voie bien.
            let time = Double(step) / Double(fps) * 2
            let renderer = ImageRenderer(content: StoryComposite(photo: nil, sticker: sticker, palette: palette, time: time))
            renderer.scale = CGFloat(width) / StoryComposite.size.width
            renderer.isOpaque = true
            guard let image = renderer.cgImage else { continue }
            while !input.isReadyForMoreMediaData { try? await Task.sleep(for: .milliseconds(5)) }
            if let buffer = pixelBuffer(from: image, pool: adaptor.pixelBufferPool) {
                adaptor.append(buffer, withPresentationTime: CMTime(value: Int64(frame), timescale: fps))
            }
            progress(Double(frame + 1) / Double(order.count))
            await Task.yield()
        }
        input.markAsFinished()
        await writer.finishWriting()
        return writer.status == .completed ? url : nil
    }

    private static func pixelBuffer(from image: CGImage, pool: CVPixelBufferPool?) -> CVPixelBuffer? {
        var buffer: CVPixelBuffer?
        if let pool {
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
        } else {
            CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32ARGB, nil, &buffer)
        }
        guard let buffer else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: width, height: height,
                                      bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return buffer
    }
}
