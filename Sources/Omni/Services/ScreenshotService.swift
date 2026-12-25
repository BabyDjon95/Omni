import AppKit
import ScreenCaptureKit
import Vision
import CoreImage

/// Бокс для не-Sendable типов (ScreenCaptureKit / CGImage), которые
/// передаются из @MainActor в nonisolated-хелперы.
private struct UncheckedBox<T>: @unchecked Sendable {
    let value: T
}

enum ScreenshotDestination {
    case editor
    case clipboard
}

/// Захват экрана через SCScreenshotManager: весь экран или выделенная
/// область. Плюс OCR по готовому изображению.
/// Требует одноразового разрешения Screen Recording.
@MainActor
final class ScreenshotService: ObservableObject {
    @Published var capturedImage: NSImage?
    /// Кэш пикселизированных копий по размеру кубика (px).
    private var blurCache: [Int: NSImage] = [:]
    /// Растровое представление текущего кадра для пипетки и лупы.
    private var pixelRep: NSBitmapImageRep?
    private var ocrLinesCache: [OCRLine] = []
    private var ocrCacheCaptureID: UUID?
    /// Меняется при каждом новом захвате — редактор сбрасывает аннотации.
    @Published var captureID = UUID()
    /// Время последнего захвата — для карточки «Последний скриншот».
    @Published var capturedAt: Date?
    @Published var errorMessage: String?

    /// Вызывается после завершения захвата (успех или ошибка).
    /// Приложение открывает редактор только для `.editor`.
    var onCaptured: ((ScreenshotDestination) -> Void)?

    private var didRequestPermission = false

