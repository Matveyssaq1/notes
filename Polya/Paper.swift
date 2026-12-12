import PencilKit
import UIKit.UIGestureRecognizerSubclass
import PDFKit
import SwiftUI
import Vision

enum Paper {
    static let lightPaper = UIColor(red: 0.996, green: 0.988, blue: 0.963, alpha: 1)
    static let darkPaper = UIColor(red: 0.115, green: 0.139, blue: 0.145, alpha: 1)
    static let size = CGSize(width: 768, height: 1024)
    static let boardSize = CGSize(width: 4096, height: 4096)
    static var bounds: CGRect { CGRect(origin: .zero, size: size) }

    static func paint(_ context: CGContext, dark: Bool, rect: CGRect = bounds, style: PaperStyle = .grid) {
        let background = dark ? darkPaper : lightPaper
        let grid = dark
            ? UIColor(red: 0.24, green: 0.29, blue: 0.30, alpha: 1)
            : UIColor(red: 0.85, green: 0.87, blue: 0.84, alpha: 1)
        context.setFillColor(background.cgColor)
        context.fill(rect)
        let xs = stride(from: Int(rect.minX / 24) * 24, to: Int(rect.maxX), by: 24)
        let ys = stride(from: Int(rect.minY / 24) * 24, to: Int(rect.maxY), by: 24)
        if style == .dots {
            context.setFillColor(grid.cgColor)
            for x in xs {
                for y in ys { context.fillEllipse(in: CGRect(x: x, y: y, width: 2, height: 2)) }
            }
        } else if style == .music {
            context.setStrokeColor(grid.cgColor)
            context.setLineWidth(0.8)
            for block in stride(from: 96, to: rect.maxY, by: 120) {
                for line in 0..<5 {
                    let y = CGFloat(block) + CGFloat(line) * 12
                    context.move(to: CGPoint(x: rect.minX, y: y))
                    context.addLine(to: CGPoint(x: rect.maxX, y: y))
                }
            }
            context.strokePath()
        } else if style != .plain {
            context.setStrokeColor(grid.cgColor)
            context.setLineWidth(0.6)
            if style == .grid {
                for x in xs {
                    context.move(to: CGPoint(x: CGFloat(x), y: rect.minY))
                    context.addLine(to: CGPoint(x: CGFloat(x), y: rect.maxY))
                }
            }
            for y in ys {
                context.move(to: CGPoint(x: rect.minX, y: CGFloat(y)))
                context.addLine(to: CGPoint(x: rect.maxX, y: CGFloat(y)))
            }
            context.strokePath()
            if style == .cornell {
                let summaryY = size.height - 220
                context.setLineWidth(1.4)
                context.move(to: CGPoint(x: 216, y: rect.minY))
                context.addLine(to: CGPoint(x: 216, y: min(rect.maxY, summaryY)))
                context.move(to: CGPoint(x: rect.minX, y: summaryY))
                context.addLine(to: CGPoint(x: rect.maxX, y: summaryY))
                context.strokePath()
            }
        }
    }

    static func previewInk(_ ink: UIColor, neutral: Bool, dark: Bool) -> UIColor {
        let traits = UITraitCollection(userInterfaceStyle: dark ? .dark : .light)
        let resolved = ink.resolvedColor(with: traits)
        var white: CGFloat = 0
        var alpha: CGFloat = 0
        let isBlack = resolved.getWhite(&white, alpha: &alpha) && white <= 0.01
        if neutral || isBlack { return (dark ? UIColor.white : .black).withAlphaComponent(isBlack ? alpha : 1) }
        return resolved
    }

    static func textFits(_ text: String) -> Bool {
        let bounds = (text as NSString).boundingRect(
            with: CGSize(width: size.width - 96, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: UIFont.systemFont(ofSize: 20)], context: nil)
        return bounds.height <= size.height - 96
    }

    static func drawText(_ text: String, dark: Bool) {
        (text as NSString).draw(in: CGRect(x: 48, y: 48, width: size.width - 96, height: size.height - 96),
                               withAttributes: [.font: UIFont.systemFont(ofSize: 20),
                                                .foregroundColor: dark ? UIColor.white : UIColor.black])
    }

    static func recognize(_ image: CGImage) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.automaticallyDetectsLanguage = true
            let supported = try request.supportedRecognitionLanguages()
            request.recognitionLanguages = ["ru-RU", "en-US"].filter { supported.contains($0) }
            try VNImageRequestHandler(cgImage: image).perform([request])
            return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
        }.value
    }

    static func drawPDFPage(_ page: PDFPage, in context: CGContext) {
        let source = page.bounds(for: .cropBox)
        guard source.width > 0, source.height > 0 else { return }
        let scale = min(size.width / source.width, size.height / source.height)
        context.saveGState()
        context.translateBy(x: (size.width - source.width * scale) / 2,
                            y: (size.height + source.height * scale) / 2)
        context.scaleBy(x: scale, y: -scale)
        page.draw(with: .cropBox, to: context)
        context.restoreGState()
    }

    static func pdf(_ drawings: [PKDrawing], dark: Bool, board: Bool = false, style: PaperStyle = .grid, backgrounds: [PDFPage?] = [], texts: [String] = []) -> Data {
        let content = drawings.first?.bounds ?? .null
        let region = board && !content.isEmpty && !content.isNull
            ? content.insetBy(dx: -48, dy: -48).integral : bounds
        let page = CGRect(origin: .zero, size: region.size)
        let appearance = UITraitCollection(userInterfaceStyle: dark ? .dark : .light)
        return UIGraphicsPDFRenderer(bounds: page).pdfData { pdf in
            appearance.performAsCurrent {
                for (index, drawing) in drawings.enumerated() {
                    pdf.beginPage()
                    let background = backgrounds.indices.contains(index) ? backgrounds[index] : nil
                    paint(pdf.cgContext, dark: dark && background == nil, rect: page, style: background == nil ? style : .plain)
                    if let background { drawPDFPage(background, in: pdf.cgContext) }
                    if texts.indices.contains(index) { drawText(texts[index], dark: dark && background == nil) }
                    if !drawing.strokes.isEmpty {
                        let inkAppearance = background == nil ? appearance : UITraitCollection(userInterfaceStyle: .light)
                        inkAppearance.performAsCurrent {
                            drawing.image(from: region, scale: board ? 1 : 2).draw(in: page)
                        }
                    }
                }
            }
        }
    }
}

enum EraserMode: String, CaseIterable {
    case strokes, pixel

    var title: String { self == .strokes ? "Штрихи" : "Пиксельный" }
    var widths: [CGFloat] {
        if self == .strokes { return [4, 8, 16, 32, 48] }
        let range = PKEraserTool.EraserType.fixedWidthBitmap.validWidthRange
        return [range.lowerBound, 24, 36, 54, range.upperBound]
    }
    var defaultWidth: CGFloat { self == .strokes ? 16 : widths[0] }
}

enum WritingTool: String, CaseIterable {
    case pen, highlighter, eraser, lasso, pencil, monoline, line, ruler, figure

    var icon: String {
        switch self {
        case .pen: "pencil.tip"
        case .highlighter: "highlighter"
        case .eraser: "eraser"
        case .lasso: "lasso"
        case .pencil: "pencil"
        case .monoline: "scribble.variable"
        case .line: "line.diagonal"
        case .ruler: "ruler"
        case .figure: "square.on.circle"
        }
    }

    var title: String {
        switch self {
        case .pen: "Перо"
        case .highlighter: "Маркер"
        case .eraser: "Ластик"
        case .lasso: "Выделение"
        case .pencil: "Карандаш"
        case .monoline: "Моноширинное перо"
        case .line: "Отрезок"
        case .ruler: "Линейка"
        case .figure: "Фигуры"
        }
    }

    static let defaults: [Self] = [.pen, .highlighter, .eraser, .lasso, .ruler, .line]

    var drawsInk: Bool { inkType != nil }

    private var inkType: PKInkingTool.InkType? {
        switch self {
        case .pen, .line, .figure: .pen
        case .highlighter: .marker
        case .pencil: .pencil
        case .monoline: .monoline
        case .eraser, .lasso, .ruler: nil
        }
    }

    var inkWidths: [CGFloat] {
        guard let inkType else { return [] }
        let range = inkType.validWidthRange
        let widths: [CGFloat] = switch self {
        case .highlighter: [7.5, 15, 22.5, 30, 45]
        case .pencil: [2.5, 3, 5, 8, 12]
        case .monoline: [0.5, 1, 2, 3, 4]
        default: [1.5, 3, 4.5, 6, 9]
        }
        return Set(widths.map { min(range.upperBound, max(range.lowerBound, $0)) }).sorted()
    }

