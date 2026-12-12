import CoreGraphics

enum DrawingFigure: String, CaseIterable {
    case line, arrow, rectangle, ellipse, triangle

    var title: String {
        switch self {
        case .line: "Отрезок"
        case .arrow: "Стрелка"
        case .rectangle: "Прямоугольник"
        case .ellipse: "Овал"
        case .triangle: "Треугольник"
        }
    }

    var icon: String {
        switch self {
        case .line: "line.diagonal"
        case .arrow: "arrow.up.right"
        case .rectangle: "rectangle"
        case .ellipse: "oval"
        case .triangle: "triangle"
        }
    }

    func outline(from start: CGPoint, to end: CGPoint) -> [CGPoint]? {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let length = hypot(dx, dy)
        guard length.isFinite, length >= 4 else { return nil }

        switch self {
        case .line: return [start, end]
        case .arrow:
            let ux = dx / length
            let uy = dy / length
            let head = min(30, length * 0.3)
            let base = CGPoint(x: end.x - ux * head, y: end.y - uy * head)
            let left = CGPoint(x: base.x - uy * head * 0.62, y: base.y + ux * head * 0.62)
            let right = CGPoint(x: base.x + uy * head * 0.62, y: base.y - ux * head * 0.62)
            return [start, end, left, end, right]
        case .rectangle, .ellipse, .triangle:
            let bounds = pointBounds([start, end])
            guard bounds.width >= 4, bounds.height >= 4 else { return nil }
            let upperLeft = CGPoint(x: bounds.minX, y: bounds.minY)
            let lowerRight = CGPoint(x: bounds.maxX, y: bounds.maxY)
            let lowerLeft = CGPoint(x: bounds.minX, y: bounds.maxY)
            switch self {
            case .rectangle:
                return [upperLeft, CGPoint(x: bounds.maxX, y: bounds.minY), lowerRight, lowerLeft, upperLeft]
            case .triangle:
                let top = CGPoint(x: bounds.midX, y: bounds.minY)
                return [top, lowerRight, lowerLeft, top]
            default:
                return (0...64).map { index in
                    let angle = CGFloat(index) / 64 * .pi * 2
                    return CGPoint(x: bounds.midX + bounds.width / 2 * cos(angle),
                                   y: bounds.midY + bounds.height / 2 * sin(angle))
                }
            }
        }
    }
}

struct LineAngleSnap {
    private(set) var angleIndex: Int?

    mutating func endpoint(from start: CGPoint, to point: CGPoint, inside paper: CGRect,
                           minimumLength: CGFloat) -> CGPoint {
        let dx = point.x - start.x
        let dy = point.y - start.y
        let length = hypot(dx, dy)
        let previous = angleIndex
        guard length >= minimumLength else {
            angleIndex = nil
            return point
        }

        let step = CGFloat.pi / 4
        let angle = atan2(dy, dx)
        let nearest = Int((angle / step).rounded())
        func deviation(from index: Int) -> CGFloat {
            let delta = angle - CGFloat(index) * step
            return abs(atan2(sin(delta), cos(delta)))
        }
        if let previous, deviation(from: previous) <= .pi / 60 {
            angleIndex = previous
        } else {
            angleIndex = deviation(from: nearest) <= .pi / 90 ? (nearest + 8) % 8 : nil
        }
        guard let angleIndex else { return point }

        let target = CGFloat(angleIndex) * step
        let u = cos(target)
        let v = sin(target)
        var distance = length
        // Trim along the locked direction at paper edges without changing the angle.
        if abs(u) > 0.0001 {
            distance = min(distance, ((u > 0 ? paper.maxX : paper.minX) - start.x) / u)
        }
        if abs(v) > 0.0001 {
            distance = min(distance, ((v > 0 ? paper.maxY : paper.minY) - start.y) / v)
        }
        distance = max(0, distance)
        return CGPoint(x: start.x + u * distance, y: start.y + v * distance)
    }
}

