import CoreGraphics

// Run with swiftc Polya/ShapeGeometry.swift Tests/ShapeGeometryChecks.swift -o /tmp/shape-checks
@main
struct ShapeGeometryChecks {
    static func main() {
        let circle = (0...60).map { index -> CGPoint in
            let angle = CGFloat(index) / 60 * .pi * 2
            let radius = 45 + 2 * sin(angle * 5)
            return CGPoint(x: 62 + radius * cos(angle), y: 54 + radius * sin(angle))
        }
        let correctedCircle = shapeOutline(circle)!
        let circleBounds = pointBounds(correctedCircle)
        precondition(correctedCircle.count == 65 && abs(circleBounds.width - circleBounds.height) < 0.01)
        precondition(shapeOutline(Array(circle.prefix(40))) == nil)
        precondition(shapeOutline(circle + circle.dropFirst()) == nil)

        let ellipse = circle.map { CGPoint(x: $0.x * 1.8, y: $0.y) }
        let correctedEllipse = shapeOutline(ellipse)!
        let ellipseBounds = pointBounds(correctedEllipse)
        precondition(correctedEllipse.count == 65 && ellipseBounds.width > ellipseBounds.height * 1.6)

        let triangle = [CGPoint(x: 8, y: 90), CGPoint(x: 59, y: 4), CGPoint(x: 111, y: 91)]
        precondition(shapeOutline(trail(around: triangle))?.count == 13)
        let rectangle = [CGPoint(x: 57, y: 8), CGPoint(x: 106, y: 13), CGPoint(x: 101, y: 75),
                         CGPoint(x: 5, y: 70), CGPoint(x: 8, y: 4)]
        let correctedRectangle = shapeOutline(trail(around: rectangle))!
        precondition(correctedRectangle.count == 17)
        let a = correctedRectangle[0], b = correctedRectangle[4], c = correctedRectangle[8]
        precondition(abs((b.x - a.x) * (c.x - b.x) + (b.y - a.y) * (c.y - b.y)) < 0.01)

        let line = (0...10).map { CGPoint(x: $0 * 10, y: $0 % 2) }
        precondition(shapeOutline(line)?.allSatisfy { $0.y == 0 } == true)
        let scratch = (0...20).map { CGPoint(x: $0.isMultiple(of: 2) ? 0 : 90, y: $0 * 3) }
        precondition(shapeOutline(scratch) == nil && shapeOutline([.zero]) == nil)
        let origin = CGPoint(x: 10, y: 20)
        let end = CGPoint(x: 110, y: 80)
        let expectedBounds = CGRect(x: 10, y: 20, width: 100, height: 60)
        for figure in [DrawingFigure.rectangle, .triangle, .ellipse] {
            let forward = figure.outline(from: origin, to: end)!
            let backward = figure.outline(from: end, to: origin)!
            precondition(forward == backward && pointBounds(forward) == expectedBounds)
            precondition(hypot(forward.first!.x - forward.last!.x, forward.first!.y - forward.last!.y) < 0.001)
            precondition(figure.outline(from: origin, to: CGPoint(x: origin.x, y: end.y)) == nil)
        }
        precondition(DrawingFigure.line.outline(from: end, to: origin) == [end, origin])
        for (start, finish) in [(origin, end), (end, origin)] {
            let arrow = DrawingFigure.arrow.outline(from: start, to: finish)!
            let direction = CGPoint(x: finish.x - start.x, y: finish.y - start.y)
            precondition(arrow[0] == start && arrow[1] == finish && arrow[3] == finish)
            for wing in [arrow[2], arrow[4]] {
                precondition((wing.x - finish.x) * direction.x + (wing.y - finish.y) * direction.y < 0)
            }
        }
        precondition(DrawingFigure.arrow.outline(from: origin, to: origin) == nil)
        let oval = DrawingFigure.ellipse.outline(from: CGPoint(x: 50, y: 60), to: CGPoint(x: 150, y: 140))!
        let reference = CGPoint(x: 150, y: 100)
        let resize = HeldShapeResize(outline: oval, reference: reference,
                                     paper: CGRect(x: 0, y: 0, width: 200, height: 200),
                                     minimumRadius: 8)
        let original = pointBounds(resize.outline(at: reference))
        let larger = pointBounds(resize.outline(at: CGPoint(x: 175, y: 100)))
        let smaller = pointBounds(resize.outline(at: CGPoint(x: 125, y: 100)))
        let capped = pointBounds(resize.outline(at: CGPoint(x: 400, y: 100)))
        precondition(original.width == 100 && larger.width == 150 && smaller.width == 50)
        precondition(larger.midX == original.midX && larger.midY == original.midY)
        precondition(capped.minX == 0 && capped.maxX == 200)

        let lineResize = HeldShapeResize(outline: [.zero, CGPoint(x: 50, y: 0)],
                                         reference: CGPoint(x: 50, y: 0),
                                         paper: CGRect(x: -50, y: -50, width: 150, height: 100),
                                         minimumRadius: 8)
        let angledLine = lineResize.outline(at: CGPoint(x: 75, y: 30))
        precondition(angledLine.first == .zero && angledLine.last == CGPoint(x: 75, y: 30))
        precondition(lineResize.outline(at: CGPoint(x: 160, y: -70)).last == CGPoint(x: 100, y: -50))
        checkLineAngles()
        checkAxisAndResize()
        checkOpenRectangles()
        checkPhotographedRectangles()
        checkSelection()
        print("Shape and selection geometry checks passed")
    }

