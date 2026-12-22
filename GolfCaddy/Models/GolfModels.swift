import Foundation
import CoreLocation

enum GolfClub: String, CaseIterable, Codable, Identifiable {
    case dr = "Dr"
    case w3 = "3W"
    case w5 = "5W"
    case i5 = "5i"
    case i6 = "6i"
    case i7 = "7i"
    case i8 = "8i"
    case i9 = "9i"
    case pw = "PW"
    case w52 = "52°"
    case w54 = "54°"
    case w56 = "56°"
    case w60 = "60°"
    case putt = "Putt"

    var id: String { rawValue }

    var spokenName: String {
        switch self {
        case .dr: return "Driver"
        case .w3: return "Madera 3"
        case .w5: return "Madera 5"
        case .i5: return "Hierro 5"
        case .i6: return "Hierro 6"
        case .i7: return "Hierro 7"
        case .i8: return "Hierro 8"
        case .i9: return "Hierro 9"
        case .pw: return "Pitching Wedge"
        case .w52: return "Wedge 52"
        case .w54: return "Wedge 54"
        case .w56: return "Wedge 56"
        case .w60: return "Wedge 60"
        case .putt: return "Putter"
        }
    }

    static func fromSpoken(_ text: String) -> GolfClub {
        let s = text.lowercased()
            .replacingOccurrences(of: "º", with: "")
            .replacingOccurrences(of: "°", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if s.contains("driver") || s == "dr" { return .dr }
        if s.contains("madera 3") || s == "3w" { return .w3 }
        if s.contains("madera 5") || s == "5w" { return .w5 }
        if s.contains("hierro 5") || s == "5i" || s == "5" { return .i5 }
        if s.contains("hierro 6") || s == "6i" || s == "6" { return .i6 }
        if s.contains("hierro 7") || s == "7i" || s == "7" { return .i7 }
        if s.contains("hierro 8") || s == "8i" || s == "8" { return .i8 }
        if s.contains("hierro 9") || s == "9i" || s == "9" { return .i9 }
        if s.contains("pitch") || s == "pw" { return .pw }
        if s.contains("52") { return .w52 }
        if s.contains("54") { return .w54 }
        if s.contains("56") { return .w56 }
        if s.contains("60") || s.contains("lob") { return .w60 }
        if s.contains("putt") || s.contains("pater") { return .putt }
        return .i7
    }
}

struct CourseHoleDTO: Codable, Identifiable, Hashable {
    var id: Int { hole_number }
    let hole_number: Int
    let par: Int
    let stroke_index: Int
    let distance_m: Int
    let strokes_received: Int

    // A missing distance must not appear to be a real yardage on the tee.
    var distanceLabel: String { distance_m > 0 ? "\(distance_m) m" : "— m" }
}

struct CourseDTO: Codable, Identifiable, Hashable {
    let id: Int
    let name: String
    let tees: String?
    let slope_rating: Double?
    let course_rating: Double?
    let par_total: Int?
    let distance_total: Int?
    let pars: [Int]?
    let distances: [Int]?
    let stroke_indexes: [Int]?
    let holes: [CourseHoleDTO]?

    enum CodingKeys: String, CodingKey {
        case id, name
        case tees = "tee_name"
        case slope_rating = "slope"
        case course_rating
        case par_total
        case distance_total
        case pars
        case distances
        case stroke_indexes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(Int.self, forKey: .id)
        self.name = try c.decode(String.self, forKey: .name)
        self.tees = try c.decodeIfPresent(String.self, forKey: .tees)
        if let sDouble = try? c.decodeIfPresent(Double.self, forKey: .slope_rating) {
            self.slope_rating = sDouble
        } else if let sInt = try? c.decodeIfPresent(Int.self, forKey: .slope_rating) {
            self.slope_rating = Double(sInt)
        } else {
            self.slope_rating = nil
        }
        self.course_rating = try c.decodeIfPresent(Double.self, forKey: .course_rating)
        self.par_total = try c.decodeIfPresent(Int.self, forKey: .par_total)
        self.distance_total = try c.decodeIfPresent(Int.self, forKey: .distance_total)
        let p = try c.decodeIfPresent([Int].self, forKey: .pars)
        let d = try c.decodeIfPresent([Int].self, forKey: .distances)
        let si = try c.decodeIfPresent([Int].self, forKey: .stroke_indexes)
        self.pars = p
        self.distances = d
        self.stroke_indexes = si