    func inkColor(_ color: UIColor) -> UIColor {
        self == .highlighter && color == .black ? .systemOrange : color
    }

    func pencilTool(color: UIColor, width: CGFloat, eraserMode: EraserMode) -> PKTool {
        switch self {
        case .eraser: eraserMode == .strokes ? PKEraserTool(.vector) : PKEraserTool(.fixedWidthBitmap, width: width)
        case .lasso: PKLassoTool()
        default: PKInkingTool(inkType ?? .pen, color: inkColor(color), width: width)
        }
    }
}

final class WritingCanvas: PKCanvasView {
    private let history = UndoManager()
    private weak var systemEditMenu: UIEditMenuInteraction?
    override var undoManager: UndoManager? { history }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            configureEditGestures()
            DispatchQueue.main.async { [weak self] in self?.configureEditGestures() }
        }
    }

    func showSelectionMenu(at point: CGPoint) {
        configureEditGestures()
        guard let systemEditMenu, let target = systemEditMenu.view else { return }
        let source = convert(point, to: target)
        systemEditMenu.presentEditMenu(with: UIEditMenuConfiguration(identifier: nil, sourcePoint: source))
    }

    private func configureEditGestures() {
        let pencilAndPointer = [UITouch.TouchType.pencil, .indirectPointer].map { NSNumber(value: $0.rawValue) }
        func prepare(_ view: UIView, insideMenu: Bool) {
            let menu = view.interactions.compactMap { $0 as? UIEditMenuInteraction }
                .first { !($0.delegate is FigureGesture) }
            if let menu { systemEditMenu = menu }
            let isEditingView = insideMenu || menu != nil
            if isEditingView {
                for gesture in view.gestureRecognizers ?? []
                    where gesture is UITapGestureRecognizer || gesture is UILongPressGestureRecognizer {
                    if gesture.allowedTouchTypes != pencilAndPointer {
                        gesture.allowedTouchTypes = pencilAndPointer
                    }
                }
            }
            for child in view.subviews { prepare(child, insideMenu: isEditingView) }
        }
        prepare(self, insideMenu: false)
    }

    func replaceDrawing(_ next: PKDrawing, undoDrawing: PKDrawing? = nil) {
        registerDrawingUndo(undoDrawing ?? drawing)
        drawing = next
    }

    func registerDrawingUndo(_ previous: PKDrawing) {
        history.registerUndo(withTarget: self) { $0.replaceDrawing(previous) }
    }
}

private final class CanvasLongPress: UILongPressGestureRecognizer {
    init() {
        super.init(target: nil, action: nil)
        addTarget(self, action: #selector(showMenu))
        allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        numberOfTouchesRequired = 1
        minimumPressDuration = 0.55
        allowableMovement = 9
    }

    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }

    @objc private func showMenu() {
        guard state == .began, let viewport = view else { return }
        var target = viewport.hitTest(location(in: viewport), with: nil)
        while let current = target {
            if let canvas = current as? WritingCanvas {
                canvas.showSelectionMenu(at: location(in: canvas))
                return
            }
            target = current.superview
        }
    }
}

private final class StrokeEraserGesture: UIGestureRecognizer {
    var width: CGFloat = 16
    var didErase: ((PKDrawing) -> Void)?
    private var original: PKDrawing?
    private var remaining: [PKStroke] = []
    private var previous = CGPoint.zero
    var isErasing: Bool { original != nil }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard original == nil, let canvas = view as? WritingCanvas, let touch = touches.first else { return }
        original = canvas.drawing
        remaining = canvas.drawing.strokes
        previous = touch.preciseLocation(in: canvas)
        state = .began
        erase([previous], on: canvas)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard isErasing, let canvas = view as? WritingCanvas, let touch = touches.first else { return }
        let positions = (event.coalescedTouches(for: touch) ?? [touch]).map { $0.preciseLocation(in: canvas) }
        erase([previous] + positions, on: canvas)
        previous = positions.last ?? previous
        state = .changed
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let canvas = view as? WritingCanvas, let original, let touch = touches.first else { return }
        erase([previous, touch.preciseLocation(in: canvas)], on: canvas)
        if remaining.count < original.strokes.count {
            canvas.registerDrawingUndo(original)
            didErase?(canvas.drawing)
        }
        self.original = nil
        state = .ended
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { state = .cancelled }

    override func reset() {
        if let original, let canvas = view as? WritingCanvas { canvas.drawing = original }
        original = nil
        remaining.removeAll()
        super.reset()
    }

    private func erase(_ positions: [CGPoint], on canvas: WritingCanvas) {
        let sweep = eraserSweep(points: positions, width: width)
        let bounds = sweep.boundingBoxOfPath
        let count = remaining.count
        remaining.removeAll { $0.isHit(by: sweep, bounds: bounds) }
        if remaining.count != count { canvas.drawing = PKDrawing(strokes: remaining) }
    }
}

func figureStroke(outline: [CGPoint], ink: UIColor, width: CGFloat) -> PKStroke {
    let size = CGSize(width: width, height: width)
    let fractions: [CGFloat] = [0, 0.03, 0.5, 0.97]
    var points: [CGPoint] = []
    for (first, last) in zip(outline, outline.dropFirst()) {
        let dx = last.x - first.x
        let dy = last.y - first.y
        for fraction in fractions {
            points.append(CGPoint(x: first.x + dx * fraction, y: first.y + dy * fraction))
        }
    }
    points.append(contentsOf: outline.suffix(1))
    let samples = points.enumerated().map { index, point in
        PKStrokePoint(location: point, timeOffset: Double(index) / 120, size: size,
                      opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
    }
    return PKStroke(ink: PKInk(.pen, color: ink),
                    path: PKStrokePath(controlPoints: samples, creationDate: .now))
}

private func lineAlignmentFeedback(on canvas: UIView, at point: CGPoint, generator: inout UIFeedbackGenerator?) {
    if #available(iOS 17.5, *) {
        let feedback = (generator as? UICanvasFeedbackGenerator) ?? UICanvasFeedbackGenerator(view: canvas)
        generator = feedback
        feedback.alignmentOccurred(at: point)
    }
}

private final class FigureGesture: UIGestureRecognizer, UIEditMenuInteractionDelegate {
    var figure: DrawingFigure = .rectangle
    var ink: UIColor = .black
    var previewInk: UIColor = .black
    var width: CGFloat = 3
    var didCommit: ((WritingCanvas, PKDrawing) -> Void)?
    var didTouchPencil: (() -> Void)?
    var usesLasso = false {
        didSet { if oldValue != usesLasso { clearSelection() } }
    }

    private struct Selection {
        let indices: Set<Int>
        let drawing: PKDrawing
        let box: SelectionBox
        let contentBounds: CGRect
    }

    private enum Edit {
        case idle, figure, lasso, move, rotate, resize
    }

    private var edit = Edit.idle
    private var start = CGPoint.zero
    private var maximumTravel: CGFloat = 0
    private var lineSnap = LineAngleSnap()
    private var trace: [CGPoint] = []
    private var selection: Selection?
    private var dragSnapshot: Selection?
    private var dragTransform = CGAffineTransform.identity
    private let preview = CAShapeLayer()
    private let selectionLayer = CAShapeLayer()
    private let handleLayer = CAShapeLayer()
    private let rotationGlyph = CAShapeLayer()
    private let resizeHandleLayer = CAShapeLayer()
    private var resizeCorner = 2
    private lazy var menu = UIEditMenuInteraction(delegate: self)
    private var menuActive = false

    var isTransforming: Bool { dragSnapshot != nil }

    func attach(to canvas: WritingCanvas) {
        canvas.addInteraction(menu)
        canvas.layer.addSublayer(selectionLayer)
        canvas.layer.addSublayer(handleLayer)
        handleLayer.addSublayer(rotationGlyph)
        canvas.layer.addSublayer(resizeHandleLayer)
    }

    func clearSelection() {
        selection = nil
        selectionLayer.path = nil
        handleLayer.path = nil
        rotationGlyph.path = nil
        resizeHandleLayer.path = nil
        if menuActive { menu.dismissMenu() }
        menuActive = false
    }