    static func checkLineAngles() {
        let paper = CGRect(x: -100, y: -100, width: 200, height: 200)
        func point(_ degrees: CGFloat, distance: CGFloat = 60) -> CGPoint {
            let angle = degrees * .pi / 180
            return CGPoint(x: distance * cos(angle), y: distance * sin(angle))
        }
        func near(_ a: CGPoint, _ b: CGPoint) -> Bool {
            hypot(a.x - b.x, a.y - b.y) < 0.001
        }

        for degrees in stride(from: CGFloat(0), through: 360, by: 45) {
            for side: CGFloat in [-1, 1] {
                var snap = LineAngleSnap()
                let nearAngle = point(degrees + side * 1.5)
                let pastEntry = point(degrees + side * 2.5)
                let pastRelease = point(degrees + side * 3.5)
                let target = point(degrees)
                precondition(snap.endpoint(from: .zero, to: pastEntry, inside: paper, minimumLength: 15) == pastEntry)
                precondition(near(snap.endpoint(from: .zero, to: nearAngle, inside: paper, minimumLength: 15), target))
                precondition(near(snap.endpoint(from: .zero, to: pastEntry, inside: paper, minimumLength: 15), target))
                precondition(snap.endpoint(from: .zero, to: pastRelease, inside: paper, minimumLength: 15) == pastRelease)
            }
        }
        var snap = LineAngleSnap()
        let short = point(4, distance: 10)
        precondition(snap.endpoint(from: .zero, to: short, inside: paper, minimumLength: 15) == short)
        let corner = snap.endpoint(from: .zero, to: point(44, distance: 300), inside: paper, minimumLength: 15)
        precondition(near(corner, CGPoint(x: 100, y: 100)))
    }