        if let p, p.count == 18 {
            self.holes = (0..<18).map { idx in
                CourseHoleDTO(
                    hole_number: idx + 1,
                    par: p[idx],
                    stroke_index: (si != nil && idx < si!.count) ? si![idx] : (idx + 1),
                    distance_m: (d != nil && idx < d!.count) ? d![idx] : 0,
                    strokes_received: 0
                )
            }
        } else {
            self.holes = nil
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encodeIfPresent(tees, forKey: .tees)
        try c.encodeIfPresent(slope_rating, forKey: .slope_rating)
        try c.encodeIfPresent(course_rating, forKey: .course_rating)
        try c.encodeIfPresent(par_total, forKey: .par_total)
        try c.encodeIfPresent(distance_total, forKey: .distance_total)
        try c.encodeIfPresent(pars, forKey: .pars)
        try c.encodeIfPresent(distances, forKey: .distances)
        try c.encodeIfPresent(stroke_indexes, forKey: .stroke_indexes)
    }
}

struct ShotDTO: Codable, Identifiable, Hashable {
    let id: Int?
    let client_uuid: String?
    let hole_number: Int
    let shot_number: Int?
    let club: String
    let distance_m: Double?
    let elevation_delta_m: Int?
    let plays_like_distance_m: Int?
    let quality: String // good | miss
    let fairway_hit: Bool?
    let penalty_strokes: Int?

    enum CodingKeys: String, CodingKey {
        case id, client_uuid
        case hole
        case hole_number
        case shot_number
        case club
        case distance_m
        case elevation_delta_m
        case plays_like_distance_m
        case quality
        case fairway_hit
        case penalty_strokes
    }

    init(
        id: Int? = nil,
        client_uuid: String? = nil,
        hole_number: Int,
        shot_number: Int? = nil,
        club: String,
        distance_m: Double? = nil,
        elevation_delta_m: Int? = nil,
        plays_like_distance_m: Int? = nil,
        quality: String = "good",
        fairway_hit: Bool? = nil,
        penalty_strokes: Int? = 0
    ) {
        self.id = id
        self.client_uuid = client_uuid
        self.hole_number = hole_number
        self.shot_number = shot_number
        self.club = club
        self.distance_m = distance_m
        self.elevation_delta_m = elevation_delta_m
        self.plays_like_distance_m = plays_like_distance_m
        self.quality = quality
        self.fairway_hit = fairway_hit
        self.penalty_strokes = penalty_strokes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decodeIfPresent(Int.self, forKey: .id)
        self.client_uuid = try c.decodeIfPresent(String.self, forKey: .client_uuid)
        if let hn = try c.decodeIfPresent(Int.self, forKey: .hole_number) {
            self.hole_number = hn
        } else {
            self.hole_number = try c.decodeIfPresent(Int.self, forKey: .hole) ?? 1
        }
        self.shot_number = try c.decodeIfPresent(Int.self, forKey: .shot_number)
        self.club = try c.decode(String.self, forKey: .club)
        if let dDouble = try? c.decodeIfPresent(Double.self, forKey: .distance_m) {
            self.distance_m = dDouble
        } else if let dInt = try? c.decodeIfPresent(Int.self, forKey: .distance_m) {
            self.distance_m = Double(dInt)
        } else {
            self.distance_m = nil
        }
        self.elevation_delta_m = try c.decodeIfPresent(Int.self, forKey: .elevation_delta_m)
        self.plays_like_distance_m = try c.decodeIfPresent(Int.self, forKey: .plays_like_distance_m)
        self.quality = try c.decodeIfPresent(String.self, forKey: .quality) ?? "good"
        if let fwBool = try? c.decodeIfPresent(Bool.self, forKey: .fairway_hit) {
            self.fairway_hit = fwBool
        } else if let fwInt = try? c.decodeIfPresent(Int.self, forKey: .fairway_hit) {
            self.fairway_hit = (fwInt != 0)
        } else {
            self.fairway_hit = nil
        }
        self.penalty_strokes = try c.decodeIfPresent(Int.self, forKey: .penalty_strokes)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(id, forKey: .id)
        try c.encodeIfPresent(client_uuid, forKey: .client_uuid)
        try c.encode(hole_number, forKey: .hole)
        try c.encode(hole_number, forKey: .hole_number)
        try c.encodeIfPresent(shot_number, forKey: .shot_number)
        try c.encode(club, forKey: .club)
        try c.encodeIfPresent(distance_m, forKey: .distance_m)
        try c.encodeIfPresent(elevation_delta_m, forKey: .elevation_delta_m)
        try c.encodeIfPresent(plays_like_distance_m, forKey: .plays_like_distance_m)
        try c.encode(quality, forKey: .quality)
        try c.encodeIfPresent(fairway_hit, forKey: .fairway_hit)
        try c.encodeIfPresent(penalty_strokes, forKey: .penalty_strokes)
    }
}

struct HoleScoreDTO: Codable, Identifiable, Hashable {
    var id: Int { hole_number }
    let hole_number: Int
    let par: Int?
    let strokes: Int
    let putts: Int?
    let approaches: Int?
    let fairway_hit: Bool?
    let tee_club: String?
    let gir: Bool?
    let penalty_strokes: Int?
    let stableford_points: Int?

