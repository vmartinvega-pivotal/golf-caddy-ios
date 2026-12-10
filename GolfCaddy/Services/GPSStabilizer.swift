import Foundation

// Same endpoint policy as gps-v31.js (seconds and metres).
struct GPSFix {
    let lat: Double
    let lon: Double
    let acc: Double
    let t: Double
    let speed: Double?
    var altitude: Double? = nil
    var verticalAccuracy: Double? = nil
}

struct GPSStabilizer {
    let startedAt: Double
    private(set) var samples: [GPSFix] = []

    static func distance(_ a: GPSFix, _ b: GPSFix) -> Double {
        let rad = Double.pi / 180
        let h = pow(sin((b.lat-a.lat)*rad/2),2) +
            cos(a.lat*rad)*cos(b.lat*rad)*pow(sin((b.lon-a.lon)*rad/2),2)
        return 6_371_000 * 2 * asin(sqrt(min(1,max(0,h))))
    }

    mutating func add(_ s: GPSFix, now: Double) -> GPSFix? {
        guard s.lat.isFinite, s.lon.isFinite, s.acc.isFinite, s.t.isFinite,
              abs(s.lat)<=90, abs(s.lon)<=180, s.t>=startedAt,
              now-s.t<=3, s.t<=now+0.5, s.acc>0,
              s.t<=startedAt+15, now<=startedAt+15 else { return nil }
        samples.removeAll { s.t-$0.t>6 }
        if let last = samples.last, s.t<=last.t { return nil }
        if s.acc>10 || (s.speed ?? -1)>0.8 {
            samples.removeAll()
            return nil
        }
        if samples.contains(where: { Self.distance($0,s)>5 }) ||
            (samples.last.map { s.t-$0.t>2.5 } ?? false) { samples.removeAll() }
        samples.append(s)
        guard samples.count>=3, let first=samples.first, s.t-first.t>=3 else { return nil }

        var w=0.0, lat=0.0, lon=0.0
        for p in samples {
            let weight=1/pow(max(2,p.acc),2)
            w+=weight; lat+=p.lat*weight; lon+=p.lon*weight
        }
        let vertical = Self.stableAltitude(samples)
        let point=GPSFix(lat:lat/w, lon:lon/w, acc:samples.map(\.acc).max() ?? 10, t:s.t,
                         speed:nil, altitude:vertical?.altitude, verticalAccuracy:vertical?.accuracy)
        let spread=samples.map { Self.distance($0,point) }.max() ?? 0
        return GPSFix(lat:point.lat, lon:point.lon, acc:max(point.acc,spread), t:point.t,
                      speed:nil, altitude:point.altitude, verticalAccuracy:point.verticalAccuracy)
    }

    // Same vertical policy and heuristic as the web implementation.
    static func stableAltitude(_ samples: [GPSFix]) -> (altitude: Double, accuracy: Double)? {
        let valid = samples.filter {
            guard let h=$0.altitude, let v=$0.verticalAccuracy else { return false }
            return h.isFinite && v.isFinite && v>0 && v<=10
        }
        guard valid.count>=3, let first=valid.first, let last=valid.last, last.t-first.t>=3 else { return nil }
        let heights=valid.compactMap(\.altitude)
        guard let low=heights.min(), let high=heights.max(), high-low<=5 else { return nil }
        var w=0.0, h=0.0
        for p in valid {
            guard let alt=p.altitude, let v=p.verticalAccuracy else { continue }
            let weight=1/pow(max(1.5,v),2)
            w+=weight; h+=alt*weight
        }
        let altitude=h/w
        let accuracy=max(valid.compactMap(\.verticalAccuracy).max() ?? 10,
                         heights.map { abs($0-altitude) }.max() ?? 0)
        return (altitude,accuracy)
    }

    static func slope(_ a: GPSFix, _ b: GPSFix, meters: Int) -> (delta: Int, playsLike: Int, uncertainty: Int)? {
        guard meters>0, let ah=a.altitude, let bh=b.altitude,
              let av=a.verticalAccuracy, let bv=b.verticalAccuracy,
              ah.isFinite, bh.isFinite, av.isFinite, bv.isFinite, av>0, bv>0, av<=10, bv<=10 else { return nil }
        let raw=bh-ah
        let uncertainty=Int(ceil(hypot(av,bv)))
        guard raw.isFinite, abs(raw)>max(2,Double(uncertainty)), abs(raw)<10_000 else { return nil }
        let delta=Int(raw.rounded())
        let playsLike=max(0,Int((Double(meters)+Double(delta)*(delta>0 ? 1.10 : 0.85)).rounded()))
        return (delta,playsLike,uncertainty)
    }

    static func measurement(_ a: GPSFix, _ b: GPSFix) -> (meters: Int?, uncertainty: Int) {
        let raw=distance(a,b)
        let uncertainty=Int(ceil(hypot(a.acc,b.acc)))
        return (raw<=max(3.5,Double(uncertainty)) ? nil : Int(raw.rounded()), uncertainty)
    }
}