    static func checkAxisAndResize() {
        let start = CGPoint(x: 80, y: 120)
        let nearVertical = CGPoint(x: 85, y: 61)
        let nearHorizontal = CGPoint(x: 31, y: 127)
        let diagonal = CGPoint(x: 129, y: 142)
        precondition(axisAlignedLineEnd(from: start, to: nearVertical) == CGPoint(x: 80, y: 61))
        precondition(axisAlignedLineEnd(from: start, to: nearHorizontal) == CGPoint(x: 31, y: 120))
        precondition(axisAlignedLineEnd(from: start, to: diagonal) == diagonal)
        let points = (0...20).map { CGPoint(x: 50 + 0.25 * CGFloat($0), y: 120 - 3 * CGFloat($0)) }
        precondition(shapeOutline(points)?.allSatisfy { $0.x == 50 } == true)
        let arc = (0...20).map { CGPoint(x: CGFloat($0) * 5, y: sin(CGFloat($0) / 20 * .pi) * 14) }
        precondition(shapeOutline(arc) == nil)
        let rectangle = [CGPoint(x: 5, y: 10), CGPoint(x: 105, y: 10),
                         CGPoint(x: 105, y: 65), CGPoint(x: 5, y: 65)]
        let tilted = trail(around: rectangle).map { $0.applying(CGAffineTransform(rotationAngle: .pi / 32)) }
        guard let aligned = shapeOutline(tilted), aligned.count == 17 else { preconditionFailure("Missing slight rectangle") }
        precondition(aligned[0].x == aligned[4].x || aligned[0].y == aligned[4].y)
        let turned = trail(around: rectangle).map { $0.applying(CGAffineTransform(rotationAngle: .pi / 5)) }
        guard let preserved = shapeOutline(turned), preserved.count == 17 else { preconditionFailure("Missing deliberate rectangle") }
        precondition(abs(preserved[0].x - preserved[4].x) > 10 && abs(preserved[0].y - preserved[4].y) > 10)
        let anchor = CGPoint(x: 10, y: 10), corner = CGPoint(x: 50, y: 50)
        let content = CGRect(x: 12, y: 12, width: 36, height: 36)
        let canvas = CGRect(x: 0, y: 0, width: 70, height: 70)
        let shrink = selectionResize(around: anchor, from: corner, travel: CGPoint(x: -20, y: -20),
                                     content: content, canvas: canvas)!
        precondition(anchor.applying(shrink) == anchor)
        precondition(corner.applying(shrink) == CGPoint(x: 30, y: 30))
        let grow = selectionResize(around: anchor, from: corner, travel: CGPoint(x: 200, y: 200),
                                   content: content, canvas: canvas)!
        precondition(abs(content.applying(grow).maxX - canvas.maxX) < 0.001)
        let rotated = SelectionBox(bounds: content, canvas: canvas, zoom: 1)
            .applying(CGAffineTransform(rotationAngle: .pi / 7))
        let move = CGPoint(x: 1, y: 2)
        let free = selectionResize(around: rotated.corners[0], from: rotated.corners[2], travel: move,
                                   content: content, canvas: canvas)!
        let edge = CGPoint(x: rotated.corners[1].x - rotated.corners[0].x,
                           y: rotated.corners[1].y - rotated.corners[0].y)
        let resized = CGPoint(x: free.a * edge.x, y: free.d * edge.y)
        precondition(abs(resized.x * edge.y - resized.y * edge.x) < 0.001)
    }

