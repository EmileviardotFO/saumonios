import SwiftUI
import MapKit

/// A point on a small satellite map, coloured by how far the sea is from normal.
struct MapDot: Hashable, Sendable {
    let lat: Double
    let lon: Double
    let anom: Double?

    /// Blue when colder, white when normal, orange then red when warmer.
    var color: UIColor {
        guard let a = anom else { return .white }
        switch a {
        case 1...: return UIColor(red: 0.89, green: 0.29, blue: 0.29, alpha: 1)
        case 0.5..<1: return UIColor(red: 0.94, green: 0.62, blue: 0.15, alpha: 1)
        case -0.5..<0.5: return .white
        case -1 ..< -0.5: return UIColor(red: 0.52, green: 0.72, blue: 0.92, alpha: 1)
        default: return UIColor(red: 0.22, green: 0.54, blue: 0.87, alpha: 1)
        }
    }
}

/// Satellite picture of the area (relief and coast as they are), with one dot per farming zone.
/// Drawn once with MapKit, then kept in memory.
struct MapSnapshot: View {
    let dots: [MapDot]
    var minSpan: Double = 5
    var dotSize: CGFloat = 12
    @State var image: UIImage? = nil

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Color.black.opacity(0.08)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .task(id: geo.size) {
                image = await MapSnapshot.render(dots, size: geo.size, minSpan: minSpan, dot: dotSize)
            }
        }
    }

    static var cache: [String: UIImage] = [:]

    static func render(_ dots: [MapDot], size: CGSize, minSpan: Double, dot: CGFloat) async -> UIImage? {
        guard size.width > 10, size.height > 10, !dots.isEmpty else { return nil }
        let key = dots.map { "\($0.lat),\($0.lon),\($0.anom ?? 99)" }.joined(separator: ";") + "|\(Int(size.width))x\(Int(size.height))|\(minSpan)"
        if let img = cache[key] { return img }
        let lats = dots.map(\.lat), lons = dots.map(\.lon)
        let center = CLLocationCoordinate2D(latitude: (lats.min()! + lats.max()!) / 2,
                                            longitude: (lons.min()! + lons.max()!) / 2)
        let aspect = Double(size.width / size.height)
        var latSpan = max((lats.max()! - lats.min()!) * 1.5, minSpan)
        var lonSpan = max((lons.max()! - lons.min()!) * 1.5, minSpan)
        // keep the picture's proportions (a degree of longitude shrinks towards the poles)
        let k = cos(center.latitude * .pi / 180)
        if lonSpan * k / latSpan < aspect { lonSpan = latSpan * aspect / k } else { latSpan = lonSpan * k / aspect }
        let options = MKMapSnapshotter.Options()
        options.region = MKCoordinateRegion(center: center, span: MKCoordinateSpan(latitudeDelta: min(latSpan, 80),
                                                                                   longitudeDelta: min(lonSpan, 170)))
        options.size = size
        options.preferredConfiguration = MKImageryMapConfiguration()
        guard let snap = try? await MKMapSnapshotter(options: options).start() else { return nil }
        let img = UIGraphicsImageRenderer(size: size).image { _ in
            snap.image.draw(at: .zero)
            for d in dots {
                let p = snap.point(for: CLLocationCoordinate2D(latitude: d.lat, longitude: d.lon))
                let r = CGRect(x: p.x - dot / 2, y: p.y - dot / 2, width: dot, height: dot)
                let path = UIBezierPath(ovalIn: r)
                d.color.setFill(); path.fill()
                UIColor.white.setStroke(); path.lineWidth = max(1.5, dot / 6); path.stroke()
            }
        }
        cache[key] = img
        return img
    }
}

/// Gap with normal over the last months, as a thin line around a dashed "normal" line.
struct AnomalyLine: View {
    let series: [Double?]
    var color: Color = .primary
    var normalColor: Color = .secondary

    var body: some View {
        GeometryReader { geo in
            let vals = series.compactMap { $0 }
            let top = max(vals.map { abs($0) }.max() ?? 0.5, 0.5)
            let w = geo.size.width, h = geo.size.height
            let x = { (i: Int) in series.count > 1 ? w * CGFloat(i) / CGFloat(series.count - 1) : w / 2 }
            let y = { (v: Double) in h / 2 - CGFloat(v / top) * (h / 2 - 3) }
            ZStack {
                Path { p in p.move(to: CGPoint(x: 0, y: h / 2)); p.addLine(to: CGPoint(x: w, y: h / 2)) }
                    .stroke(normalColor, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                Path { p in
                    var started = false
                    for (i, v) in series.enumerated() {
                        guard let v else { started = false; continue }
                        let pt = CGPoint(x: x(i), y: y(v))
                        if started { p.addLine(to: pt) } else { p.move(to: pt); started = true }
                    }
                }
                .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                if let i = series.lastIndex(where: { $0 != nil }), let v = series[i] {
                    Circle().fill(color).frame(width: 6, height: 6).position(x: x(i), y: y(v))
                }
            }
        }
    }

    /// Colour of the latest gap: warmer in orange/red, colder in blue.
    static func tone(_ series: [Double?]) -> Color {
        guard let v = series.last(where: { $0 != nil }) ?? nil else { return .secondary }
        return v >= 1 ? Color(red: 0.89, green: 0.29, blue: 0.29) : v >= 0.3 ? Color(red: 0.85, green: 0.45, blue: 0.1)
            : v <= -0.3 ? Color(red: 0.22, green: 0.54, blue: 0.87) : .secondary
    }
}