    func drawingDidChange(_ drawing: PKDrawing) {
        guard let selection, !isTransforming, selection.drawing != drawing else { return }
        clearSelection()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let canvas = view as? WritingCanvas, let touch = touches.first else {
            state = .failed
            return
        }
        didTouchPencil?()
        if menuActive { menu.dismissMenu() }
        menuActive = false
        drawingDidChange(canvas.drawing)
        start = touch.preciseLocation(in: canvas)
        maximumTravel = 0
        lineSnap = LineAngleSnap()
        let zoom = screenScale(of: canvas)
        if usesLasso, let selection, let handle = resizeHandle(for: selection.box, on: canvas),
           hypot(start.x - handle.point.x, start.y - handle.point.y) <= 16 / zoom {
            resizeCorner = handle.index
            edit = .resize
            dragSnapshot = selection
        } else if let selection, hypot(start.x - selection.box.handle.x, start.y - selection.box.handle.y) <= 20 / zoom {
            edit = .rotate
            dragSnapshot = selection
        } else if usesLasso, let selection, selection.box.contains(start) {
            edit = .move
            dragSnapshot = selection
        } else if usesLasso {
            clearSelection()
            edit = .lasso
            trace = [start]
            preparePreview(on: canvas, forLasso: true)
            drawTrace()
        } else {
            edit = .figure
            preparePreview(on: canvas, forLasso: false)
        }
        state = .began
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let canvas = view as? WritingCanvas, let touch = touches.first else { return }
        let location = touch.preciseLocation(in: canvas)
        let zoom = screenScale(of: canvas)
        let samples = (event.coalescedTouches(for: touch) ?? [touch]).map { $0.preciseLocation(in: canvas) }
        updateTravel(samples + [location], zoom: zoom)
        switch edit {
        case .lasso:
            appendTrace(samples + [location], zoom: zoom)
            drawTrace()
        case .figure:
            if maximumTravel >= 5 { clearSelection() }
            drawFigure(maximumTravel >= 5 ? points(at: location, in: canvas, zoom: zoom) : nil)
        case .move, .rotate, .resize:
            if maximumTravel >= 5 { updateTransform(at: location, in: canvas) }
        case .idle: return
        }
        state = .changed
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let canvas = view as? WritingCanvas, let touch = touches.first else {
            state = .cancelled
            return
        }
        let location = touch.preciseLocation(in: canvas)
        let zoom = screenScale(of: canvas)
        updateTravel([location], zoom: zoom)
        switch edit {
        case .lasso:
            appendTrace([location], zoom: zoom, includeEnd: true)
            if let area = lassoArea(trace, minimumSize: 5 / zoom) {
                let bounds = area.boundingBoxOfPath
                let indices = canvas.drawing.strokes.enumerated().compactMap { index, stroke in
                    stroke.isHit(by: area, bounds: bounds) ? index : nil
                }
                select(Set(indices), on: canvas)
                if let selection { showMenu(at: selection.box.center) }
            }
        case .figure:
            if maximumTravel >= 5 {
                if let outline = points(at: location, in: canvas, zoom: zoom) {
                    let strokes = canvas.drawing.strokes
                    let drawing = PKDrawing(strokes: strokes + [figureStroke(outline: outline, ink: ink, width: width)])
                    didCommit?(canvas, drawing)
                    select([strokes.count], on: canvas)
                }
            } else if let index = strokeIndex(at: location, in: canvas, zoom: zoom) {
                let wasSelected = selection?.indices == [index]
                select([index], on: canvas)
                if wasSelected { showMenu(at: location) }
            } else {
                clearSelection()
            }
        case .move, .rotate, .resize:
            if let snapshot = dragSnapshot {
                if maximumTravel >= 5 { updateTransform(at: location, in: canvas) }
                let finalDrawing = canvas.drawing
                let box = snapshot.box.applying(dragTransform).fittingHandle(in: canvas.bounds, zoom: zoom)
                selection = Selection(indices: snapshot.indices, drawing: finalDrawing, box: box,
                                      contentBounds: selectedBounds(in: finalDrawing, indices: snapshot.indices))
                drawSelection(box, on: canvas)
                if !dragTransform.isIdentity {
                    canvas.registerDrawingUndo(snapshot.drawing)
                    didCommit?(canvas, finalDrawing)
                } else if edit == .move, maximumTravel < 5 {
                    showMenu(at: location)
                }
            }
            dragSnapshot = nil
        case .idle: break
        }
        state = .ended
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { state = .cancelled }

    override func reset() {
        if let snapshot = dragSnapshot, let canvas = view as? WritingCanvas {
            canvas.drawing = snapshot.drawing
            if selection != nil {
                selection = snapshot
                drawSelection(snapshot.box, on: canvas)
            }
        }
        dragSnapshot = nil
        dragTransform = .identity
        edit = .idle
        trace.removeAll(keepingCapacity: true)
        preview.removeFromSuperlayer()
        preview.path = nil
        super.reset()
    }

    private func showMenu(at point: CGPoint) {
        menuActive = true
        menu.presentEditMenu(with: UIEditMenuConfiguration(identifier: nil, sourcePoint: point))
    }

    func editMenuInteraction(_ interaction: UIEditMenuInteraction, menuFor configuration: UIEditMenuConfiguration,
                             suggestedActions: [UIMenuElement]) -> UIMenu? {
        guard selection != nil else { return nil }
        var actions: [UIMenuElement] = [
            UIAction(title: "Скопировать", image: UIImage(systemName: "document.on.document")) { [weak self] _ in
                self?.copySelection(remove: false)
            },
            UIAction(title: "Дублировать", image: UIImage(systemName: "plus.square.on.square")) { [weak self] _ in
                self?.duplicateSelection()
            },
            UIAction(title: "Удалить", image: UIImage(systemName: "trash"), attributes: .destructive) { [weak self] _ in
                self?.removeSelection()
            }
        ]
        if !usesLasso {
            actions.insert(UIAction(title: "Вырезать", image: UIImage(systemName: "scissors")) { [weak self] _ in
                self?.copySelection(remove: true)
            }, at: 0)
        }
        return UIMenu(children: actions)
    }

    private func copySelection(remove: Bool) {
        guard let selection else { return }
        let strokes = selection.drawing.strokes.enumerated().compactMap { index, stroke in
            selection.indices.contains(index) ? stroke : nil
        }
        let drawing = PKDrawing(strokes: strokes)
        UIPasteboard.general.setData(drawing.dataRepresentation(), forPasteboardType: PKAppleDrawingTypeIdentifier as String)
        if remove { removeSelection() }
    }

    private func removeSelection() {
        guard let selection, let canvas = view as? WritingCanvas else { return }
        let remaining = selection.drawing.strokes.enumerated().compactMap { index, stroke in
            selection.indices.contains(index) ? nil : stroke
        }
        clearSelection()
        didCommit?(canvas, PKDrawing(strokes: remaining))
    }

    private func duplicateSelection() {
        guard let selection, let canvas = view as? WritingCanvas else { return }
        let offset = 16 / screenScale(of: canvas)
        let strokes = selection.drawing.strokes
        let copies = strokes.enumerated().compactMap { index, stroke in
            selection.indices.contains(index)
                ? stroke.applyingPageTransform(CGAffineTransform(translationX: offset, y: offset)) : nil
        }
        didCommit?(canvas, PKDrawing(strokes: strokes + copies))
        select(Set(strokes.count..<(strokes.count + copies.count)), on: canvas)
    }

    private func screenScale(of canvas: WritingCanvas) -> CGFloat {
        max(0.01, canvas.convert(CGRect(x: 0, y: 0, width: 1, height: 1), to: canvas.window).width)
    }

    private func updateTravel(_ samples: [CGPoint], zoom: CGFloat) {
        for point in samples {
            maximumTravel = max(maximumTravel, hypot(point.x - start.x, point.y - start.y) * zoom)
        }
    }

    private func preparePreview(on canvas: WritingCanvas, forLasso: Bool) {
        let zoom = screenScale(of: canvas)
        preview.frame = canvas.bounds
        preview.fillColor = nil
        preview.strokeColor = (forLasso ? UIColor.systemBlue : previewInk).cgColor
        preview.lineWidth = forLasso ? 2 / zoom : width
        preview.lineDashPattern = forLasso ? [NSNumber(value: 5 / Double(zoom)), NSNumber(value: 4 / Double(zoom))] : nil
        preview.lineCap = .round
        preview.lineJoin = .round
        preview.actions = ["path": NSNull()]
        canvas.layer.addSublayer(preview)
    }

    private func appendTrace(_ points: [CGPoint], zoom: CGFloat, includeEnd: Bool = false) {
        for (index, point) in points.enumerated() {
            if let last = trace.last, last != point,
               hypot(last.x - point.x, last.y - point.y) >= 1 / zoom || (includeEnd && index == points.count - 1) {
                trace.append(point)
            }
        }
    }

    private func drawTrace() { drawFigure(trace) }

    private func drawFigure(_ points: [CGPoint]?) {
        guard let points, !points.isEmpty else { preview.path = nil; return }
        let path = CGMutablePath()
        path.addLines(between: points)
        preview.path = path
    }

    private func points(at location: CGPoint, in canvas: UIView, zoom: CGFloat) -> [CGPoint]? {
        let bounds = canvas.bounds.insetBy(dx: width / 2, dy: width / 2)
        let target = figure == .line
            ? lineSnap.endpoint(from: start, to: location, inside: bounds, minimumLength: 15 / zoom)
            : location
        let end = CGPoint(x: min(max(target.x, bounds.minX), bounds.maxX),
                          y: min(max(target.y, bounds.minY), bounds.maxY))
        return figure.outline(from: start, to: end)
    }

    private func strokeIndex(at point: CGPoint, in canvas: WritingCanvas, zoom: CGFloat) -> Int? {
        let sweep = eraserSweep(points: [point], width: 24 / zoom)
        let bounds = sweep.boundingBoxOfPath
        let strokes = canvas.drawing.strokes
        if let outline = strokes.indices.reversed().first(where: { strokes[$0].isHit(by: sweep, bounds: bounds) }) {
            return outline
        }
        return strokes.indices.reversed().first { index in
            let stroke = strokes[index]
            guard stroke.mask == nil, stroke.renderBounds.contains(point),
                  let first = stroke.path.first, let last = stroke.path.last else { return false }
            let a = first.location.applying(stroke.transform), b = last.location.applying(stroke.transform)
            guard hypot(a.x - b.x, a.y - b.y) <= 4 / zoom else { return false }
            let visible = stroke.path.interpolatedPoints(by: .distance(4 / zoom)).map { $0.location.applying(stroke.transform) }
            return lassoArea(visible, minimumSize: 8 / zoom)?.contains(point) ?? false
        }
    }

    private func select(_ indices: Set<Int>, on canvas: WritingCanvas) {
        guard !indices.isEmpty else { clearSelection(); return }
        let drawing = canvas.drawing
        let bounds = selectedBounds(in: drawing, indices: indices)
        guard !bounds.isNull, !bounds.isInfinite else { clearSelection(); return }
        let box = SelectionBox(bounds: bounds, canvas: canvas.bounds, zoom: screenScale(of: canvas))
        selection = Selection(indices: indices, drawing: drawing, box: box, contentBounds: bounds)
        drawSelection(box, on: canvas)
    }

    private func selectedBounds(in drawing: PKDrawing, indices: Set<Int>) -> CGRect {
        drawing.strokes.enumerated().reduce(into: .null) { area, item in
            if indices.contains(item.offset) { area = area.union(item.element.renderBounds) }
        }
    }

    private func updateTransform(at point: CGPoint, in canvas: WritingCanvas) {
        guard let snapshot = dragSnapshot else { return }
        let transform: CGAffineTransform
        switch edit {
        case .resize:
            let corner = snapshot.box.corners[resizeCorner]
            let anchor = snapshot.box.corners[(resizeCorner + 2) % snapshot.box.corners.count]
            let travel = CGPoint(x: point.x - start.x, y: point.y - start.y)
            guard let resized = selectionResize(around: anchor, from: corner, travel: travel,
                                                content: snapshot.contentBounds, canvas: canvas.bounds) else { return }
            transform = resized
        case .rotate:
            guard let rotation = selectionRotation(around: snapshot.box.center, from: start, to: point,
                                                   minimumRadius: 8 / screenScale(of: canvas)) else { return }
            transform = rotation
        case .move:
            let bounds = snapshot.contentBounds
            let limits = canvas.bounds
            // Use the gesture's original ink bounds so movement never accumulates
            // and cannot push an on-page mark off the paper.
            let minX = min(0, limits.minX - bounds.minX), maxX = max(0, limits.maxX - bounds.maxX)
            let minY = min(0, limits.minY - bounds.minY), maxY = max(0, limits.maxY - bounds.maxY)
            transform = CGAffineTransform(translationX: min(maxX, max(minX, point.x - start.x)),
                                          y: min(maxY, max(minY, point.y - start.y)))
        default: return
        }
        guard transform != dragTransform else { return }
        dragTransform = transform
        let strokes = snapshot.drawing.strokes.enumerated().map { index, stroke in
            snapshot.indices.contains(index) ? stroke.applyingPageTransform(transform) : stroke
        }
        canvas.drawing = PKDrawing(strokes: strokes)
        drawSelection(snapshot.box.applying(transform), on: canvas)
    }

    private func resizeHandle(for box: SelectionBox, on canvas: WritingCanvas) -> (index: Int, point: CGPoint)? {
        let zoom = screenScale(of: canvas)
        let usable = canvas.bounds.insetBy(dx: 10 / zoom, dy: 10 / zoom)
        guard !usable.isEmpty else { return nil }
        for index in [2, 1, 3, 0] {
            let corner = box.corners[index]
            let point = CGPoint(x: min(max(corner.x, usable.minX), usable.maxX),
                                y: min(max(corner.y, usable.minY), usable.maxY))
            if hypot(point.x - box.handle.x, point.y - box.handle.y) >= 26 / zoom { return (index, point) }
        }
        return nil
    }

    private func drawSelection(_ box: SelectionBox, on canvas: WritingCanvas) {
        let zoom = screenScale(of: canvas)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        // Keep the affordance above PencilKit's content layers after a live redraw.
        canvas.layer.addSublayer(selectionLayer)
        canvas.layer.addSublayer(handleLayer)
        canvas.layer.addSublayer(resizeHandleLayer)
        let outline = CGMutablePath()
        outline.addLines(between: box.corners)
        outline.closeSubpath()
        outline.move(to: box.stem)
        outline.addLine(to: box.handle)
        selectionLayer.frame = canvas.bounds
        selectionLayer.path = outline
        selectionLayer.fillColor = nil
        selectionLayer.strokeColor = UIColor.systemBlue.cgColor
        selectionLayer.lineWidth = 1.5 / zoom
        selectionLayer.lineJoin = .round

        let radius = 8 / zoom
        let handle = CGMutablePath()
        handle.addEllipse(in: CGRect(x: box.handle.x - radius, y: box.handle.y - radius,
                                     width: radius * 2, height: radius * 2))
        handleLayer.frame = canvas.bounds
        handleLayer.path = handle
        handleLayer.fillColor = UIColor.systemBlue.cgColor
        handleLayer.strokeColor = UIColor.white.cgColor
        handleLayer.lineWidth = 1.5 / zoom

        let glyphRadius = 3.8 / zoom
        let arrow = CGMutablePath()
        let end = CGFloat.pi * 0.06
        arrow.addArc(center: box.handle, radius: glyphRadius, startAngle: .pi * 0.48,
                     endAngle: end, clockwise: false)
        let tip = CGPoint(x: box.handle.x + glyphRadius * cos(end),
                          y: box.handle.y + glyphRadius * sin(end))
        arrow.move(to: CGPoint(x: tip.x - 2.2 / zoom, y: tip.y - 1.5 / zoom))
        arrow.addLine(to: tip)
        arrow.addLine(to: CGPoint(x: tip.x + 0.9 / zoom, y: tip.y - 2.2 / zoom))
        rotationGlyph.frame = canvas.bounds
        rotationGlyph.path = arrow
        rotationGlyph.strokeColor = UIColor.white.cgColor
        rotationGlyph.fillColor = nil
        rotationGlyph.lineWidth = 1.15 / zoom
        rotationGlyph.lineCap = .round
        rotationGlyph.lineJoin = .round
        resizeHandleLayer.frame = canvas.bounds
        resizeHandleLayer.fillColor = UIColor.white.cgColor
        resizeHandleLayer.strokeColor = UIColor.systemBlue.cgColor
        resizeHandleLayer.lineWidth = 1.8 / zoom
        if usesLasso, let resize = resizeHandle(for: box, on: canvas) {
            let side = 13 / zoom
            let rect = CGRect(x: resize.point.x - side / 2, y: resize.point.y - side / 2,
                              width: side, height: side)
            resizeHandleLayer.path = CGPath(roundedRect: rect, cornerWidth: 3 / zoom, cornerHeight: 3 / zoom, transform: nil)
        } else {
            resizeHandleLayer.path = nil
        }
        CATransaction.commit()
    }
}

private final class PencilHold: UIGestureRecognizer {
    var tracksShapes = true
    var previewInk: UIColor = .black
    var didTouchPencil: (() -> Void)?
    var didLift: (() -> Void)?
    private(set) var shape: PKStroke?
    private(set) var completedTrace: [CGPoint] = []
    private(set) var isTouching = false
    private var points: [CGPoint] = []
    private var anchor = CGPoint.zero
    private var original = PKDrawing()
    private var hold: Task<Void, Never>?
    private var resize: HeldShapeResize?
    private var lineSnap = LineAngleSnap()
    private var lineFeedback: UIFeedbackGenerator?
    private var trail = CGRect.null
    private var previewRegion = CGRect.null
    private var previewGeneration = UUID()
    private let preview = UIImageView()
    private let outlineLayer = CAShapeLayer()

    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        didTouchPencil?()
        clearPreview()
        completedTrace.removeAll(keepingCapacity: true)
        guard tracksShapes, let canvas = view as? WritingCanvas, let touch = touches.first else {
            state = .failed
            return
        }
        isTouching = true
        original = canvas.drawing
        anchor = touch.preciseLocation(in: canvas)
        points = [anchor]
        trail = CGRect(origin: anchor, size: .zero)
        state = .began
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard isTouching, let canvas = view as? WritingCanvas, let touch = touches.first else { return }
        let zoom = max(0.01, canvas.convert(CGRect(x: 0, y: 0, width: 1, height: 1), to: canvas.window).width)
        let location = touch.preciseLocation(in: canvas)
        let samples = (event.coalescedTouches(for: touch) ?? [touch]).map { $0.preciseLocation(in: canvas) }