struct HeldShapeResize {
    private let outline: [CGPoint]
    private let paper: CGRect
    let fixedStart: CGPoint?
    private let center: CGPoint
    private let referenceRadius: CGFloat
    private let responseRadius: CGFloat
    private let scaleLimit: CGFloat

    init(outline: [CGPoint], reference: CGPoint, paper: CGRect, minimumRadius: CGFloat) {
        self.outline = outline
        self.paper = paper
        fixedStart = Self.lineStart(outline)
        let bounds = pointBounds(outline)
        center = CGPoint(x: bounds.midX, y: bounds.midY)
        referenceRadius = hypot(reference.x - center.x, reference.y - center.y)
        responseRadius = max(minimumRadius, referenceRadius)

        let edges: [(extent: CGFloat, room: CGFloat)] = [
            (center.x - bounds.minX, center.x - paper.minX),
            (bounds.maxX - center.x, paper.maxX - center.x),
            (center.y - bounds.minY, center.y - paper.minY),
            (bounds.maxY - center.y, paper.maxY - center.y)
        ]
        let limits = edges.filter { $0.extent > 0 }.map { $0.room / $0.extent }
        scaleLimit = max(1, limits.min() ?? 1)
    }

    func outline(at location: CGPoint) -> [CGPoint] {
        if let fixedStart {
            let end = CGPoint(x: min(max(location.x, paper.minX), paper.maxX),
                              y: min(max(location.y, paper.minY), paper.maxY))
            return (0...8).map { index in
                let t = CGFloat(index) / 8
                return CGPoint(x: fixedStart.x + (end.x - fixedStart.x) * t,
                               y: fixedStart.y + (end.y - fixedStart.y) * t)
            }
        }
        let radius = hypot(location.x - center.x, location.y - center.y)
        let scale = min(scaleLimit, max(0.15, 1 + (radius - referenceRadius) / responseRadius))
        return outline.map { point in
            CGPoint(x: center.x + (point.x - center.x) * scale,
                    y: center.y + (point.y - center.y) * scale)
        }
    }

    private static func lineStart(_ outline: [CGPoint]) -> CGPoint? {
        guard let start = outline.first, let end = outline.last else { return nil }
        let dx = end.x - start.x
        let dy = end.y - start.y
        let length = hypot(dx, dy)
        guard length >= 4, outline.allSatisfy({ point in
            abs(dx * (point.y - start.y) - dy * (point.x - start.x)) / length < 0.01
        }) else { return nil }
        return start
    }
}

func pointBounds(_ points: [CGPoint]) -> CGRect {
    guard let first = points.first else { return .null }
    var minX = first.x, maxX = first.x, minY = first.y, maxY = first.y
    for point in points.dropFirst() {
        minX = min(minX, point.x)
        maxX = max(maxX, point.x)
        minY = min(minY, point.y)
        maxY = max(maxY, point.y)
    }
    return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
}

