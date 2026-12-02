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

struct HeldShapeResize {
    private let outline: [CGPoint]
    private let paper: CGRect
    private let fixedStart: CGPoint?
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
        return (0...8).map { index in
            let fraction = CGFloat(index) / 8
            return CGPoint(x: first.x + dx * fraction, y: first.y + dy * fraction)
        }
    }

    let bounds = pointBounds(points)
    let shortSide = min(bounds.width, bounds.height)
    guard shortSide >= 24, length < shortSide * 0.28 else { return nil }
    if let polygon = polygonCorners(points, tolerance: shortSide * 0.065) {
        let fractions: [CGFloat] = [0, 0.04, 0.5, 0.96]
        var outline: [CGPoint] = []
        for (start, end) in zip(polygon, Array(polygon.dropFirst()) + [polygon[0]]) {
            for fraction in fractions {
                let x = start.x + (end.x - start.x) * fraction
                let y = start.y + (end.y - start.y) * fraction
                outline.append(CGPoint(x: x, y: y))
            }
        }
        return outline + [polygon[0]]
    }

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
    guard angleCosines.allSatisfy({ $0 < 0.30 }) else { return nil }

    let axis = edges[0]
    let u = CGPoint(x: axis.x / lengths[0], y: axis.y / lengths[0])
    let projected = vertices.map { CGPoint(x: $0.x * u.x + $0.y * u.y, y: -$0.x * u.y + $0.y * u.x) }
    let bounds = pointBounds(projected)
    return projected.map { point in
        let x = point.x < bounds.midX ? bounds.minX : bounds.maxX
        let y = point.y < bounds.midY ? bounds.minY : bounds.maxY
        return CGPoint(x: x * u.x - y * u.y, y: x * u.y + y * u.x)
    }
}

private func simplify(_ points: ArraySlice<CGPoint>, tolerance: CGFloat) -> [CGPoint] {
    guard let start = points.first, let end = points.last else { return [] }
    let dx = end.x - start.x, dy = end.y - start.y
    let length = max(hypot(dx, dy), 0.001)
    var furthest = points.startIndex
    var deviation = tolerance
    for index in points.indices.dropFirst().dropLast() {
        let point = points[index]
        let offset = abs((point.x - start.x) * dy - (point.y - start.y) * dx) / length
        if offset > deviation {
            deviation = offset
            furthest = index
        }
    }
    guard furthest != points.startIndex else { return [start, end] }
    return simplify(points[...furthest], tolerance: tolerance).dropLast()
        + simplify(points[furthest...], tolerance: tolerance)
}

private func distance(_ first: CGPoint, _ second: CGPoint) -> CGFloat {
    hypot(first.x - second.x, first.y - second.y)
}

func lineCandidate(_ points: some Sequence<CGPoint>, from start: CGPoint, along vector: CGPoint, length: CGFloat) -> Bool {
    guard length >= 65 else { return false }
    let tolerance = min(12, length * 0.07)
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