    static func checkOpenRectangles() {
        func cornerGap(width: CGFloat, height: CGFloat, start: CGFloat, end: CGFloat) -> [CGPoint] {
            [CGPoint(x: start, y: 0), CGPoint(x: width, y: 0), CGPoint(x: width, y: height),
             CGPoint(x: 0, y: height), CGPoint(x: 0, y: end)]
        }

        func stylusTrace(_ vertices: [CGPoint]) -> [CGPoint] {
            [vertices[0]] + zip(vertices, vertices.dropFirst()).flatMap { start, end in
                (1...14).map { index in
                    let step = CGFloat(index) / 14
                    let wobble = sin(step * .pi * 2) * 0.7
                    return CGPoint(x: start.x + (end.x - start.x) * step + wobble,
                                   y: start.y + (end.y - start.y) * step - wobble)
                }
            }
        }

        func assertRectangle(_ name: String, _ points: [CGPoint], angle: CGFloat = 0, reverse: Bool = false) {
            let transform = CGAffineTransform(rotationAngle: angle)
                .concatenating(CGAffineTransform(translationX: 60, y: -30))
            var trace = stylusTrace(points).map { $0.applying(transform) }
            if reverse { trace.reverse() }
            guard let corrected = shapeOutline(trace) else { preconditionFailure("Missing rectangle: " + name) }
            precondition(corrected.count == 17, "Incorrect shape: " + name)
            precondition(corrected.first == corrected.last, "Open corrected outline: " + name)
            for i in [0, 4, 8, 12] {
                let a = corrected[i], b = corrected[i + 4], c = corrected[(i + 8) % 16]
                let dot = (b.x - a.x) * (c.x - b.x) + (b.y - a.y) * (c.y - b.y)
                precondition(abs(dot) < 0.01, "Non-right corner: " + name)
            }
        }

        assertRectangle("open starting corner", cornerGap(width: 135, height: 80, start: 20, end: 15))
        assertRectangle("reverse, rotated open corner",
                        cornerGap(width: 135, height: 80, start: 20, end: 15), angle: .pi / 5, reverse: true)
        assertRectangle("small open corner", cornerGap(width: 48, height: 32, start: 10, end: 4))
        assertRectangle("large open corner", cornerGap(width: 380, height: 170, start: 58, end: 15))
        let sameSide = [CGPoint(x: 70, y: 0), CGPoint(x: 135, y: 0), CGPoint(x: 135, y: 80),
                        CGPoint(x: 0, y: 80), .zero, CGPoint(x: 35, y: 0)]
        assertRectangle("gap within a side", sameSide)
        assertRectangle("gap within a side, reverse rotated", sameSide, angle: -0.5, reverse: true)

        let unclosed = cornerGap(width: 135, height: 80, start: 41, end: 12)
        precondition(shapeOutline(stylusTrace(unclosed)) == nil, "Large gap must not snap")
        let unclosedSide = Array(sameSide.dropLast()) + [CGPoint(x: 20, y: 0)]
        precondition(shapeOutline(stylusTrace(unclosedSide)) == nil, "Large gap on side must not snap")
        let longOpen = stylusTrace(cornerGap(width: 230, height: 45, start: 17, end: 15))
            .map { $0.applying(CGAffineTransform(rotationAngle: .pi / 4)) }
        precondition(shapeOutline(longOpen) == nil, "A larger rotated bounding box must not loosen the true gap limit")
        let incomplete = Array(cornerGap(width: 135, height: 80, start: 0, end: 5).dropLast())
        precondition(shapeOutline(stylusTrace(incomplete)) == nil, "U shape must not snap")
        precondition(shapeOutline(stylusTrace(Array(incomplete.prefix(3)))) == nil, "L shape must not snap")
        let crooked = [CGPoint(x: 22, y: 0), CGPoint(x: 135, y: 0), CGPoint(x: 90, y: 80),
                       CGPoint(x: 0, y: 80), CGPoint(x: 15, y: 15)]
        precondition(shapeOutline(stylusTrace(crooked)) == nil, "Slanted corners must not snap")
        let crossed = [CGPoint(x: 15, y: 0), CGPoint(x: 130, y: 80), CGPoint(x: 130, y: 0),
                       CGPoint(x: 0, y: 80), CGPoint(x: 0, y: 21)]
        precondition(shapeOutline(stylusTrace(crossed)) == nil, "Crossed scribble must not snap")
    }

