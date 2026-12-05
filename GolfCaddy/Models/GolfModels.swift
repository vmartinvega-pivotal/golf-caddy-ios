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
}

struct CourseDTO: Codable, Identifiable, Hashable {
    let id: Int
    let name: String
    let tees: String?
    let slope_rating: Double?
    let course_rating: Double?
    let par_total: Int?
    let holes: [CourseHoleDTO]?
}

struct ShotDTO: Codable, Identifiable, Hashable {
    let id: Int?
    let client_uuid: String?
    let hole_number: Int
    let shot_number: Int?
    let club: String
    let distance_m: Double?
    let quality: String // good | miss
    let fairway_hit: Bool?
    let penalty_strokes: Int?
}

struct HoleScoreDTO: Codable, Identifiable, Hashable {
    var id: Int { hole_number }
    let hole_number: Int
    let par: Int?
    let strokes: Int
    let putts: Int?
    let fairway_hit: Bool?
    let gir: Bool?
    let penalty_strokes: Int?
    let stableford_points: Int?
}

struct RoundSummaryDTO: Codable, Identifiable, Hashable {
    let id: Int
    let course_id: Int?
    let course_name: String?
    let played_at: String?
    let handicap_index: Double?
    let playing_handicap: Int?
    let status: String?
    let total_strokes: Int?
    let total_stableford: Int?
}

struct RoundDetailDTO: Codable, Identifiable {
    var id: Int { round.id }
    let round: RoundSummaryDTO
    let course: CourseDTO?
    let holes: [CourseHoleDTO]?
    let shots: [ShotDTO]?
    let hole_scores: [HoleScoreDTO]?
}

struct ClubStatDTO: Codable, Identifiable {
    var id: String { club }
    let club: String
    let count: Int
    let avg_distance_m: Double
    let max_distance_m: Double?
    let min_distance_m: Double?
}

struct StatsOverviewDTO: Codable {
    let total_rounds: Int?
    let total_shots: Int?
    let fairway_pct: Double?
    let gir_pct: Double?
    let avg_putts_per_hole: Double?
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
    let accuracyM: Double
    let timestamp: Date
}
