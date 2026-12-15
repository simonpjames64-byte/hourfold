import Foundation

// Coordinates are in integer microdegrees. The outer ring encloses a polygon;
// subsequent rings cut holes in it. Only read vertices inside matching boxes.
struct ZoneMap {
    let data: Data
    init(_ url: URL) throws { data = try Data(contentsOf: url, options: .mappedIfSafe) }

    func lookup(_ latitude: Double, _ longitude: Double) -> String? {
        guard abs(latitude) <= 90, abs(longitude) <= 180 else { return nil }
        let x = (longitude * 1e6).rounded(), y = (latitude * 1e6).rounded()
        return data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) -> String? in
            var pos = 0
            func read() -> Int {
                defer { pos += 4 }
                return Int(Int32(littleEndian: bytes.loadUnaligned(fromByteOffset: pos, as: Int32.self)))
            }
            var found: String?
            while pos < bytes.count {
                let length = read(), rings = read()
                let name = pos..<(pos + length)
                pos += length
                var included = false
                for index in 0..<rings {
                    let left = read(), bottom = read(), right = read(), top = read(), count = read()
                    if (index > 0 && !included) || x < Double(left) || x > Double(right) || y < Double(bottom) || y > Double(top) {
                        pos += count * 8
                        continue
                    }
                    var ax = Double(read()), ay = Double(read()), inside = false
                    for _ in 1..<count {
                        let bx = Double(read()), by = Double(read())
                        if (ay > y) != (by > y) && x < ax + (bx-ax)*(y-ay)/(by-ay) { inside.toggle() }
                        ax = bx
                        ay = by
                    }
                    if inside { included = index == 0 }
                }
                if included {
                    let zone = String(decoding: bytes[name], as: UTF8.self)
                    if let previous = found, previous != zone { return nil }
                    found = zone
                }
            }
            return found
        }
    }

    func reliableZone(lat: Double, lon: Double, accuracy: Double) -> String? {
        guard accuracy >= 0, accuracy <= 10000, let zone = lookup(lat,lon),
              TimeZone(identifier: zone) != nil else { return nil }
        let dy = max(accuracy, 100) / 110000
        let dx = dy / max(0.01, cos(lat * .pi / 180))
        for (a,b) in [(dy,0.0),(-dy,0.0),(0.0,dx),(0.0,-dx)] {
            if let other = lookup(lat+a,lon+b), other != zone { return nil }
        }
        return zone
    }
}