    static func checkPhotographedRectangles() {
        // Centerline landmarks traced from the six examples in the reported issue.
        // The picture can't supply raw Pencil samples, so interpolate along the trace.
        let fixtures: [(String, String)] = [
            ("TL", "521,413 521,432 515,486 508,547 508,607 509,680 510,721 518,727 569,724 613,725 675,730 718,735 737,733 749,725 755,708 757,680 757,638 753,594 749,549 745,513 740,491 733,475 721,467 694,463 640,462 607,462 594,467 584,468 578,471 561,469 551,467"),
            ("TM", "922,434 920,453 921,485 924,533 926,578 921,623 911,666 895,700 891,720 895,732 907,734 940,725 971,720 1004,720 1043,723 1074,726 1088,722 1097,708 1103,678 1106,632 1105,586 1101,533 1096,485 1089,433 1081,399 1074,399 1050,416 1024,423 989,423 958,422 943,427 925,437"),
            ("TR", "1365,458 1361,459 1355,470 1351,490 1352,541 1353,594 1353,634 1355,660 1359,674 1367,676 1390,667 1414,660 1446,658 1483,661 1515,663 1542,660 1566,651 1586,638 1597,620 1602,599 1605,568 1606,531 1603,504 1595,485 1581,474 1560,468 1534,465 1484,466 1440,465 1390,464 1371,465"),
            ("BL", "526,910 526,952 525,1000 521,1045 510,1100 502,1163 499,1204 503,1208 528,1207 586,1202 629,1199 674,1201 712,1209 734,1214 745,1207 752,1187 755,1150 754,1115 751,1063 752,1000 750,951 748,926 741,904 724,891 706,883 684,878 643,878 606,884 568,892 543,899"),
            ("BM", "989,900 987,936 981,980 969,1044 960,1098 953,1150 952,1217 954,1229 1016,1229 1056,1235 1097,1238 1137,1244 1171,1253 1193,1265 1198,1254 1200,1210 1200,1166 1201,1118 1203,1069 1202,1016 1197,971 1186,919 1173,877 1161,853 1144,844 1124,840 1102,847 1075,854 1047,860 1029,862 1019,863 1004,875 1000,872"),
            ("BR", "1376,915 1371,946 1367,978 1365,1020 1365,1070 1364,1130 1363,1190 1361,1238 1359,1277 1364,1287 1387,1285 1444,1276 1490,1268 1528,1267 1557,1266 1580,1258 1599,1245 1615,1222 1627,1187 1632,1145 1636,1090 1638,1038 1639,993 1637,958 1632,926 1624,904 1612,888 1595,879 1567,874 1530,876 1480,876 1440,875 1421,879 1405,888 1392,896 1380,897 1374,902")
        ]
        for (name, fixture) in fixtures {
            let landmarks = fixture.split(separator: " ").map { pair -> CGPoint in
                let coordinate = pair.split(separator: ",").compactMap { Double($0) }
                return CGPoint(x: coordinate[0], y: coordinate[1])
            }
            var trace = Array(landmarks.prefix(1))
            for (a, b) in zip(landmarks, landmarks.dropFirst()) {
                let segments = max(1, Int(ceil(hypot(b.x - a.x, b.y - a.y) / 4)))
                for i in 1...segments {
                    let t = CGFloat(i) / CGFloat(segments)
                    trace.append(CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
                }
            }
            for scale: CGFloat in [1, 0.45] {
                for angle: CGFloat in [0, .pi / 5] {
                    let transform = CGAffineTransform(scaleX: scale, y: scale)
                        .concatenating(CGAffineTransform(rotationAngle: angle))
                    let mapped = trace.map { $0.applying(transform) }
                    for sample in [mapped, Array(mapped.reversed())] {
                        guard let fitted = shapeOutline(sample) else {
                            preconditionFailure("Photo trace did not snap: " + name)
                        }
                        precondition(fitted.count == 17 && fitted.first == fitted.last,
                                     "Photo trace was not classified as a closed rectangle: " + name)
                        let x = fitted[0], y = fitted[4], z = fitted[8]
                        precondition(abs((y.x - x.x) * (z.x - y.x) + (y.y - x.y) * (z.y - y.y)) < 0.01)
                    }
                }
            }
        }
        let rotatedOval = (0...96).map { index -> CGPoint in
            let angle = CGFloat(index) / 96 * 2 * .pi
            return CGPoint(x: 125 * cos(angle), y: 29 * sin(angle))
                .applying(CGAffineTransform(rotationAngle: .pi / 5))
        }
        precondition(shapeOutline(rotatedOval)?.count != 17, "A narrow rotated oval is not a rectangle")
        let doubleLoop = [.zero, CGPoint(x: 100, y: 0), CGPoint(x: 100, y: 100), CGPoint(x: 0, y: 100), .zero]
        precondition(shapeOutline(doubleLoop + doubleLoop.dropFirst()) == nil, "A retraced scribble is not a rectangle")
    }

    static func checkSelection() {
        let loose = [
            CGPoint(x: 0, y: 0), CGPoint(x: 80, y: 0), CGPoint(x: 80, y: 20),
            CGPoint(x: 20, y: 20), CGPoint(x: 20, y: 80), CGPoint(x: 0, y: 80)
        ]
        let region = lassoArea(loose, minimumSize: 5)!
        precondition(region.contains(CGPoint(x: 10, y: 70)))
        precondition(!region.contains(CGPoint(x: 70, y: 70))) // Inside bounds, outside trace.
        precondition(lassoArea([.zero, CGPoint(x: 2, y: 1), CGPoint(x: 2, y: 2)], minimumSize: 5) == nil)
        precondition(lassoArea([.zero, CGPoint(x: 20, y: 20), CGPoint(x: 40, y: 40)], minimumSize: 5) == nil)
        let topEdge = SelectionBox(bounds: CGRect(x: 60, y: 4, width: 80, height: 20),
                                   canvas: CGRect(x: 0, y: 0, width: 250, height: 250), zoom: 2)
        precondition(topEdge.handle.y > topEdge.center.y) // Top handle has no room.
        let page = CGRect(x: 0, y: 0, width: 250, height: 250)
        let upsideDown = selectionRotation(around: topEdge.center, from: topEdge.handle,
                                           to: CGPoint(x: topEdge.center.x, y: topEdge.center.y - 30),
                                           minimumRadius: 8)!
        let nearEdge = topEdge.applying(upsideDown)
        precondition(!page.contains(nearEdge.handle))
        let refitted = nearEdge.fittingHandle(in: page, zoom: 2)
        precondition(page.contains(refitted.handle) && refitted.center == nearEdge.center)
        precondition(refitted.corners == nearEdge.corners)
        let box = SelectionBox(bounds: CGRect(x: 60, y: 70, width: 80, height: 40),
                               canvas: CGRect(x: 0, y: 0, width: 250, height: 250), zoom: 1)
        let right = CGPoint(x: box.center.x + box.center.y - box.handle.y, y: box.center.y)
        let rotation = selectionRotation(around: box.center, from: box.handle, to: right, minimumRadius: 8)!
        let rotated = box.applying(rotation)
        let f = CGPoint(x: 70, y: 85), g = CGPoint(x: 120, y: 95)
        let a = f.applying(rotation), b = g.applying(rotation)
        precondition(hypot(rotated.handle.x - right.x, rotated.handle.y - right.y) < 0.0001)
        precondition(hypot(rotated.center.x - box.center.x, rotated.center.y - box.center.y) < 0.0001)
        precondition(abs(hypot(a.x - b.x, a.y - b.y) - hypot(f.x - g.x, f.y - g.y)) < 0.0001)
        precondition(rotated.contains(a) && rotated.contains(b))
        precondition(!rotated.contains(CGPoint(x: 60, y: 70)))
        precondition(selectionRotation(around: box.center, from: box.handle, to: box.center, minimumRadius: 8) == nil)
        let reverse = selectionRotation(around: box.center, from: right, to: box.handle, minimumRadius: 8)!
        let restored = a.applying(reverse)
        precondition(hypot(restored.x - f.x, restored.y - f.y) < 0.0001)
    }

    static func trail(around vertices: [CGPoint]) -> [CGPoint] {
        var points = [vertices[0]]
        for index in vertices.indices {
            let start = vertices[index], end = vertices[(index + 1) % vertices.count]
            for step in 1...12 {
                let offset = CGFloat(step) / 12
                let wobble = sin(offset * .pi * 2) * 1.5
                points.append(CGPoint(x: start.x + (end.x - start.x) * offset + wobble,
                                      y: start.y + (end.y - start.y) * offset - wobble))
            }
        }
        return points
    }
}