    /// Показать оверлей выделения области; после выбора — захватить её.
    func beginRegionCapture(destination: ScreenshotDestination = .editor) {
        guard ScreenRecordingPermission.isGranted else {
            if !didRequestPermission {
                didRequestPermission = true
                _ = ScreenRecordingPermission.request()
            }
            errorMessage = ScreenRecordingPermission.deniedMessage
            onCaptured?(destination)
            return
        }
        RegionSelectionController.shared.start { [weak self] rect, screen in
            // Небольшая пауза, чтобы оверлей исчез из кадра до захвата.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                Task { await self?.captureScreen(rect: rect, screen: screen, destination: destination) }
            }
        }
    }

    func captureScreen(destination: ScreenshotDestination = .editor) async {
        await captureScreen(rect: nil, screen: nil, destination: destination)
    }

    /// Захватывает экран (или его часть). rect — в координатах экрана
    /// (origin снизу-слева), screen — экран, на котором было выделение.
    func captureScreen(rect: NSRect?, screen: NSScreen?,
                       destination: ScreenshotDestination = .editor) async {
        guard ScreenRecordingPermission.isGranted else {
            if !didRequestPermission {
                didRequestPermission = true
                _ = ScreenRecordingPermission.request()
            }
            errorMessage = ScreenRecordingPermission.deniedMessage
            onCaptured?(destination)
            return
        }
        do {
            let content = try await SCShareableContent.current
            let targetDisplay: SCDisplay?
            if let screen {
                targetDisplay = display(for: screen, in: content)
            } else {
                targetDisplay = displayUnderCursor(in: content)
            }
            guard let display = targetDisplay ?? content.displays.first else {
                throw NSError(domain: "Omni", code: 1,
                              userInfo: [NSLocalizedDescriptionKey: L("Нет доступных экранов")])
            }
            let filter = SCContentFilter(display: display, excludingWindows: [])
            let config = SCStreamConfiguration()
            config.width = Int(display.width)
            config.height = Int(display.height)
            config.pixelFormat = kCVPixelFormatType_32BGRA
            // Краш-фикс: колбэк ScreenCaptureKit приходит на фоновой очереди,
            // а resume из @MainActor-продолжения роняет процесс
            // (dispatch_assert_queue). Поэтому захват — в nonisolated helper'е.
            var cgImage = try await Self.captureImage(
                filter: UncheckedBox(value: filter),
                config: UncheckedBox(value: config))

            // Кроп выделенной области (координаты NSView снизу-слева,
            // CGImage — сверху-слева).
            if let rect, let screen {
                let scaleX = CGFloat(cgImage.width) / screen.frame.width
                let scaleY = CGFloat(cgImage.height) / screen.frame.height
                let pixelRect = CGRect(
                    x: rect.minX * scaleX,
                    y: (screen.frame.height - rect.maxY) * scaleY,
                    width: rect.width * scaleX,
                    height: rect.height * scaleY
                ).integral
                if let cropped = cgImage.cropping(to: pixelRect) {
                    cgImage = cropped
                }
            }

            let image = NSImage(cgImage: cgImage,
                                size: NSSize(width: cgImage.width, height: cgImage.height))
            switch destination {
            case .clipboard:
                copyImageToClipboard(image)
            case .editor:
                capturedImage = image
                blurCache.removeAll()
                pixelRep = nil
                ocrLinesCache = []
                ocrCacheCaptureID = nil
                capturedAt = Date()
                captureID = UUID()
            }
            errorMessage = nil
        } catch {
            if !ScreenRecordingPermission.isGranted {
                errorMessage = ScreenRecordingPermission.deniedMessage
            } else {
                errorMessage = LF("Не удалось сделать скриншот: %@", error.localizedDescription)
            }
        }
        onCaptured?(destination)
    }

    /// Заменить текущий кадр после crop/rotate в редакторе, не меняя
    /// captureID (иначе редактор сбросит историю и аннотации).
    func replaceImage(_ image: NSImage) {
        capturedImage = image
        blurCache.removeAll()
        pixelRep = nil
        ocrLinesCache = []
        ocrCacheCaptureID = nil
    }

    /// OCR произвольного изображения (для индексации сохранённых скриншотов).
    static func ocrText(in image: NSImage) async -> String? {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }
        return await recognizeText(in: UncheckedBox(value: cgImage))
    }

    private func copyImageToClipboard(_ image: NSImage) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects([image])
    }

    /// Строка OCR с нормированным прямоугольником (origin сверху-слева).
    struct OCRLine: Identifiable, Sendable {
        let id = UUID()
        let text: String
        let rect: CGRect
    }

    /// Распознаёт строки с координатами — для клика по тексту в редакторе.
    func recognizeLines(in image: NSImage? = nil) async -> [OCRLine] {
        let usingCurrentImage = image == nil
        if usingCurrentImage, let cacheID = ocrCacheCaptureID, cacheID == captureID,
           !ocrLinesCache.isEmpty {
            return ocrLinesCache
        }
        guard let sourceImage = image ?? capturedImage,
              let cgImage = sourceImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return []
        }
        let lines = await Self.recognizeLines(in: UncheckedBox(value: cgImage))
        if usingCurrentImage {
            ocrLinesCache = lines
            ocrCacheCaptureID = captureID
        }
        return lines
    }

    /// Цвет пикселя по нормированной точке (0…1, origin сверху-слева).
    func color(at normalized: CGPoint) -> NSColor? {
        guard let rep = bitmapRep() else { return nil }
        let px = Int(min(max(normalized.x, 0), 1) * CGFloat(max(0, rep.pixelsWide - 1)))
        let py = Int(min(max(normalized.y, 0), 1) * CGFloat(max(0, rep.pixelsHigh - 1)))
        guard let color = rep.colorAt(x: px, y: py) else { return nil }
        return color.usingColorSpace(.sRGB) ?? color
    }

    /// Увеличенный фрагмент вокруг пикселя для лупы.
    func loupeImage(at normalized: CGPoint, radius: Int = 10) -> NSImage? {
        guard let image = capturedImage,
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }
        let px = Int(min(max(normalized.x, 0), 1) * CGFloat(max(0, cgImage.width - 1)))
        let py = Int(min(max(normalized.y, 0), 1) * CGFloat(max(0, cgImage.height - 1)))
        let size = radius * 2 + 1
        let x = max(0, min(cgImage.width - size, px - radius))
        let y = max(0, min(cgImage.height - size, py - radius))
        guard let cropped = cgImage.cropping(to: CGRect(x: x, y: y, width: size, height: size)) else {
            return nil
        }
        return NSImage(cgImage: cropped, size: NSSize(width: size, height: size))
    }

    private func bitmapRep() -> NSBitmapImageRep? {
        if let pixelRep { return pixelRep }
        guard let image = capturedImage,
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }
        let rep = NSBitmapImageRep(cgImage: cgImage)
        pixelRep = rep
        return rep
    }

    /// Распознаёт текст на изображении (по умолчанию — текущий скриншот).
    func recognizeText(in image: NSImage? = nil) async -> String? {
        guard let image = image ?? capturedImage,
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }
        return await Self.recognizeText(in: UncheckedBox(value: cgImage))
    }

    /// Дисплей, на котором курсор (для мультимониторных сетапов).
    private func displayUnderCursor(in content: SCShareableContent) -> SCDisplay? {
        let mouse = NSEvent.mouseLocation
        for screen in NSScreen.screens where screen.frame.contains(mouse) {
            if let display = display(for: screen, in: content) {
                return display
            }
        }
        return nil
    }

    private func display(for screen: NSScreen, in content: SCShareableContent) -> SCDisplay? {
        let screenNumber = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        guard let id = screenNumber?.uint32Value else { return nil }
        return content.displays.first(where: { $0.displayID == id })
    }

    /// nonisolated: колбэк SCScreenshotManager вызывается на фоновой очереди,
    /// поэтому continuation не должен быть привязан к @MainActor.
    private nonisolated static func captureImage(
        filter: UncheckedBox<SCContentFilter>,
        config: UncheckedBox<SCStreamConfiguration>
    ) async throws -> CGImage {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<CGImage, Error>) in
            SCScreenshotManager.captureImage(contentFilter: filter.value,
                                              configuration: config.value) { image, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let image {
                    continuation.resume(returning: image)
                } else {
                    continuation.resume(throwing: NSError(
                        domain: "Omni", code: 2,
                        userInfo: [NSLocalizedDescriptionKey: L("Пустой кадр")]))
                }
            }
        }
    }

    /// Пикселизированная версия кадра для инструмента «Блюр».
    /// radius — размер кубика в пикселях исходного изображения.
    func blurredImage(radius: CGFloat) -> NSImage? {
        let key = max(2, Int(radius.rounded()))
        if let cached = blurCache[key] { return cached }
        guard let image = capturedImage,
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let pixelated = Self.makePixelated(cgImage, scale: CGFloat(key)) else {
            return nil
        }
        blurCache[key] = pixelated
        return pixelated
    }

    private nonisolated static func makePixelated(_ cgImage: CGImage, scale: CGFloat) -> NSImage? {
        let ciImage = CIImage(cgImage: cgImage)
        guard let filter = CIFilter(name: "CIPixellate") else { return nil }
        filter.setValue(ciImage, forKey: kCIInputImageKey)
        filter.setValue(scale, forKey: kCIInputScaleKey)
        filter.setValue(CIVector(x: ciImage.extent.midX, y: ciImage.extent.midY),
                        forKey: kCIInputCenterKey)
        guard let output = filter.outputImage?.cropped(to: ciImage.extent) else { return nil }
        let context = CIContext(options: nil)
        guard let result = context.createCGImage(output, from: ciImage.extent) else { return nil }
        return NSImage(cgImage: result, size: NSSize(width: result.width, height: result.height))
    }

    /// OCR строк с координатами (Vision boundingBox снизу-слева -> сверху-слева).
    private nonisolated static func recognizeLines(in image: UncheckedBox<CGImage>) async -> [OCRLine] {
        await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.recognitionLanguages = ["ru-RU", "en-US"]
            let handler = VNImageRequestHandler(cgImage: image.value, options: [:])
            try? handler.perform([request])
            let lines: [OCRLine] = (request.results ?? []).compactMap { observation in
                guard let candidate = observation.topCandidates(1).first else { return nil }
                let box = observation.boundingBox
                let rect = CGRect(x: box.minX, y: 1 - box.maxY,
                                  width: box.width, height: box.height)
                return OCRLine(text: candidate.string, rect: rect)
            }
            return lines.sorted { a, b in
                if abs(a.rect.minY - b.rect.minY) > 0.01 { return a.rect.minY < b.rect.minY }
                return a.rect.minX < b.rect.minX
            }
        }.value
    }

    /// OCR в фоновом потоке: VNImageRequestHandler.perform синхронный.
    private nonisolated static func recognizeText(in image: UncheckedBox<CGImage>) async -> String? {
        await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.recognitionLanguages = ["ru-RU", "en-US"]
            let handler = VNImageRequestHandler(cgImage: image.value, options: [:])
            try? handler.perform([request])
            let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
            return lines.isEmpty ? nil : lines.joined(separator: "\n")
        }.value
    }
}