func shapeOutline(_ points: [CGPoint]) -> [CGPoint]? {
    guard points.count >= 5, let first = points.first, let last = points.last else { return nil }
    let dx = last.x - first.x, dy = last.y - first.y
    let length = hypot(dx, dy)
    if lineCandidate(points, from: first, along: CGPoint(x: dx, y: dy), length: length) {
        let end = axisAlignedLineEnd(from: first, to: last)
        return (0...8).map { index in
            let fraction = CGFloat(index) / 8
            return CGPoint(x: first.x + (end.x - first.x) * fraction,
                           y: first.y + (end.y - first.y) * fraction)
        }
    }

    let bounds = pointBounds(points)
    let shortSide = min(bounds.width, bounds.height)
    guard shortSide >= 24 else { return nil }

    let isClosed = length < shortSide * 0.28
    let tolerance = shortSide * 0.065
    if isClosed, let polygon = polygonCorners(points, tolerance: tolerance) {
        if polygon.count == 3 || length < rectangleShortSide(polygon) * 0.28 {
            return polygonOutline(polygon.count == 4 ? snapRectangleToAxis(polygon) : polygon)
        }
    }
    if let rectangle = openRectangleCorners(points, gap: length, shortSide: shortSide, tolerance: tolerance)
        ?? railFittedRectangle(points, gap: length) {
        return polygonOutline(snapRectangleToAxis(rectangle))
    }

    // Only the rectangle-only fallbacks above accept a wider gap.
    guard isClosed else { return nil }
    let xRadius = bounds.width / 2, yRadius = bounds.height / 2
    let normalized = points.map { CGPoint(x: ($0.x - bounds.midX) / xRadius, y: ($0.y - bounds.midY) / yRadius) }
    guard normalized.filter({ abs(hypot($0.x, $0.y) - 1) > 0.24 }).count * 8 < points.count else { return nil }
    let angles = normalized.map { atan2($0.y, $0.x) }
    let travel = zip(angles, angles.dropFirst()).map { start, end in
        atan2(sin(end - start), cos(end - start))
    }
    let turn = travel.reduce(0, +)
    guard abs(turn) > .pi * 1.7, abs(turn) < .pi * 2.3,
          travel.reduce(0, { $0 + abs($1) }) < .pi * 2.6 else { return nil }
    let circular = max(xRadius, yRadius) / min(xRadius, yRadius) < 1.22
    let radius = (xRadius + yRadius) / 2
    return (0...64).map { index in
        let angle = CGFloat(index) / 64 * .pi * 2
        return CGPoint(x: bounds.midX + (circular ? radius : xRadius) * cos(angle),
                       y: bounds.midY + (circular ? radius : yRadius) * sin(angle))
    }
}

private func polygonOutline(_ vertices: [CGPoint]) -> [CGPoint] {
    let fractions: [CGFloat] = [0, 0.04, 0.5, 0.96]
    return zip(vertices, Array(vertices.dropFirst()) + [vertices[0]]).flatMap { start, end in
        fractions.map { fraction in
            CGPoint(x: start.x + (end.x - start.x) * fraction,
                    y: start.y + (end.y - start.y) * fraction)
        }
    } + [vertices[0]]
}

private func openRectangleCorners(_ points: [CGPoint], gap: CGFloat, shortSide: CGFloat,
                                  tolerance: CGFloat) -> [CGPoint]? {
    guard gap > 0, gap <= shortSide * 0.55 else { return nil }
    // Simplify the actual open trace, without treating the gap as a drawn segment.
    let trace = simplify(points[...], tolerance: tolerance, measureToSegment: true)
    guard trace.count == 5 || trace.count == 6 else { return nil }
    let edges = zip(trace, trace.dropFirst()).map { delta(from: $0, to: $1) }
    let lengths = edges.map { hypot($0.x, $0.y) }
    guard lengths.allSatisfy({ $0 >= max(2, tolerance * 0.9) }) else { return nil }
    let directions = zip(edges, lengths).map { CGPoint(x: $0.x / $1, y: $0.y / $1) }
    // All observed corners must turn in the same direction and be near 90°.
    let turns = zip(directions, directions.dropFirst()).map { first, second in
        (sin: cross(first, second), cos: dot(first, second))
    }
    guard let turn = turns.first, turns.allSatisfy({ abs($0.cos) < 0.30 && $0.sin * turn.sin > 0 })
    else { return nil }

    let first = trace[0], last = trace[trace.count - 1]
    let startDirection = directions[0], endDirection = directions[directions.count - 1]
    let vertices: [CGPoint]
    let missing: CGFloat
    if trace.count == 5 {
        // The Pencil stopped short of the starting corner. Complete that corner at
        // the intersection of the first and last side, not across the diagonal gap.
        let divisor = cross(startDirection, endDirection)
        guard -divisor * turn.sin > 0.8 else { return nil }
        let offset = cross(delta(from: first, to: last), endDirection) / divisor
        let corner = CGPoint(x: first.x + offset * startDirection.x,
                             y: first.y + offset * startDirection.y)
        let tail = dot(delta(from: last, to: corner), endDirection)
        guard offset <= tolerance, tail >= -tolerance else { return nil }
        vertices = [corner] + Array(trace.dropFirst().dropLast())
        missing = abs(offset) + abs(tail)
    } else {
        // The stroke began and ended partway through the same side.
        let closing = delta(from: last, to: first)
        guard dot(startDirection, endDirection) > 0.95,
              abs(cross(closing, startDirection)) <= tolerance * 1.6,
              dot(closing, startDirection) >= -tolerance else { return nil }
        vertices = Array(trace.dropFirst().dropLast())
        missing = gap
    }
    guard let rectangle = rectangularCorners(vertices) else { return nil }
    let side = rectangleShortSide(rectangle)
    guard side >= 24, missing <= side * 0.45 else { return nil }
    return rectangle
}

