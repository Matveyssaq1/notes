import PencilKit

func eraserSweep(points: [CGPoint], width: CGFloat) -> CGPath {
    guard let start = points.first else { return CGMutablePath() }
    if points.allSatisfy({ $0 == start }) {
        let radius = width / 2
        return CGPath(ellipseIn: CGRect(x: start.x - radius, y: start.y - radius, width: width, height: width), transform: nil)
    }
    let path = CGMutablePath()
    path.addLines(between: points)
    return path.copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 1)
}

extension PKStroke {
    // Compose in page coordinates: the stroke's existing transform and partial
    // eraser mask must survive a lasso move or rotation.
    func applyingPageTransform(_ pageTransform: CGAffineTransform) -> PKStroke {
        PKStroke(ink: ink, path: path, transform: transform.concatenating(pageTransform),
                 mask: mask, randomSeed: randomSeed)
    }

    func isHit(by sweep: CGPath, bounds: CGRect) -> Bool {
        guard bounds.intersects(renderBounds) else { return false }
        var inverse = transform.inverted()
        guard let localSweep = sweep.copy(using: &inverse) else { return false }
        let area = mask.map { mask in
            #if canImport(UIKit)
            let evenOdd = mask.usesEvenOddFillRule
            #else
            let evenOdd = mask.windingRule == .evenOdd
            #endif
            let visible = evenOdd ? mask.cgPath.normalized(using: .evenOdd) : mask.cgPath
            return localSweep.intersection(visible, using: .winding)
        } ?? localSweep
        guard !area.isEmpty else { return false }
        let areaBounds = area.boundingBoxOfPath
        let scale = max(1, hypot(transform.a, transform.b), hypot(transform.c, transform.d))
        let samples = path.interpolatedPoints(by: .distance(2 / scale))
        return samples.contains(where: touches) || path.last.map(touches) == true

        func touches(_ sample: PKStrokePoint) -> Bool {
            let point = sample.location
            let footprint = CGRect(x: point.x - sample.size.width / 2, y: point.y - sample.size.height / 2,
                                   width: sample.size.width, height: sample.size.height)
            return areaBounds.intersects(footprint)
                && area.intersects(CGPath(ellipseIn: footprint, transform: nil), using: .winding)
        }
    }
}

// A scratch is a single back-and-forth gesture with three meaningful passes.
// Run this on the coalesced Pencil coordinates before PencilKit smooths corners.
func scratchCandidate(_ points: [CGPoint]) -> Bool {
    guard points.count >= 4, let first = points.first,
          points.allSatisfy({ $0.x.isFinite && $0.y.isFinite }) else { return false }
    let xs = points.map(\.x), ys = points.map(\.y)
    let w = xs.max()! - xs.min()!, h = ys.max()! - ys.min()!
    let horizontal = w >= h
    let span = max(w, h)
    guard span.isFinite, span >= 18 else { return false }
    let threshold = span * 0.32
    let initial = horizontal ? first.x : first.y
    var extreme = initial
    var previous = initial
    var travel: CGFloat = 0
    var direction: CGFloat = 0
    var turns = 0
    for point in points.dropFirst() {
        let coordinate = horizontal ? point.x : point.y
        travel += abs(coordinate - previous)
        previous = coordinate
        let delta = coordinate - extreme
        if direction == 0 {
            guard abs(delta) >= threshold else { continue }
            direction = delta > 0 ? 1 : -1
            extreme = coordinate
        } else if delta * direction >= 0 {
            extreme = coordinate
        } else if abs(delta) >= threshold {
            turns += 1
            direction = -direction
            extreme = coordinate
        }
    }
    return turns >= 2 && travel >= 2.0 * span
}

extension PKStroke {
    func erasingStrokes(in older: ArraySlice<PKStroke>, pencilTrace: [CGPoint] = []) -> [PKStroke]? {
        guard !older.isEmpty else { return nil }
        let trail: [CGPoint]
        if pencilTrace.count >= 4 {
            trail = pencilTrace
        } else {
            var samples = path.interpolatedPoints(by: .distance(2)).map { $0.location.applying(transform) }
            if let last = path.last?.location.applying(transform), samples.last != last { samples.append(last) }
            trail = samples
        }
        guard scratchCandidate(trail) else { return nil }

        // Test actual ink footprints (including their mask), not just an expanded
        // bounding box. Keep a long underline or drawing spanning the gesture.
        let sweep = eraserSweep(points: trail, width: 3)
        let bounds = sweep.boundingBoxOfPath
        let horizontal = bounds.width >= bounds.height
        let remaining = older.filter { stroke in
            let ink = stroke.renderBounds
            guard bounds.intersects(ink) else { return true }
            let overlap = horizontal
                ? min(bounds.maxX, ink.maxX) - max(bounds.minX, ink.minX)
                : min(bounds.maxY, ink.maxY) - max(bounds.minY, ink.minY)
            let extent = horizontal ? ink.width : ink.height
            guard overlap >= extent * 0.55 else { return true }
            return !stroke.isHit(by: sweep, bounds: bounds)
        }
        // An ordinary mark stays ink when there was nothing underneath it.
        return remaining.count < older.count ? remaining : nil
    }
}