    enum CodingKeys: String, CodingKey {
        case hole, hole_number, par
        case score, strokes
        case putts
        case approaches
        case fairway_hit
        case tee_club
        case gir
        case penalties, penalty_strokes
        case stableford_pts, stableford_points
    }

    init(
        hole_number: Int,
        par: Int? = nil,
        strokes: Int,
        putts: Int? = nil,
        approaches: Int? = nil,
        fairway_hit: Bool? = nil,
        tee_club: String? = nil,
        gir: Bool? = nil,
        penalty_strokes: Int? = nil,
        stableford_points: Int? = nil
    ) {
        self.hole_number = hole_number
        self.par = par
        self.strokes = strokes
        self.putts = putts
        self.approaches = approaches
        self.fairway_hit = fairway_hit
        self.tee_club = tee_club
        self.gir = gir
        self.penalty_strokes = penalty_strokes
        self.stableford_points = stableford_points
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let hn = try c.decodeIfPresent(Int.self, forKey: .hole_number) {
            self.hole_number = hn
        } else {
            self.hole_number = try c.decodeIfPresent(Int.self, forKey: .hole) ?? 1
        }
        self.par = try c.decodeIfPresent(Int.self, forKey: .par)
        if let st = try c.decodeIfPresent(Int.self, forKey: .strokes) {
            self.strokes = st
        } else {
            self.strokes = try c.decodeIfPresent(Int.self, forKey: .score) ?? 0
        }
        self.putts = try c.decodeIfPresent(Int.self, forKey: .putts)
        self.approaches = try c.decodeIfPresent(Int.self, forKey: .approaches)
        if let fwBool = try? c.decodeIfPresent(Bool.self, forKey: .fairway_hit) {
            self.fairway_hit = fwBool
        } else if let fwInt = try? c.decodeIfPresent(Int.self, forKey: .fairway_hit) {
            self.fairway_hit = (fwInt != 0)
        } else {
            self.fairway_hit = nil
        }
        self.tee_club = try c.decodeIfPresent(String.self, forKey: .tee_club)
        if let girBool = try? c.decodeIfPresent(Bool.self, forKey: .gir) {
            self.gir = girBool
        } else if let girInt = try? c.decodeIfPresent(Int.self, forKey: .gir) {
            self.gir = (girInt != 0)
        } else {
            self.gir = nil
        }
        if let pen = try c.decodeIfPresent(Int.self, forKey: .penalty_strokes) {
            self.penalty_strokes = pen
        } else {
            self.penalty_strokes = try c.decodeIfPresent(Int.self, forKey: .penalties)
        }
        if let stb = try c.decodeIfPresent(Int.self, forKey: .stableford_points) {
            self.stableford_points = stb
        } else {
            self.stableford_points = try c.decodeIfPresent(Int.self, forKey: .stableford_pts)
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(hole_number, forKey: .hole)
        try c.encode(hole_number, forKey: .hole_number)
        try c.encodeIfPresent(par, forKey: .par)
        try c.encode(strokes, forKey: .score)
        try c.encode(strokes, forKey: .strokes)
        try c.encodeIfPresent(putts, forKey: .putts)
        try c.encodeIfPresent(approaches, forKey: .approaches)
        try c.encodeIfPresent(fairway_hit, forKey: .fairway_hit)
        try c.encodeIfPresent(tee_club, forKey: .tee_club)
        try c.encodeIfPresent(gir, forKey: .gir)
        try c.encodeIfPresent(penalty_strokes, forKey: .penalties)
        try c.encodeIfPresent(stableford_points, forKey: .stableford_pts)
    }
}

struct RoundSummaryDTO: Codable, Identifiable, Hashable {
    let id: Int
    let course_id: Int?
    let course_name: String?
    let tee_name: String?
    let played_at: String?
    let handicap_index: Double?
    let playing_handicap: Int?
    let status: String?
    let holes_closed: Int?
    let total_strokes: Int?
    let total_stableford: Int?
    let pars: [Int]?
    let distances: [Int]?
    let stroke_indexes: [Int]?
    let strokes_per_hole: [Int]?