// A rounded or bowed rectangle need not simplify to exactly four vertices.
// Test oriented boxes for four actual straight-ish rails, without synthesizing
// observations across the opening or letting a stray start determine the bounds.
private func railFittedRectangle(_ points: [CGPoint], gap: CGFloat) -> [CGPoint]? {
    let count = 121
    guard let samples = evenlySpacedTrace(points, count: count) else { return nil }
    var best: (score: CGFloat, corners: [CGPoint])?
    for degrees in stride(from: -45, to: 45, by: 3) {
        let angle = CGFloat(degrees) * .pi / 180
        let u = cos(angle), v = sin(angle)
        let projected = samples.map { CGPoint(x: $0.x * u + $0.y * v, y: -$0.x * v + $0.y * u) }
        let xs = projected.map(\.x).sorted(), ys = projected.map(\.y).sorted()
        let lo = 5, hi = count - 1 - lo
        let x = xs[lo], y = ys[lo], w = xs[hi] - x, h = ys[hi] - y
        let short = min(w, h)
        guard short >= 24, gap <= 0.45 * short else { continue }
        let normalized = projected.map { CGPoint(x: ($0.x - x) / w, y: ($0.y - y) / h) }
        guard let score = rectangleRailScore(normalized, width: w, height: h),
              score > (best?.score ?? -.infinity) else { continue }
        let corners = [CGPoint(x: x, y: y), CGPoint(x: x + w, y: y),
                       CGPoint(x: x + w, y: y + h), CGPoint(x: x, y: y + h)]
        best = (score, corners.map { CGPoint(x: $0.x * u - $0.y * v, y: $0.x * v + $0.y * u) })
    }
    return best?.corners
}