        if let resize {
            trail = trail.union(pointBounds(samples))
            drawPreview(resizedOutline(resize, at: location, on: canvas, zoom: zoom), on: canvas, zoom: zoom)
            return
        }

        for point in samples {
            if let previous = points.last, hypot(point.x - previous.x, point.y - previous.y) * zoom >= 1.5 {
                points.append(point)
            }
        }

        guard hypot(location.x - anchor.x, location.y - anchor.y) * zoom >= 4 else { return }
        anchor = location
        hold?.cancel()
        hold = Task { @MainActor [weak self, weak canvas] in
            try? await Task.sleep(for: .milliseconds(380))
            guard !Task.isCancelled, let self, let canvas, isTouching else { return }
            snapShape(on: canvas, zoom: zoom)
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        if resize == nil, let canvas = view as? WritingCanvas, let touch = touches.first, isTouching {
            let last = touch.preciseLocation(in: canvas)
            completedTrace = points.last == last ? points : points + [last]
        }
        if let resize, let canvas = view as? WritingCanvas, let touch = touches.first,
           let tool = canvas.tool as? PKInkingTool {
            let location = touch.preciseLocation(in: canvas)
            let zoom = max(0.01, canvas.convert(CGRect(x: 0, y: 0, width: 1, height: 1), to: canvas.window).width)
            let outline = resizedOutline(resize, at: location, on: canvas, zoom: zoom)
            let size = CGSize(width: tool.width, height: tool.width)
            let points = outline.enumerated().map { index, point in
                PKStrokePoint(location: point, timeOffset: Double(index) / 120, size: size,
                              opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
            }
            shape = PKStroke(ink: PKInk(tool.inkType, color: tool.color),
                             path: PKStrokePath(controlPoints: points, creationDate: .now))
        }
        isTouching = false
        hold?.cancel()
        state = .ended
        didLift?()
        if resize != nil {
            let generation = previewGeneration
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                guard let self, previewGeneration == generation else { return }
                clearPreview()
            }
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        isTouching = false
        hold?.cancel()
        clearPreview()
        state = .cancelled
        didLift?()
    }

    override func reset() {
        isTouching = false
        hold?.cancel()
        points.removeAll(keepingCapacity: true)
        original = PKDrawing()
        super.reset()
    }

    func clearPreview() {
        if resize != nil { view?.layer.mask = nil }
        resize = nil
        lineSnap = LineAngleSnap()
        shape = nil
        previewGeneration = UUID()
        previewRegion = .null
        preview.removeFromSuperview()
        preview.image = nil
        outlineLayer.removeFromSuperlayer()
        outlineLayer.path = nil
    }

    private func snapShape(on canvas: WritingCanvas, zoom: CGFloat) {
        guard let sheet = canvas.superview, let tool = canvas.tool as? PKInkingTool,
              let outline = shapeOutline(points) else { return }
        trail = pointBounds(points)
        resize = HeldShapeResize(outline: outline, reference: anchor,
                                 paper: canvas.bounds.insetBy(dx: tool.width / 2, dy: tool.width / 2),
                                 minimumRadius: 8 / zoom)

        preview.isUserInteractionEnabled = false
        preview.accessibilityElementsHidden = true
        sheet.addSubview(preview)
        outlineLayer.fillColor = nil
        outlineLayer.strokeColor = previewInk.cgColor
        outlineLayer.lineWidth = tool.width
        outlineLayer.lineCap = .round
        outlineLayer.lineJoin = .round
        outlineLayer.frame = canvas.convert(canvas.bounds, to: sheet)
        sheet.layer.addSublayer(outlineLayer)
        if let resize {
            drawPreview(resizedOutline(resize, at: anchor, on: canvas, zoom: zoom),
                        on: canvas, zoom: zoom)
            if resize.fixedStart != nil {
                lineAlignmentFeedback(on: canvas, at: anchor, generator: &lineFeedback)
            }
        }
    }

    private func resizedOutline(_ resize: HeldShapeResize, at location: CGPoint, on canvas: WritingCanvas,
                                zoom: CGFloat) -> [CGPoint] {
        guard let start = resize.fixedStart else { return resize.outline(at: location) }
        let inset = outlineLayer.lineWidth / 2
        let snapped = lineSnap.endpoint(from: start, to: location,
                                        inside: canvas.bounds.insetBy(dx: inset, dy: inset),
                                        minimumLength: 15 / zoom)
        return resize.outline(at: snapped)
    }

    private func drawPreview(_ outline: [CGPoint], on canvas: WritingCanvas, zoom: CGFloat) {
        guard let sheet = canvas.superview, let first = outline.first else { return }
        let padding = outlineLayer.lineWidth * 3 + 12 / zoom
        let required = trail.union(pointBounds(outline))
            .insetBy(dx: -padding, dy: -padding).intersection(canvas.bounds)
        guard !required.isEmpty else { return }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        // Keep the original ink bitmap until the moving outline needs more room.
        if !previewRegion.contains(required) {
            let room = 32 / zoom
            let region = required.insetBy(dx: -room, dy: -room).integral.intersection(canvas.bounds)
            previewRegion = region
            preview.frame = canvas.convert(region, to: sheet)
            let strokes = original.strokes.filter { $0.renderBounds.intersects(region) }
            if strokes.isEmpty {
                preview.image = nil
            } else {
                let scale = min(canvas.traitCollection.displayScale * zoom, 2048 / max(region.width, region.height))
                canvas.traitCollection.performAsCurrent {
                    preview.image = PKDrawing(strokes: strokes).image(from: region, scale: scale)
                }
            }
            let mask = CAShapeLayer()
            mask.frame = canvas.bounds
            let cutout = UIBezierPath(rect: canvas.bounds)
            cutout.append(UIBezierPath(rect: region))
            mask.path = cutout.cgPath
            mask.fillRule = .evenOdd
            canvas.layer.mask = mask
        }

        let path = CGMutablePath()
        path.move(to: first)
        for point in outline.dropFirst() { path.addLine(to: point) }
        outlineLayer.path = path
    }
}

class GridView: UIView {
    var text = "" { didSet { if oldValue != text { setNeedsDisplay() } } }
    var style: PaperStyle = .grid { didSet { if oldValue != style { setNeedsDisplay() } } }
    var backgroundPage: PDFPage? { didSet { if oldValue !== backgroundPage { setNeedsDisplay() } } }
    var dark = false { didSet { if oldValue != dark { setNeedsDisplay() } } }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        Paper.paint(context, dark: dark, rect: rect, style: backgroundPage == nil ? style : .plain)
        if let backgroundPage { Paper.drawPDFPage(backgroundPage, in: context) }
        Paper.drawText(text, dark: dark)
    }
}

final class BoardGridView: GridView {
    override class var layerClass: AnyClass { CATiledLayer.self }
}

private final class NotebookPinchGesture: UIGestureRecognizer {
    private var fingers: [UITouch] = []
    private var startDistance: CGFloat = 0
    private(set) var scale: CGFloat = 1
    private(set) var center = CGPoint.zero

    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        let incoming = touches.filter { $0.type != .pencil }
        guard !incoming.isEmpty else { return }
        fingers.append(contentsOf: incoming)
        if fingers.count == 2, let distance = measure() {
            startDistance = distance
            scale = 1
            state = .began
        } else if fingers.count > 2 {
            state = state == .possible ? .failed : .cancelled
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard fingers.count == 2, startDistance > 0, let distance = measure() else { return }
        scale = distance / startDistance
        state = .changed
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        if fingers.contains(where: { touches.contains($0) }) {
            state = state == .possible ? .failed : .ended
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        if fingers.contains(where: { touches.contains($0) }) {
            state = .cancelled
        }
    }

    override func reset() {
        fingers.removeAll()
        startDistance = 0
        scale = 1
        super.reset()
    }

    private func measure() -> CGFloat? {
        guard let view else { return nil }
        let first = fingers[0].location(in: view)
        let second = fingers[1].location(in: view)
        center = CGPoint(x: (first.x + second.x) / 2, y: (first.y + second.y) / 2)
        return max(1, hypot(second.x - first.x, second.y - first.y))
    }
}

struct NotebookScrollRequest: Equatable {
    let id = UUID()
    let page: UUID
    let animated: Bool
    var fit = false
}

struct NotebookViewport<Page: View>: UIViewControllerRepresentable {
    let pages: [UUID]
    let initialPage: UUID?
    let request: NotebookScrollRequest?
    let didShowPage: (UUID) -> Void
    let didPullPastEnd: () -> Void
    @ViewBuilder let content: (UUID) -> Page