    var isActive: Bool {
        // Backend contract: only explicit active status permits play.
        return status?.lowercased() == "active"
    }

    var builtHoles: [CourseHoleDTO] {
        let p = pars ?? [4, 4, 3, 5, 4, 4, 3, 4, 5, 4, 3, 4, 5, 4, 4, 3, 4, 5]
        let d = distances ?? Array(repeating: 350, count: 18)
        let si = stroke_indexes ?? Array(1...18)
        let sph = strokes_per_hole
        let phcp = playing_handicap ?? 22
        return (0..<min(18, p.count)).map { idx in
            let holeSI = idx < si.count ? si[idx] : (idx + 1)
            let rec: Int
            if let sph, idx < sph.count {
                rec = sph[idx]
            } else {
                let base = phcp / 18
                let rem = phcp % 18
                rec = base + (holeSI <= rem ? 1 : 0)
            }
            return CourseHoleDTO(
                hole_number: idx + 1,
                par: p[idx],
                stroke_index: holeSI,
                distance_m: idx < d.count ? d[idx] : 0,
                strokes_received: rec
            )
        }
    }

    enum CodingKeys: String, CodingKey {
        case id, course_id, course_name, tee_name
        case round_date, played_at
        case exact_hcp, handicap_index
        case playing_hcp, playing_handicap
        case status, holes_closed
        case total_score, total_shots, total_strokes
        case total_stableford
        case pars, distances, stroke_indexes, strokes_per_hole
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(Int.self, forKey: .id)
        self.course_id = try c.decodeIfPresent(Int.self, forKey: .course_id)
        self.course_name = try c.decodeIfPresent(String.self, forKey: .course_name)
        self.tee_name = try c.decodeIfPresent(String.self, forKey: .tee_name)
        if let pa = try c.decodeIfPresent(String.self, forKey: .played_at) {
            self.played_at = pa
        } else {
            self.played_at = try c.decodeIfPresent(String.self, forKey: .round_date)
        }
        if let hi = try c.decodeIfPresent(Double.self, forKey: .handicap_index) {
            self.handicap_index = hi
        } else {
            self.handicap_index = try c.decodeIfPresent(Double.self, forKey: .exact_hcp)
        }
        if let ph = try c.decodeIfPresent(Int.self, forKey: .playing_handicap) {
            self.playing_handicap = ph
        } else {
            self.playing_handicap = try c.decodeIfPresent(Int.self, forKey: .playing_hcp)
        }
        self.status = try c.decodeIfPresent(String.self, forKey: .status)
        self.holes_closed = try c.decodeIfPresent(Int.self, forKey: .holes_closed)