private func rectangleRailScore(_ points: [CGPoint], width: CGFloat, height: CGFloat) -> CGFloat? {
    guard let first = points.first, let last = points.last else { return nil }
    let short = min(width, height)
    let perimeter = 2 * (width + height)
    func nearestSide(_ p: CGPoint) -> (index: Int, distance: CGFloat) {
        let offsets = [abs(p.x) * width, abs(p.x - 1) * width, abs(p.y) * height, abs(p.y - 1) * height]
        let index = offsets.indices.min { offsets[$0] < offsets[$1] } ?? 0
        return (index, offsets[index])
    }
    func perimeterPosition(_ p: CGPoint) -> CGFloat {
        let x = min(1, max(0, p.x)) * width, y = min(1, max(0, p.y)) * height
        switch nearestSide(p).index {
        case 0: return perimeter - y
        case 1: return width + y
        case 2: return x
        default: return 2 * width + height - x
        }
    }
    let endpointSpan = abs(perimeterPosition(first) - perimeterPosition(last))
    guard min(endpointSpan, perimeter - endpointSpan) <= 0.46 * short else { return nil }

    var winding: CGFloat = 0, totalTurn: CGFloat = 0, railError: CGFloat = 0
    var straight = 0, near = 0
    var previousAngle = atan2(first.y - 0.5, first.x - 0.5)
    var railMin = Array(repeating: CGFloat.infinity, count: 4)
    var railMax = Array(repeating: -CGFloat.infinity, count: 4)
    var occupied = Array(repeating: 0, count: 4)
    for (i, p) in points.enumerated() {
        let angle = atan2(p.y - 0.5, p.x - 0.5)
        let turn = atan2(sin(angle - previousAngle), cos(angle - previousAngle))
        previousAngle = angle
        winding += turn
        totalTurn += abs(turn)

        let rail = nearestSide(p)
        railError += min(0.4, rail.distance / short)
        if rail.distance <= 0.115 * short { near += 1 }
        guard rail.distance <= 0.095 * short else { continue }

        // Local direction is measured in box coordinates so a narrow oval cannot
        // masquerade as two long straight edges plus two short sides.
        let tangent = delta(from: points[max(0, i - 2)], to: points[min(points.count - 1, i + 2)])
        let parallel = rail.index < 2 ? abs(tangent.y) : abs(tangent.x)
        let normal = rail.index < 2 ? abs(tangent.x) : abs(tangent.y)
        let position = rail.index < 2 ? p.y : p.x
        guard parallel > 0, normal <= 0.48 * parallel, (-0.04...1.04).contains(position) else { continue }
        straight += 1
        railMin[rail.index] = min(railMin[rail.index], position)
        railMax[rail.index] = max(railMax[rail.index], position)
        let bin = min(11, max(0, Int(position * 12)))
        occupied[rail.index] |= 1 << bin
    }

    let fullTurn = 2 * CGFloat.pi
    guard (0.84 * fullTurn...1.12 * fullTurn).contains(abs(winding)),
          totalTurn - abs(winding) <= 0.20 * fullTurn,
          occupied.allSatisfy({ $0.nonzeroBitCount >= 6 }) else { return nil }
    let strengths = zip(railMin, railMax).map { $1 - $0 }
    guard let weakest = strengths.min(), weakest >= 0.46 else { return nil }
    let count = CGFloat(points.count), straightness = CGFloat(straight) / count
    guard straightness >= 0.68, CGFloat(near) / count >= 0.80 else { return nil }
    return straightness + 0.20 * weakest - railError / count
}

private func evenlySpacedTrace(_ points: [CGPoint], count: Int) -> [CGPoint]? {
    guard points.count > 1, points.allSatisfy({ $0.x.isFinite && $0.y.isFinite }) else { return nil }
    var lengths: [CGFloat] = [0]
    for (a, b) in zip(points, points.dropFirst()) { lengths.append(lengths.last! + distance(a, b)) }
    guard let length = lengths.last, length.isFinite, length >= 60 else { return nil }
    var segment = 1
    return (0..<count).map { i in
        let offset = length * CGFloat(i) / CGFloat(count - 1)
        while segment < points.count - 1 && lengths[segment] < offset { segment += 1 }
        let a = points[segment - 1], b = points[segment]
        let fraction = (offset - lengths[segment - 1]) / max(0.0001, lengths[segment] - lengths[segment - 1])
        return CGPoint(x: a.x + (b.x - a.x) * fraction, y: a.y + (b.y - a.y) * fraction)
    }
}

private func rectangleShortSide(_ rectangle: [CGPoint]) -> CGFloat {
    min(distance(rectangle[0], rectangle[1]), distance(rectangle[1], rectangle[2]))
}

private func delta(from start: CGPoint, to end: CGPoint) -> CGPoint {
    CGPoint(x: end.x - start.x, y: end.y - start.y)
}

private func cross(_ a: CGPoint, _ b: CGPoint) -> CGFloat { a.x * b.y - a.y * b.x }
private func dot(_ a: CGPoint, _ b: CGPoint) -> CGFloat { a.x * b.x + a.y * b.y }