    func makeUIViewController(context: Context) -> Controller { Controller() }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.update(pages: pages, initialPage: initialPage, request: request,
                          didShowPage: didShowPage, didPullPastEnd: didPullPastEnd, content: content)
    }

    final class Controller: UIViewController, UIScrollViewDelegate {
        private let scroll = UIScrollView()
        private let paperStack = UIView()
        private let pullIndicator = UIView(frame: CGRect(x: 0, y: 0, width: 28, height: 28))
        private let pullRing = CAShapeLayer()
        private let pullThreshold: CGFloat = 64
        private let gutter: CGFloat = 24
        private var stride: CGFloat { Paper.size.height + gutter }
        private var pages: [UUID] = []
        private var mounted: [UUID: UIHostingController<Page>] = [:]
        private var mountedRange: ClosedRange<Int>?
        private var content: ((UUID) -> Page)?
        private var didShowPage: ((UUID) -> Void)?
        private var didPullPastEnd: (() -> Void)?
        private var visiblePage: UUID?
        private var viewportSize = CGSize.zero
        private var initialPage: UUID?
        private var pendingRequest: NotebookScrollRequest?
        private var processedRequest: UUID?
        private var needsRefresh = false
        private var isLayingOut = false
        private var pinchScale: CGFloat?
        private var pinchAnchor = CGPoint.zero

