import AppKit
import PencilKit

// Run with swiftc Polya/StrokeEraser.swift Tests/StrokeEraserChecks.swift -o /tmp/stroke-eraser-checks
@main
struct StrokeEraserChecks {
    static func main() {
        let ink = PKInk(.pen, color: .black)
        let path = PKStrokePath(controlPoints: [0.0, 100.0].map { x in
            PKStrokePoint(location: CGPoint(x: x, y: 20), timeOffset: x / 100,
                          size: CGSize(width: 4, height: 4), opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
        }, creationDate: .now)
        let stroke = PKStroke(ink: ink, path: path)
        let nearby = CGPoint(x: 52, y: 27)
        precondition(!hit(stroke, [nearby], width: 4))
        precondition(hit(stroke, [nearby], width: 16))
        precondition(hit(stroke, [CGPoint(x: 50, y: 4), CGPoint(x: 50, y: 34)], width: 4))
        precondition(!hit(stroke, [CGPoint(x: 50, y: 4), CGPoint(x: 50, y: 12)], width: 4))

        let translated = PKStroke(ink: ink, path: path, transform: CGAffineTransform(translationX: 100, y: 60))
        precondition(!hit(translated, [nearby], width: 16))
        precondition(hit(translated, [CGPoint(x: 152, y: 87)], width: 16))

        let visible = NSBezierPath(rect: CGRect(x: -10, y: 0, width: 120, height: 40))
        visible.appendRect(CGRect(x: 40, y: 10, width: 20, height: 20))
        visible.windingRule = .evenOdd
        let masked = PKStroke(ink: ink, path: path, mask: visible)
        precondition(!hit(masked, [CGPoint(x: 50, y: 20)], width: 8))
        precondition(hit(masked, [CGPoint(x: 25, y: 20)], width: 8))
        let rotation = CGAffineTransform(rotationAngle: .pi / 2)
        let rotated = translated.applyingPageTransform(rotation)
        precondition(rotated.randomSeed == translated.randomSeed)
        precondition(hit(rotated, [CGPoint(x: -80, y: 152)], width: 4))
        precondition(!hit(rotated, [CGPoint(x: 152, y: 80)], width: 4))
        let rotatedMasked = masked.applyingPageTransform(rotation)
        precondition(!hit(rotatedMasked, [CGPoint(x: -20, y: 50)], width: 8))
        precondition(hit(rotatedMasked, [CGPoint(x: -20, y: 25)], width: 8))
        checkScratch(ink: ink)
        print("Stroke hit-testing and transform checks passed")
    }

    static func checkScratch(ink: PKInk) {
        func stroke(_ positions: [CGPoint]) -> PKStroke {
            PKStroke(ink: ink, path: PKStrokePath(controlPoints: positions.enumerated().map { index, point in
                PKStrokePoint(location: point, timeOffset: Double(index) / 120,
                              size: CGSize(width: 2, height: 2), opacity: 1,
                              force: 1, azimuth: 0, altitude: .pi / 2)
            }, creationDate: .now))
        }
        let trace = [CGPoint(x: 0, y: 21), CGPoint(x: 54, y: 22),
                     CGPoint(x: 4, y: 27), CGPoint(x: 50, y: 31)]
        let gesture = stroke(trace)
        let crossed = stroke([CGPoint(x: 27, y: 6), CGPoint(x: 27, y: 39)])
        let nearby = stroke([CGPoint(x: 12, y: 36), CGPoint(x: 47, y: 36)])
        let longLine = stroke([CGPoint(x: -100, y: 24), CGPoint(x: 140, y: 24)])
        let old = [crossed, nearby, longLine]
        precondition(scratchCandidate(trace))
        precondition(!scratchCandidate([CGPoint(x: 0, y: 0), CGPoint(x: 20, y: 1),
                                       CGPoint(x: 40, y: 2), CGPoint(x: 60, y: 0)]))
        precondition(gesture.erasingStrokes(in: old[...], pencilTrace: trace)?.map(\.renderBounds)
                     == [nearby.renderBounds, longLine.renderBounds])
        precondition(gesture.erasingStrokes(in: [nearby, longLine][...], pencilTrace: trace) == nil)
        let rotatedTrace = trace.map { $0.applying(CGAffineTransform(rotationAngle: .pi / 2)) }
        precondition(scratchCandidate(rotatedTrace), "A vertical scratch erases, too")
    }

    static func hit(_ stroke: PKStroke, _ points: [CGPoint], width: CGFloat) -> Bool {
        let sweep = eraserSweep(points: points, width: width)
        return stroke.isHit(by: sweep, bounds: sweep.boundingBoxOfPath)
    }
}