private func polygonCorners(_ points: [CGPoint], tolerance: CGFloat) -> [CGPoint]? {
    let first = points[0]
    guard let far = points.indices.max(by: { distance(points[$0], first) < distance(points[$1], first) }),
          let opposite = points.indices.max(by: { distance(points[$0], points[far]) < distance(points[$1], points[far]) }) else { return nil }
    let start = min(far, opposite), end = max(far, opposite)
    guard start < end else { return nil }
    let wrap = Array(points[end...]) + Array(points[...start])
    let corners = simplify(points[start...end], tolerance: tolerance).dropLast()
        + simplify(wrap[...], tolerance: tolerance).dropLast()
    guard corners.count == 3 || corners.count == 4 else { return nil }
    let vertices = Array(corners)
    let edges = vertices.indices.map { index in
        let start = vertices[index], end = vertices[(index + 1) % vertices.count]
        return CGPoint(x: end.x - start.x, y: end.y - start.y)
    }
    let lengths = edges.map { hypot($0.x, $0.y) }
    guard lengths.allSatisfy({ $0 > tolerance * 5 }) else { return nil }
    let angleCosines = edges.indices.map { index in
        let next = (index + 1) % edges.count
        return abs(edges[index].x * edges[next].x + edges[index].y * edges[next].y) / (lengths[index] * lengths[next])
    }
    if vertices.count == 3 { return angleCosines.allSatisfy { $0 < 0.95 } ? vertices : nil }
    return rectangularCorners(vertices)
}

private func rectangularCorners(_ vertices: [CGPoint]) -> [CGPoint]? {
    let directions = vertices.indices.map { delta(from: vertices[$0], to: vertices[($0 + 1) % vertices.count]) }
    let lengths = directions.map { hypot($0.x, $0.y) }
    guard lengths.allSatisfy({ $0 > 0 }) else { return nil }
    let units = zip(directions, lengths).map { CGPoint(x: $0.x / $1, y: $0.y / $1) }
    guard units.indices.allSatisfy({ abs(dot(units[$0], units[($0 + 1) % units.count])) < 0.30 })
    else { return nil }

    let u = units[0]
    let projected = vertices.map { CGPoint(x: $0.x * u.x + $0.y * u.y, y: -$0.x * u.y + $0.y * u.x) }
    let bounds = pointBounds(projected)
    return projected.map { point in
        let x = point.x < bounds.midX ? bounds.minX : bounds.maxX
        let y = point.y < bounds.midY ? bounds.minY : bounds.maxY
        return CGPoint(x: x * u.x - y * u.y, y: x * u.y + y * u.x)
    }
}

private func simplify(_ points: ArraySlice<CGPoint>, tolerance: CGFloat,
                      measureToSegment: Bool = false) -> [CGPoint] {
    guard let start = points.first, let end = points.last else { return [] }
    let dx = end.x - start.x, dy = end.y - start.y
    let length = max(hypot(dx, dy), 0.001)
    var furthest = points.startIndex
    var deviation = tolerance
    for index in points.indices.dropFirst().dropLast() {
        let point = points[index]
        let offset: CGFloat
        if measureToSegment {
            let projection = ((point.x - start.x) * dx + (point.y - start.y) * dy) / (length * length)
            if projection < 0 {
                offset = distance(point, start)
            } else if projection > 1 {
                offset = distance(point, end)
            } else {
                offset = abs((point.x - start.x) * dy - (point.y - start.y) * dx) / length
            }
        } else {
            offset = abs((point.x - start.x) * dy - (point.y - start.y) * dx) / length
        }
        if offset > deviation {
            deviation = offset
            furthest = index
        }
    }
    guard furthest != points.startIndex else { return [start, end] }
    return simplify(points[...furthest], tolerance: tolerance, measureToSegment: measureToSegment).dropLast()
        + simplify(points[furthest...], tolerance: tolerance, measureToSegment: measureToSegment)
}

private func distance(_ first: CGPoint, _ second: CGPoint) -> CGFloat {
    hypot(first.x - second.x, first.y - second.y)
}

// Align only slight drawing drift. Lasso rotation never calls these helpers.
private let axisSnapAngle = CGFloat.pi / 18