        let tScore = try c.decodeIfPresent(Int.self, forKey: .total_score) ?? 0
        let tShots = try c.decodeIfPresent(Int.self, forKey: .total_shots) ?? 0
        if let ts = try c.decodeIfPresent(Int.self, forKey: .total_strokes) {
            self.total_strokes = ts
        } else {
            self.total_strokes = tScore > 0 ? tScore : tShots
        }
        self.total_stableford = try c.decodeIfPresent(Int.self, forKey: .total_stableford)
        self.pars = try c.decodeIfPresent([Int].self, forKey: .pars)
        self.distances = try c.decodeIfPresent([Int].self, forKey: .distances)
        self.stroke_indexes = try c.decodeIfPresent([Int].self, forKey: .stroke_indexes)
        self.strokes_per_hole = try c.decodeIfPresent([Int].self, forKey: .strokes_per_hole)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encodeIfPresent(course_id, forKey: .course_id)
        try c.encodeIfPresent(course_name, forKey: .course_name)
        try c.encodeIfPresent(tee_name, forKey: .tee_name)
        try c.encodeIfPresent(played_at, forKey: .round_date)
        try c.encodeIfPresent(handicap_index, forKey: .exact_hcp)
        try c.encodeIfPresent(playing_handicap, forKey: .playing_hcp)
        try c.encodeIfPresent(status, forKey: .status)
        try c.encodeIfPresent(holes_closed, forKey: .holes_closed)
        try c.encodeIfPresent(total_strokes, forKey: .total_score)
        try c.encodeIfPresent(total_stableford, forKey: .total_stableford)
        try c.encodeIfPresent(pars, forKey: .pars)
        try c.encodeIfPresent(distances, forKey: .distances)
        try c.encodeIfPresent(stroke_indexes, forKey: .stroke_indexes)
        try c.encodeIfPresent(strokes_per_hole, forKey: .strokes_per_hole)
    }
}

struct RoundDetailDTO: Codable, Identifiable {
    var id: Int { round.id }
    var round: RoundSummaryDTO
    var course: CourseDTO?
    var holes: [CourseHoleDTO]
    var shots: [ShotDTO]
    var hole_scores: [HoleScoreDTO]

    enum CodingKeys: String, CodingKey {
        case round, course, holes, shots
        case hole_stats, hole_scores
    }

    init(
        round: RoundSummaryDTO,
        course: CourseDTO? = nil,
        holes: [CourseHoleDTO]? = nil,
        shots: [ShotDTO] = [],
        hole_scores: [HoleScoreDTO] = []
    ) {
        self.round = round
        self.course = course
        self.holes = holes ?? round.builtHoles
        self.shots = shots
        self.hole_scores = hole_scores
    }