        override func loadView() {
            view = scroll
            scroll.backgroundColor = .clear
            scroll.delegate = self
            scroll.contentInsetAdjustmentBehavior = .never
            scroll.delaysContentTouches = false
            scroll.canCancelContentTouches = true
            scroll.maximumZoomScale = 3
            let fingers = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
            scroll.alwaysBounceVertical = true
            scroll.panGestureRecognizer.allowedTouchTypes = fingers
            scroll.panGestureRecognizer.addTarget(self, action: #selector(handlePagePull(_:)))
            scroll.pinchGestureRecognizer?.isEnabled = false
            let pinch = NotebookPinchGesture(target: self, action: #selector(zoomNotebook(_:)))
            pinch.requiresExclusiveTouchType = false
            scroll.addGestureRecognizer(pinch)
            scroll.addGestureRecognizer(CanvasLongPress())
            paperStack.backgroundColor = .clear
            scroll.addSubview(paperStack)

            let track = CAShapeLayer()
            let path = UIBezierPath(arcCenter: CGPoint(x: 14, y: 14), radius: 11,
                                    startAngle: -.pi / 2, endAngle: .pi * 1.5, clockwise: true).cgPath
            for ring in [track, pullRing] {
                ring.frame = pullIndicator.bounds
                ring.path = path
                ring.fillColor = UIColor.clear.cgColor
                ring.lineWidth = 3
                ring.lineCap = .round
                pullIndicator.layer.addSublayer(ring)
            }
            track.strokeColor = UIColor.systemGray.withAlphaComponent(0.35).cgColor
            pullRing.strokeColor = UIColor.systemBlue.cgColor
            pullRing.strokeEnd = 0
            pullIndicator.isHidden = true
            pullIndicator.isUserInteractionEnabled = false
            pullIndicator.accessibilityElementsHidden = true
            scroll.addSubview(pullIndicator)
        }

        func update(pages: [UUID], initialPage: UUID?, request: NotebookScrollRequest?,
                    didShowPage: @escaping (UUID) -> Void, didPullPastEnd: @escaping () -> Void,
                    content: @escaping (UUID) -> Page) {
            self.content = content
            self.didShowPage = didShowPage
            self.didPullPastEnd = didPullPastEnd
            if viewportSize == .zero { self.initialPage = initialPage }
            if let request, request.id != processedRequest { pendingRequest = request }

            if self.pages != pages {
                let current = visiblePage
                let previousIndex = current.flatMap { self.pages.firstIndex(of: $0) }
                self.pages = pages
                mountedRange = nil
                updateStackSize()
                if pendingRequest == nil, let current, let index = pages.firstIndex(of: current),
                   index != previousIndex, viewportSize != .zero {
                    scrollTo(current, animated: false)
                }
            }

            needsRefresh = true
            if !scroll.isDragging && !scroll.isDecelerating && pinchScale == nil { refreshMountedPages() }
            if viewportSize != .zero { processRequest() }
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            let size = scroll.bounds.size
            guard size.width > 0, size.height > 0, !isLayingOut else { return }
            let previous = viewportSize
            guard size != previous else { return }

            isLayingOut = true
            let fitted = previous == .zero || abs(scroll.zoomScale - scroll.minimumZoomScale) < 0.001
            let oldScale = scroll.zoomScale
            let oldCenter = CGPoint(x: (scroll.contentOffset.x + previous.width / 2) / oldScale,
                                    y: (scroll.contentOffset.y + previous.height / 2) / oldScale)
            viewportSize = size
            updateStackSize()
            // Keep the zoom baseline during a pinch or while an enlarged page is visible.
            let wasZoomed = oldScale > scroll.minimumZoomScale * 1.01
            if previous == .zero || (!wasZoomed && pinchScale == nil) || size.width != previous.width {
                scroll.minimumZoomScale = min(1, max(1, size.width) / paperStack.bounds.width,
                                              max(1, size.height) / stride)
            }
            scroll.setZoomScale(fitted ? scroll.minimumZoomScale : max(scroll.minimumZoomScale, oldScale), animated: false)
            centerStack()
            if previous == .zero {
                let page = initialPage.flatMap { pages.contains($0) ? $0 : nil } ?? pages.first
                initialPage = nil
                if let page { scrollTo(page, animated: false) }
            } else {
                let target = CGPoint(x: oldCenter.x * scroll.zoomScale - size.width / 2,
                                     y: oldCenter.y * scroll.zoomScale - size.height / 2)
                scroll.setContentOffset(clamped(target), animated: false)
            }
            isLayingOut = false
            updateVisiblePages()
            processRequest()
        }

        @objc private func zoomNotebook(_ gesture: NotebookPinchGesture) {
            switch gesture.state {
            case .began:
                pinchAnchor = paperStack.convert(gesture.center, from: scroll)
                pinchScale = scroll.zoomScale
                scroll.panGestureRecognizer.isEnabled = false
            case .ended, .cancelled, .failed:
                pinchScale = nil
                scroll.panGestureRecognizer.isEnabled = true
                refreshMountedPages()
                return
            default:
                break
            }

            guard let pinchScale else { return }
            let center = gesture.center
            let focus = CGPoint(x: center.x - scroll.bounds.minX, y: center.y - scroll.bounds.minY)
            let scale = min(scroll.maximumZoomScale, max(scroll.minimumZoomScale, pinchScale * gesture.scale))
            scroll.setZoomScale(scale, animated: false)
            let anchored = scroll.convert(pinchAnchor, from: paperStack)
            let offset = CGPoint(x: anchored.x - focus.x, y: anchored.y - focus.y)
            scroll.setContentOffset(clamped(offset), animated: false)
        }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { paperStack }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            updateVisiblePages()
            let pan = scroll.panGestureRecognizer
            guard pan.state == .changed, pan.numberOfTouches == 1, pinchScale == nil,
                  !isLayingOut, !pages.isEmpty else { return }
            let bottom = clamped(scroll.contentOffset).y
            let distance = max(0, scroll.contentOffset.y - bottom)
            pullIndicator.center = CGPoint(x: scroll.bounds.midX,
                                           y: bottom + viewportSize.height + 16)
            setPullProgress(min(1, distance / pullThreshold))
        }

        @objc private func handlePagePull(_ pan: UIPanGestureRecognizer) {
            switch pan.state {
            case .ended:
                let last = pages.last
                let ready = pullRing.strokeEnd == 1 && pinchScale == nil
                setPullProgress(0)
                guard ready, let last else { return }
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.viewIfLoaded?.window != nil, self.pages.last == last else { return }
                    self.didPullPastEnd?()
                }
            case .began, .cancelled, .failed:
                setPullProgress(0)
            case .changed:
                if pan.numberOfTouches != 1 { setPullProgress(0) }
            default:
                break
            }
        }