func axisAlignedLineEnd(from start: CGPoint, to end: CGPoint) -> CGPoint {
    let dx = abs(end.x - start.x), dy = abs(end.y - start.y)
    let tolerance = tan(axisSnapAngle)
    if dy <= tolerance * dx { return CGPoint(x: end.x, y: start.y) }
    if dx <= tolerance * dy { return CGPoint(x: start.x, y: end.y) }
    return end
}

private func snapRectangleToAxis(_ corners: [CGPoint]) -> [CGPoint] {
    guard corners.count == 4 else { return corners }
    let edge = delta(from: corners[0], to: corners[1])
    let angle = atan2(edge.y, edge.x)
    let quarterTurn = CGFloat.pi / 2
    let offset = angle - (angle / quarterTurn).rounded() * quarterTurn
    guard abs(offset) <= axisSnapAngle else { return corners }
    let boundsBefore = pointBounds(corners)
    let center = CGPoint(x: boundsBefore.midX, y: boundsBefore.midY)
    let straighten = CGAffineTransform(translationX: -center.x, y: -center.y)
        .concatenating(CGAffineTransform(rotationAngle: -offset))
        .concatenating(CGAffineTransform(translationX: center.x, y: center.y))
    let aligned = corners.map { $0.applying(straighten) }
    let bounds = pointBounds(aligned)
    return aligned.map { corner in
        CGPoint(x: corner.x < bounds.midX ? bounds.minX : bounds.maxX,
                y: corner.y < bounds.midY ? bounds.minY : bounds.maxY)
    }
}

func lineCandidate(_ points: some Sequence<CGPoint>, from start: CGPoint, along vector: CGPoint, length: CGFloat) -> Bool {
    guard length.isFinite, length >= 34 else { return false }
    let tolerance = min(8, length * 0.055)
    var traveled: CGFloat = 0
    var previous = start
    for point in points {
        let dx = point.x - start.x
        let dy = point.y - start.y
        let deviation = abs(dx * vector.y - dy * vector.x) / length
        guard deviation <= tolerance else { return false }
        traveled += hypot(point.x - previous.x, point.y - previous.y)
        previous = point
    }
    return traveled < 1.18 * length
}


// The displayed trace stays open while the Pencil is down. Its closed, even-odd
// region is used only for the final hit test, so self-crossings have no phantom fill.
func lassoArea(_ points: [CGPoint], minimumSize: CGFloat) -> CGPath? {
    guard points.count >= 3, points.allSatisfy({ $0.x.isFinite && $0.y.isFinite }) else { return nil }
    let bounds = pointBounds(points)
    guard bounds.width >= minimumSize, bounds.height >= minimumSize else { return nil }
    let path = CGMutablePath()
    path.addLines(between: points)
    path.closeSubpath()
    let area = path.normalized(using: .evenOdd)
    return area.isEmpty ? nil : area
}

func selectionRotation(around center: CGPoint, from anchor: CGPoint, to point: CGPoint,
                       minimumRadius: CGFloat) -> CGAffineTransform? {
    let a = CGPoint(x: anchor.x - center.x, y: anchor.y - center.y)
    let b = CGPoint(x: point.x - center.x, y: point.y - center.y)
    guard hypot(a.x, a.y) >= minimumRadius, hypot(b.x, b.y) >= minimumRadius else { return nil }
    let angle = atan2(a.x * b.y - a.y * b.x, a.x * b.x + a.y * b.y)
    guard angle.isFinite else { return nil }
    if abs(angle) < 0.0001 { return .identity }
    return CGAffineTransform(translationX: -center.x, y: -center.y)
        .concatenating(CGAffineTransform(rotationAngle: angle))
        .concatenating(CGAffineTransform(translationX: center.x, y: center.y))
}

