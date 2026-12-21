import Foundation

// Same endpoint policy as gps-v34.js (seconds and metres).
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
    let timeout: Double
    let targetWait: Double
    private(set) var samples: [GPSFix] = []
    private var lastSeen: Double?
    private(set) var diagnostic = "Buscando señal GPS. Quédate quieto."

    init(startedAt: Double, arrival: Bool = false) {
        self.startedAt = startedAt
        self.timeout = arrival ? 20 : 30
        self.targetWait = arrival ? 5 : 8
    }

    mutating func interrupt() {
        samples.removeAll()
        diagnostic = "Sin señal GPS reciente. Busca cielo abierto y espera."
    }

    static func distance(_ a: GPSFix, _ b: GPSFix) -> Double {
        let rad = Double.pi / 180
        let h = pow(sin((b.lat-a.lat)*rad/2),2) +
            cos(a.lat*rad)*cos(b.lat*rad)*pow(sin((b.lon-a.lon)*rad/2),2)
        return 6_371_000 * 2 * asin(sqrt(min(1,max(0,h))))
    }

    mutating func add(_ s: GPSFix, now: Double) -> GPSFix? {
        guard now < startedAt + timeout else { return nil }
        guard s.lat.isFinite, s.lon.isFinite, s.acc.isFinite, s.t.isFinite,
              abs(s.lat)<=90, abs(s.lon)<=180, s.acc>0 else {
            diagnostic = "Lectura GPS no válida. Esperando señal."
            return nil
        }
        guard s.t>=startedAt, now-s.t<=3, s.t<=now+0.5 else {
            diagnostic = "Esperando una lectura GPS reciente."
            return nil
        }
        if let lastSeen, s.t<=lastSeen {
            diagnostic = "Esperando otra lectura GPS (muestra repetida)."
            return nil
        }
        lastSeen = s.t
        if s.acc>10 {
            samples.removeAll()
            diagnostic = "Precisión insuficiente (±\(String(format: "%.0f", ceil(s.acc))) m; máximo 10 m). Busca cielo abierto."
            return nil
        }
        if let speed=s.speed, speed.isFinite, speed>0.8 {
            samples.removeAll()
            diagnostic = "Movimiento detectado. Quédate quieto."
            return nil
        }
        let gap = samples.last.map { s.t-$0.t>2.5 } ?? false
        samples.removeAll { s.t-$0.t>6 }
        let jump = samples.contains { Self.distance($0,s)>5 }
        if gap || jump { samples.removeAll() }
        samples.append(s)
        func stable(_ points: [GPSFix]) -> Bool {
            guard points.count>=3, let first=points.first, let last=points.last else { return false }
            return last.t-first.t>=3
        }
        let precise = Array(samples.dropFirst((samples.lastIndex(where: { $0.acc>5 }) ?? -1)+1))
        let selected: [GPSFix]
        if stable(precise) { selected=precise }
        else if now-startedAt>=targetWait && stable(samples) { selected=samples }
        else {
            let span = s.t-(samples.first?.t ?? s.t)
            if gap { diagnostic = "Señal intermitente: reiniciando ventana GPS." }
            else if jump { diagnostic = "Posición inestable: reiniciando ventana GPS." }
            else if stable(samples) {
                diagnostic = "Estable (±\(Int(ceil(samples.map(\.acc).max() ?? 10))) m). Buscando precisión de 5 m."
            } else {
                diagnostic = "Quédate quieto · \(samples.count) muestras · \(String(format: "%.1f", span))/3 s · GPS ±\(Int(ceil(s.acc))) m."
            }
            return nil
        }

        var w=0.0, lat=0.0, lon=0.0
        for p in selected {
            let weight=1/pow(max(2,p.acc),2)
            w+=weight; lat+=p.lat*weight; lon+=p.lon*weight
        }
        let vertical = Self.stableAltitude(selected)
        let point=GPSFix(lat:lat/w, lon:lon/w, acc:selected.map(\.acc).max() ?? 10, t:s.t,
                         speed:nil, altitude:vertical?.altitude, verticalAccuracy:vertical?.accuracy)
        let spread=selected.map { Self.distance($0,point) }.max() ?? 0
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