    init(from decoder: Decoder) throws {
        // El backend POST /api/rounds devuelve el objeto de la ronda directamente (sin clave "round"),
        // mientras que GET /api/rounds/{id} devuelve { round, shots, hole_stats }.
        if let container = try? decoder.container(keyedBy: CodingKeys.self),
           container.contains(.round) {
            let rnd = try container.decode(RoundSummaryDTO.self, forKey: .round)
            self.round = rnd
            self.course = try container.decodeIfPresent(CourseDTO.self, forKey: .course)
            let decodedHoles = try container.decodeIfPresent([CourseHoleDTO].self, forKey: .holes)
            self.holes = (decodedHoles != nil && !decodedHoles!.isEmpty) ? decodedHoles! : rnd.builtHoles
            self.shots = try container.decodeIfPresent([ShotDTO].self, forKey: .shots) ?? []
            if let hs = try container.decodeIfPresent([HoleScoreDTO].self, forKey: .hole_scores) {
                self.hole_scores = hs
            } else {
                self.hole_scores = try container.decodeIfPresent([HoleScoreDTO].self, forKey: .hole_stats) ?? []
            }
        } else {
            let rnd = try RoundSummaryDTO(from: decoder)
            self.round = rnd
            self.course = nil
            self.holes = rnd.builtHoles
            self.shots = []
            self.hole_scores = []
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(round, forKey: .round)
        try c.encodeIfPresent(course, forKey: .course)
        try c.encode(holes, forKey: .holes)
        try c.encode(shots, forKey: .shots)
        try c.encode(hole_scores, forKey: .hole_stats)
    }
}

struct ClubStatDTO: Codable, Identifiable {
    var id: String { club }
    let club: String
    let count: Int
    let avg_distance_m: Double
    let max_distance_m: Double?
    let min_distance_m: Double?
}

struct FairwayClubStatDTO: Codable, Identifiable {
    var id: String { club }
    let club: String
    let attempts: Int
    let hits: Int
    let fir_pct: Double?
}

struct ParTypeStatDTO: Codable, Identifiable {
    var id: Int { par }
    let par: Int
    let holes_count: Int
    let avg_score: Double?
    let avg_vs_par: Double?
    let putts_total: Int
    let putts_avg: Double?
    let approaches_total: Int
    let approaches_avg: Double?
    let gir_pct: Double?
}

struct CourseStatSummaryDTO: Codable, Identifiable {
    var id: String { "\(course_id ?? -1)-\(course_name)" }
    let course_id: Int?
    let course_name: String
    let rounds_count: Int
    let holes_count: Int
    let complete_rounds_count: Int?
    let avg_strokes_complete: Double?
    let best_strokes_complete: Int?
    let avg_stableford_18: Double?
    let avg_strokes_round: Double?
    let best_strokes_round: Int?
    let avg_stableford_round: Double?
    let fir_pct: Double?
    let gir_pct: Double?
    let putts_avg: Double?
    let approaches_avg: Double?
    let penalties_per_round: Double?
}

struct ScoreDistributionDTO: Codable {
    let eagle_or_better: Int?
    let birdie: Int?
    let par: Int?
    let bogey: Int?
    let double_bogey: Int?
    let triple_plus: Int?
}

struct StatsOverviewDTO: Codable {
    let total_rounds: Int?
    let total_shots: Int?
    let total_holes: Int?
    let fairway_pct: Double?
    let fairway_hits: Int?
    let fairway_attempts: Int?
    let driver_fairway_pct: Double?
    let driver_holes_count: Int?
    let driver_fairway_hits: Int?
    let stableford_total: Int?
    let score_total: Int?
    let net_score_total: Int?
    let fairway_by_club: [FairwayClubStatDTO]?
    let gir_pct: Double?
    let gir_count: Int?
    let up_down_pct: Double?
    let penalties_total: Int?
    let penalties_per_round: Double?
    let putts_total: Int?
    let avg_putts_per_hole: Double?
    let approaches_total: Int?
    let avg_approaches_per_hole: Double?
    let stableford_avg_18: Double?
    let scratch_vs_par: Int?
    let net_vs_par: Int?
    let by_par: [ParTypeStatDTO]?
    let by_course: [CourseStatSummaryDTO]?
    let scratch_distribution: ScoreDistributionDTO?
    let net_distribution: ScoreDistributionDTO?
    let clubs: [ClubStatDTO]?
}

struct QueuedRequest: Codable, Identifiable {
    let id: UUID
    let path: String
    let method: String
    let bodyData: Data
    let createdAt: Date
}

struct GPSStartAnchor: Codable {
    let lat: Double
    let lon: Double
    let altitudeM: Double?
    let accuracyM: Double
    let verticalAccuracyM: Double?
    let timestamp: Date
    let roundId: Int?
    let holeNumber: Int?
    var altitudeValidated: Bool? = nil
}