// Scale along the touched diagonal, with the opposite corner fixed. Keep marks
// on-page and never reflect or collapse when dragging past the anchor.
func selectionResize(around anchor: CGPoint, from corner: CGPoint, travel: CGPoint,
                     content: CGRect, canvas: CGRect) -> CGAffineTransform? {
    guard !canvas.isEmpty, !content.isNull,
          [anchor.x, anchor.y, corner.x, corner.y, travel.x, travel.y,
           content.minX, content.minY, content.maxX, content.maxY].allSatisfy(\.isFinite) else { return nil }
    let diagonal = delta(from: anchor, to: corner)
    let squaredLength = dot(diagonal, diagonal)
    guard squaredLength > 0 else { return nil }
    let requested = 1 + dot(diagonal, travel) / squaredLength
    let extents = [
        (anchor.x - content.minX, anchor.x - canvas.minX),
        (content.maxX - anchor.x, canvas.maxX - anchor.x),
        (anchor.y - content.minY, anchor.y - canvas.minY),
        (content.maxY - anchor.y, canvas.maxY - anchor.y)
    ]
    let cap = max(1, extents.filter { $0.0 > 0 }.map { $0.1 / $0.0 }.min() ?? 1)
    let factor = min(cap, max(0.20, requested))
    if abs(factor - 1) < 0.0001 { return .identity }
    return CGAffineTransform(translationX: -anchor.x, y: -anchor.y)
        .concatenating(CGAffineTransform(scaleX: factor, y: factor))
        .concatenating(CGAffineTransform(translationX: anchor.x, y: anchor.y))
}

struct SelectionBox {
    let corners: [CGPoint]
    let center: CGPoint
    let stem: CGPoint
    let handle: CGPoint

    init(bounds: CGRect, canvas: CGRect, zoom: CGFloat) {
        let pad = 7 / zoom
        let box = bounds.insetBy(dx: -pad, dy: -pad)
        corners = [
            CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.minY),
            CGPoint(x: box.maxX, y: box.maxY), CGPoint(x: box.minX, y: box.maxY)
        ]
        center = CGPoint(x: box.midX, y: box.midY)
        let top = CGPoint(x: box.midX, y: box.minY)
        let candidate = CGPoint(x: top.x, y: top.y - 25 / zoom)
        let fitted = SelectionBox(corners: corners, center: center, stem: top, handle: candidate)
            .fittingHandle(in: canvas, zoom: zoom)
        stem = fitted.stem
        handle = fitted.handle
    }

    private init(corners: [CGPoint], center: CGPoint, stem: CGPoint, handle: CGPoint) {
        self.corners = corners
        self.center = center
        self.stem = stem
        self.handle = handle
    }

    func applying(_ transform: CGAffineTransform) -> SelectionBox {
        SelectionBox(corners: corners.map { $0.applying(transform) }, center: center.applying(transform),
                     stem: stem.applying(transform), handle: handle.applying(transform))
    }

    func fittingHandle(in canvas: CGRect, zoom: CGFloat) -> SelectionBox {
        let margin = 12 / zoom
        let usable = canvas.insetBy(dx: margin, dy: margin)
        if usable.contains(handle) { return self }
        for index in [0, 2, 3, 1] {
            let a = corners[index], b = corners[(index + 1) % corners.count]
            let stem = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
            let reach = 25 / zoom
            let dx = stem.x - center.x, dy = stem.y - center.y
            let length = hypot(dx, dy)
            guard length > 0 else { continue }
            let candidate = CGPoint(x: stem.x + dx / length * reach, y: stem.y + dy / length * reach)
            if usable.contains(candidate) {
                return SelectionBox(corners: corners, center: center, stem: stem, handle: candidate)
            }
        }
        let visible = usable.isEmpty ? canvas : usable
        let fallback = CGPoint(x: min(max(handle.x, visible.minX), visible.maxX),
                               y: min(max(handle.y, visible.minY), visible.maxY))
        return SelectionBox(corners: corners, center: center, stem: stem, handle: fallback)
    }

    func contains(_ point: CGPoint) -> Bool {
        let path = CGMutablePath()
        path.addLines(between: corners)
        path.closeSubpath()
        return path.contains(point)
    }
}