        private func setPullProgress(_ progress: CGFloat) {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            pullRing.strokeEnd = progress
            CATransaction.commit()
            pullIndicator.isHidden = progress == 0
        }

        func scrollViewDidZoom(_ scrollView: UIScrollView) {
            centerStack()
            updateVisiblePages()
        }

        func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
            refreshMountedPages()
        }

        func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { refreshMountedPages() }

        func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
            if !decelerate { refreshMountedPages() }
        }

        func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) { refreshMountedPages() }

        private func updateStackSize() {
            let base = CGSize(width: Paper.size.width + gutter, height: stride * CGFloat(max(1, pages.count)))
            let scaled = CGSize(width: base.width * scroll.zoomScale, height: base.height * scroll.zoomScale)
            paperStack.bounds = CGRect(origin: .zero, size: base)
            paperStack.center = CGPoint(x: scaled.width / 2, y: scaled.height / 2)
            scroll.contentSize = scaled
            centerStack()
        }

        private func centerStack() {
            let x = max(0, (viewportSize.width - scroll.contentSize.width) / 2)
            let y = max(0, (viewportSize.height - scroll.contentSize.height) / 2)
            let insets = UIEdgeInsets(top: y, left: x, bottom: y, right: x)
            if scroll.contentInset != insets { scroll.contentInset = insets }
        }

        private func processRequest() {
            guard let request = pendingRequest, pages.contains(request.page) else { return }
            pendingRequest = nil
            processedRequest = request.id
            if request.fit { scroll.setZoomScale(scroll.minimumZoomScale, animated: false) }
            scrollTo(request.page, animated: request.animated)
        }

        private func scrollTo(_ page: UUID, animated: Bool) {
            guard let index = pages.firstIndex(of: page) else { return }
            let y = CGFloat(index) * stride * scroll.zoomScale
            let horizontalCenter = (scroll.contentSize.width - viewportSize.width) / 2
            scroll.setContentOffset(clamped(CGPoint(x: horizontalCenter, y: y)), animated: animated)
            updateVisiblePages()
        }

        private func clamped(_ offset: CGPoint) -> CGPoint {
            CGPoint(x: min(max(-scroll.contentInset.left, offset.x),
                           max(-scroll.contentInset.left, scroll.contentSize.width - viewportSize.width + scroll.contentInset.right)),
                    y: min(max(-scroll.contentInset.top, offset.y),
                           max(-scroll.contentInset.top, scroll.contentSize.height - viewportSize.height + scroll.contentInset.bottom)))
        }

        private func updateVisiblePages() {
            guard !isLayingOut, viewportSize != .zero, !pages.isEmpty, let content else { return }
            let pageHeight = stride * scroll.zoomScale
            let top = scroll.contentOffset.y
            let bottom = top + viewportSize.height
            let first = pageIndex(at: top / pageHeight)
            let last = pageIndex(at: bottom / pageHeight)
            let range = max(0, first - 2)...min(pages.count - 1, last + 2)
            if mountedRange != range {
                mountedRange = range
                mountPages(in: range, content: content)
            }

            let page = pages[pageIndex(at: (top + viewportSize.height / 2) / pageHeight)]
            if page != visiblePage {
                visiblePage = page
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.visiblePage == page else { return }
                    self.didShowPage?(page)
                }
            }
        }

        private func mountPages(in range: ClosedRange<Int>, content: (UUID) -> Page) {
            let keep = Set(pages[range])

            for page in Array(mounted.keys) where !keep.contains(page) {
                guard let host = mounted.removeValue(forKey: page) else { continue }
                host.willMove(toParent: nil)
                host.view.removeFromSuperview()
                host.removeFromParent()
            }

            for index in range {
                let page = pages[index]
                let frame = CGRect(x: gutter / 2, y: CGFloat(index) * stride + gutter / 2,
                                   width: Paper.size.width, height: Paper.size.height)
                if let host = mounted[page] {
                    if host.view.frame != frame { host.view.frame = frame }
                } else {
                    let host = UIHostingController(rootView: content(page))
                    host.safeAreaRegions = []
                    host.view.backgroundColor = .clear
                    host.view.frame = frame
                    addChild(host)
                    paperStack.addSubview(host.view)
                    host.didMove(toParent: self)
                    mounted[page] = host
                }
            }

        }

        private func pageIndex(at fraction: CGFloat) -> Int {
            Int(max(0, min(CGFloat(pages.count - 1), floor(fraction))))
        }

        private func refreshMountedPages() {
            guard needsRefresh, let content else { return }
            needsRefresh = false
            for (page, host) in mounted { host.rootView = content(page) }
            updateVisiblePages()
        }
    }
}

final class PaperScrollView: UIScrollView, UIScrollViewDelegate {
    let sheet: UIView
    let grid: GridView
    let canvas: WritingCanvas
    private let paperSize: CGSize
    private let board: Bool
    private var previousSize = CGSize.zero

    init(board: Bool) {
        self.board = board
        let size = board ? Paper.boardSize : Paper.size
        paperSize = size
        let frame = CGRect(origin: .zero, size: size)
        sheet = UIView(frame: frame)
        grid = board ? BoardGridView(frame: frame) : GridView(frame: frame)
        canvas = WritingCanvas(frame: frame)
        super.init(frame: .zero)
        backgroundColor = .clear
        delegate = self
        maximumZoomScale = 3
        panGestureRecognizer.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        if board {
            addGestureRecognizer(CanvasLongPress())
        } else {
            isScrollEnabled = false
            pinchGestureRecognizer?.isEnabled = false
            showsHorizontalScrollIndicator = false
            showsVerticalScrollIndicator = false
        }
        delaysContentTouches = false
        contentInsetAdjustmentBehavior = .never
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.isScrollEnabled = false
        canvas.pinchGestureRecognizer?.isEnabled = false
        canvas.drawingPolicy = .pencilOnly
        canvas.accessibilityLabel = "Лист для рукописного ввода"
        grid.isUserInteractionEnabled = false
        sheet.clipsToBounds = true
        sheet.addSubview(grid)
        sheet.addSubview(canvas)
        addSubview(sheet)
        contentSize = paperSize
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) unavailable") }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard board, bounds.width > 0, bounds.height > 0 else { return }
        if bounds.size != previousSize {
            let fit = min(bounds.width / paperSize.width, bounds.height / paperSize.height)
            let initial = previousSize == .zero
            let wasFitted = initial || abs(zoomScale - minimumZoomScale) < 0.001
            previousSize = bounds.size
            maximumZoomScale = max(3, fit)
            minimumZoomScale = fit
            if initial {
                zoomScale = max(fit, 0.6)
                contentOffset = CGPoint(x: max(0, (contentSize.width - bounds.width) / 2),
                                        y: max(0, (contentSize.height - bounds.height) / 2))
            } else if wasFitted || zoomScale < fit {
                zoomScale = fit
            }
        }
        centerPaper()
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { board ? sheet : nil }

    func scrollViewDidZoom(_ scrollView: UIScrollView) { centerPaper() }

    private func centerPaper() {
        let horizontal = max(0, (bounds.width - contentSize.width) / 2)
        let vertical = max(0, (bounds.height - contentSize.height) / 2)
        let insets = UIEdgeInsets(top: vertical, left: horizontal, bottom: vertical, right: horizontal)
        if contentInset != insets { contentInset = insets }
    }
}

struct PaperEditor: UIViewRepresentable {
    let drawing: PKDrawing
    let externalRevision: Int
    var text = ""
    let tool: WritingTool
    let figure: DrawingFigure
    let eraserMode: EraserMode
    let dark: Bool
    let style: PaperStyle
    let ink: UIColor
    let neutralInk: Bool
    let width: CGFloat
    let ruler: Bool
    let straighten: Bool
    let scratchErase: Bool
    var board = false
    var backgroundPage: PDFPage?
    let onPencilTouch: () -> Void
    let onFingerTap: () -> Void
    let didChange: (PKDrawing) -> Void
    let registerCanvas: (WritingCanvas) -> Void

    final class Coordinator: NSObject, PKCanvasViewDelegate, UIGestureRecognizerDelegate {
        var onFingerTap: (() -> Void)?
        @objc func fingerTapped() { onFingerTap?() }

        var didChange: (PKDrawing) -> Void
        fileprivate let pencilHold = PencilHold(target: nil, action: nil)
        fileprivate let strokeEraser = StrokeEraserGesture(target: nil, action: nil)
        fileprivate let figureGesture = FigureGesture(target: nil, action: nil)
        var selectedTool: WritingTool?
        var eraserMode: EraserMode?
        var ink: UIColor?
        var width: CGFloat?
        var straighten = false
        var scratchErase = true
        var ruler = false
        private var pendingStroke: (count: Int, tool: WritingTool)?
        private var isReplacing = false
        private var renderingShape = false
        fileprivate var externalRevision = 0
        private var externalDrawing: PKDrawing?

