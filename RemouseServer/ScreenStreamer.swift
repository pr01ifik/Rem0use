import Foundation
import ScreenCaptureKit
import CoreImage
import CoreMedia

/// Captures the main display and hands out small JPEG frames.
final class ScreenStreamer: NSObject, SCStreamOutput, SCStreamDelegate {
    var onFrame: ((Data) -> Void)?
    var onError: ((String) -> Void)?
    private var stream: SCStream?
    private let ci = CIContext()
    private var quality = 0.45
    private let queue = DispatchQueue(label: "rem0use.screen")
    private var frameCount = 0

    func start(width: Int, fps: Int, quality: Double) async -> CGSize? {
        await stop()
        self.quality = quality
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            guard let display = content.displays.first(where: { $0.displayID == CGMainDisplayID() }) ?? content.displays.first else { return nil }
            let cfg = SCStreamConfiguration()
            let ratio = Double(display.height) / Double(display.width)
            cfg.width = width
            cfg.height = Int(Double(width) * ratio)
            cfg.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(max(fps, 1)))
            cfg.pixelFormat = kCVPixelFormatType_32BGRA
            cfg.showsCursor = true
            cfg.queueDepth = 3
            let filter = SCContentFilter(display: display, excludingWindows: [])
            let s = SCStream(filter: filter, configuration: cfg, delegate: self)
            try s.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
            try await s.startCapture()
            stream = s
            return CGSize(width: display.width, height: display.height)
        } catch {
            onError?(String(localized: "Capture d'écran impossible : autorise l'enregistrement de l'écran dans Réglages Système. (\(error.localizedDescription))"))
            return nil
        }
    }

    func stop() async {
        let s = stream
        stream = nil
        try? await s?.stopCapture()
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sb: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, sb.isValid, let pixels = CMSampleBufferGetImageBuffer(sb) else { return }
        // Skip only frames explicitly flagged as incomplete (idle / blank).
        if let info = CMSampleBufferGetSampleAttachmentsArray(sb, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
           let raw = info.first?[.status] as? Int, let status = SCFrameStatus(rawValue: raw), status != .complete { return }
        let image = CIImage(cvPixelBuffer: pixels)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let jpeg = ci.jpegRepresentation(of: image, colorSpace: space,
                    options: [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: quality]) else { return }
        frameCount += 1
        if frameCount % 20 == 1 { debugLog("capture frame \(frameCount): \(jpeg.count) bytes") }
        onFrame?(jpeg)
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        onError?(String(localized: "Capture arrêtée : \(error.localizedDescription)"))
    }
}

func debugLog(_ message: String) {
    let line = "\(Date()) \(message)\n"
    if let h = FileHandle(forWritingAtPath: "/tmp/rem0use-debug.log") { h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close() }
    else { try? line.write(toFile: "/tmp/rem0use-debug.log", atomically: false, encoding: .utf8) }
}