        init(didChange: @escaping (PKDrawing) -> Void) { self.didChange = didChange }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool { true }

        func canvasViewDidBeginUsingTool(_ canvasView: PKCanvasView) {
            pendingStroke = nil
            guard let selectedTool, selectedTool.drawsInk else { return }
            pendingStroke = (canvasView.drawing.strokes.count, selectedTool)
        }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            guard !isReplacing, !strokeEraser.isErasing, !figureGesture.isTransforming else { return }
            if let externalDrawing {
                if externalDrawing == canvasView.drawing { return }
                self.externalDrawing = nil
            }
            figureGesture.drawingDidChange(canvasView.drawing)
            let strokes = canvasView.drawing.strokes
            if let pendingStroke, strokes.count > pendingStroke.count {
                guard !pencilHold.isTouching else { return }
                self.pendingStroke = nil
                if let canvas = canvasView as? WritingCanvas,
                   strokes.count == pendingStroke.count + 1, let last = strokes.last {
                    let older = strokes.dropLast()
                    let tool = pendingStroke.tool
                    if let shape = pencilHold.shape {
                        renderingShape = true
                        replace(canvas, with: Array(older) + [shape])
                    } else if scratchErase && !ruler && tool != .highlighter,
                       let remaining = last.erasingStrokes(in: older, pencilTrace: pencilHold.completedTrace) {
                        replace(canvas, with: remaining, undo: PKDrawing(strokes: Array(older)))
                    } else if straighten && tool != .highlighter,
                              let straight = last.straightened() {
                        replace(canvas, with: Array(older) + [straight])
                    }
                }
            }
            didChange(canvasView.drawing)
        }

        func canvasViewDidFinishRendering(_ canvasView: PKCanvasView) {
            if renderingShape {
                renderingShape = false
                pencilHold.clearPreview()
            }
        }

        fileprivate func applyExternalDrawing(_ drawing: PKDrawing, revision: Int, to canvas: WritingCanvas) {
            guard revision != externalRevision else { return }
            externalRevision = revision
            guard drawing != canvas.drawing else { return }
            pendingStroke = nil
            figureGesture.drawingDidChange(drawing)
            externalDrawing = drawing
            canvas.undoManager?.removeAllActions()
            canvas.drawing = drawing
        }

        fileprivate func commitFigureEdit(_ drawing: PKDrawing, to canvas: WritingCanvas) {
            pendingStroke = nil
            if drawing != canvas.drawing {
                isReplacing = true
                canvas.replaceDrawing(drawing)
                isReplacing = false
            }
            didChange(canvas.drawing)
        }

        fileprivate func finishHeldShape(on canvas: WritingCanvas) {
            if let pendingStroke, canvas.drawing.strokes.count > pendingStroke.count {
                canvasViewDrawingDidChange(canvas)
            }
        }

        private func replace(_ canvas: WritingCanvas, with strokes: [PKStroke], undo: PKDrawing? = nil) {
            isReplacing = true
            defer { isReplacing = false }
            canvas.replaceDrawing(PKDrawing(strokes: strokes), undoDrawing: undo)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(didChange: didChange) }

    func makeUIView(context: Context) -> PaperScrollView {
        let view = PaperScrollView(board: board)
        view.canvas.drawing = drawing
        context.coordinator.externalRevision = externalRevision
        view.canvas.delegate = context.coordinator
        let strokeEraser = context.coordinator.strokeEraser
        strokeEraser.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.pencil.rawValue)]
        strokeEraser.isEnabled = false
        strokeEraser.didErase = { [weak coordinator = context.coordinator] in coordinator?.didChange($0) }
        view.canvas.addGestureRecognizer(strokeEraser)
        let figures = context.coordinator.figureGesture
        figures.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.pencil.rawValue)]
        figures.isEnabled = false
        figures.didCommit = { [weak coordinator = context.coordinator] canvas, drawing in
            coordinator?.commitFigureEdit(drawing, to: canvas)
        }
        view.canvas.addGestureRecognizer(figures)
        figures.attach(to: view.canvas)
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.fingerTapped))
        tap.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        tap.cancelsTouchesInView = false
        tap.delegate = context.coordinator
        view.addGestureRecognizer(tap)
        let hold = context.coordinator.pencilHold
        hold.delegate = context.coordinator
        hold.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.pencil.rawValue)]
        hold.cancelsTouchesInView = false
        view.canvas.addGestureRecognizer(hold)
        hold.didLift = { [weak coordinator = context.coordinator, weak canvas = view.canvas] in
            DispatchQueue.main.async {
                if let canvas { coordinator?.finishHeldShape(on: canvas) }
            }
        }
        DispatchQueue.main.async { [weak canvas = view.canvas] in
            if let canvas { registerCanvas(canvas) }
        }
        return view
    }

    func updateUIView(_ view: PaperScrollView, context: Context) {
        let coordinator = context.coordinator
        let darkInk = dark && backgroundPage == nil
        let previewInk = Paper.previewInk(tool.inkColor(ink), neutral: neutralInk && tool != .highlighter, dark: darkInk)
        coordinator.didChange = didChange
        coordinator.pencilHold.didTouchPencil = onPencilTouch
        coordinator.onFingerTap = onFingerTap
        coordinator.applyExternalDrawing(drawing, revision: externalRevision, to: view.canvas)
        coordinator.straighten = straighten
        coordinator.scratchErase = scratchErase
        coordinator.ruler = ruler
        if view.canvas.isRulerActive != ruler { view.canvas.isRulerActive = ruler }
        let erasesStrokes = tool == .eraser && eraserMode == .strokes
        if coordinator.strokeEraser.isEnabled != erasesStrokes {
            coordinator.strokeEraser.isEnabled = erasesStrokes
        }
        coordinator.strokeEraser.width = width
        let drawsFigure = tool == .figure || tool == .line
        let shapes = coordinator.figureGesture
        let usesSelection = drawsFigure || tool == .lasso
        if shapes.isEnabled != usesSelection {
            shapes.isEnabled = usesSelection
            if !usesSelection { shapes.clearSelection() }
        }
        shapes.usesLasso = tool == .lasso
        shapes.didTouchPencil = onPencilTouch
        shapes.figure = tool == .line ? .line : figure
        shapes.ink = ink
        shapes.previewInk = previewInk
        shapes.width = width
        coordinator.pencilHold.previewInk = previewInk
        coordinator.pencilHold.tracksShapes = !ruler && tool.drawsInk && !drawsFigure && tool != .highlighter
        if coordinator.selectedTool != tool || coordinator.ink != ink || coordinator.width != width || coordinator.eraserMode != eraserMode {
            view.canvas.tool = tool.pencilTool(color: ink, width: width, eraserMode: eraserMode)
            coordinator.selectedTool = tool
            coordinator.ink = ink
            coordinator.width = width
            coordinator.eraserMode = eraserMode
        }
        let usesPencilKit = !erasesStrokes && !usesSelection
        if view.canvas.drawingGestureRecognizer.isEnabled != usesPencilKit {
            view.canvas.drawingGestureRecognizer.isEnabled = usesPencilKit
        }
        let appearance: UIUserInterfaceStyle = darkInk ? .dark : .light
        if view.overrideUserInterfaceStyle != appearance {
            view.overrideUserInterfaceStyle = appearance
        }
        view.grid.dark = darkInk
        view.grid.style = style
        view.grid.text = text
        view.grid.backgroundPage = backgroundPage
    }
}


extension PKStroke {
    func straightened() -> PKStroke? {
        guard mask == nil, let first = path.first, let last = path.last else { return nil }
        let vector = CGPoint(x: last.location.x - first.location.x, y: last.location.y - first.location.y)
        let length = hypot(vector.x, vector.y)
        guard lineCandidate(path.lazy.map(\.location), from: first.location, along: vector, length: length) else {
            return nil
        }

        let end = axisAlignedLineEnd(from: first.location, to: last.location)
        let middle = path[path.count / 2]
        let samples = (0...8).map { index in
            let fraction = CGFloat(index) / 8
            let location = CGPoint(x: first.location.x + (end.x - first.location.x) * fraction,
                                   y: first.location.y + (end.y - first.location.y) * fraction)
            return PKStrokePoint(location: location, timeOffset: last.timeOffset * Double(fraction),
                                 size: middle.size, opacity: middle.opacity, force: middle.force,
                                 azimuth: middle.azimuth, altitude: middle.altitude)
        }
        return PKStroke(ink: ink, path: PKStrokePath(controlPoints: samples, creationDate: path.creationDate),
                        transform: transform, mask: nil, randomSeed: randomSeed)
    }
}
