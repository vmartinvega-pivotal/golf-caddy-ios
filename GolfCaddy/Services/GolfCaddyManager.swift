import Foundation
import CoreLocation
import Combine
import AudioToolbox

@MainActor
final class GolfCaddyManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = GolfCaddyManager()

    // Datos maestros y estado de ronda
    @Published var courses: [CourseDTO] = []
    @Published var rounds: [RoundSummaryDTO] = []
    @Published var activeRound: RoundDetailDTO?
    @Published var stats: StatsOverviewDTO?

    // Estado del hoyo y golpe en curso
    @Published var currentHoleNumber: Int = 1
    @Published var selectedClub: GolfClub = .dr
    @Published var isGoodShot: Bool = true
    @Published var fairwayHit: Bool = true // true = Calle, false = Fuera
    @Published var penaltyStrokes: Int = 0
    @Published var manualDistanceM: Int = 0

    // Medición GPS de golpe (Salida -> Llegada)
    @Published var gpsStartAnchor: GPSStartAnchor?
    @Published var liveGPSDistanceM: Int?
    @Published var currentAccuracyM: Int?
    @Published var isMeasuringGPS: Bool = false

    // Estado de red / Cloudflare / Cola offline
    @Published var pendingQueueCount: Int = 0
    @Published var authRequiredAlert: Bool = false
    @Published var statusMessage: String = "Listo en el campo"
    @Published var authorizationStatus: CLAuthorizationStatus = .notDetermined

    private let locationManager = CLLocationManager()
    private var latestLocation: CLLocation?
    private let queueFileURL: URL
    private let anchorFileURL: URL

    private override init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        self.queueFileURL = docs.appendingPathComponent("golf_offline_queue.json")
        self.anchorFileURL = docs.appendingPathComponent("golf_gps_anchor.json")
        super.init()

        locationManager.delegate = self
        locationManager.activityType = .fitness
        locationManager.desiredAccuracy = kCLLocationAccuracyBest
        locationManager.distanceFilter = kCLDistanceFilterNone
        locationManager.pausesLocationUpdatesAutomatically = false
        locationManager.allowsBackgroundLocationUpdates = true
        locationManager.showsBackgroundLocationIndicator = true

        self.authorizationStatus = locationManager.authorizationStatus
        loadQueueCount()
        restoreAnchorIfNeeded()
    }

    func bootstrap() async {
        await flushOfflineQueue()
        await refreshCourses()
        await refreshRounds()
        await refreshStats()
        // Solo cargamos una ronda automáticamente si está realmente activa ("active" o "in_progress").
        // Si todas las rondas están cerradas ("closed"), no entramos falsamente en una ronda activa.
        if let openRound = rounds.first(where: { $0.isActive }) {
            await loadRound(roundId: openRound.id)
        } else {
            self.activeRound = nil
        }
    }

    func requestLocationPermissions() {
        if locationManager.authorizationStatus == .notDetermined || locationManager.authorizationStatus == .authorizedWhenInUse {
            locationManager.requestAlwaysAuthorization()
        }
    }

    func refreshCourses() async {
        do {
            self.courses = try await APIClient.shared.fetchCourses()
            self.authRequiredAlert = false
        } catch APIError.cloudflareAuthRequired {
            self.authRequiredAlert = true
        } catch {}
    }

    func refreshRounds() async {
        do {
            self.rounds = try await APIClient.shared.fetchRounds()
            self.authRequiredAlert = false
        } catch APIError.cloudflareAuthRequired {
            self.authRequiredAlert = true
        } catch {}
    }

    func refreshStats() async {
        do {
            self.stats = try await APIClient.shared.fetchStats()
        } catch {}
    }

    func loadRound(roundId: Int, preserveHole: Bool = false) async {
        do {
            let detail = try await APIClient.shared.fetchRoundDetail(roundId: roundId)
            self.activeRound = detail
            self.authRequiredAlert = false
            if !preserveHole {
                // Posicionarse en el primer hoyo aún no cerrado, o en el hoyo 1
                let closedHoles = Set(detail.hole_scores.map { $0.hole_number })
                let nextOpen = (1...18).first(where: { !closedHoles.contains($0) }) ?? 1
                selectHole(nextOpen)
            } else {
                applyDefaultClubForCurrentHole()
            }
        } catch APIError.cloudflareAuthRequired {
            self.authRequiredAlert = true
        } catch {}
    }

    // MARK: - Selección de Hoyo y Palo por defecto según el Par

    func selectHole(_ holeNumber: Int) {
        let clamped = min(18, max(1, holeNumber))
        self.currentHoleNumber = clamped
        self.fairwayHit = true
        self.penaltyStrokes = 0
        self.manualDistanceM = 0
        applyDefaultClubForCurrentHole()
    }

    func applyDefaultClubForCurrentHole() {
        guard let detail = activeRound else {
            self.selectedClub = .dr
            return
        }
        let holeShots = detail.shots.filter { $0.hole_number == currentHoleNumber }
        guard holeShots.isEmpty else { return }

        let holeMeta = detail.holes.first { $0.hole_number == currentHoleNumber }
        let par = holeMeta?.par ?? 4
        if par == 3 {
            self.selectedClub = .i8
        } else {
            // Par 4 o Par 5 -> Driver por defecto al empezar el hoyo
            self.selectedClub = .dr
        }
    }

    // MARK: - Ciclo de vida de la Ronda (Crear, Cerrar, Reabrir, Eliminar)

    func startNewRound(courseId: Int, handicapIndex: Double = 22.0) async -> Bool {
        requestLocationPermissions()
        do {
            let detail = try await APIClient.shared.createRound(courseId: courseId, handicapIndex: handicapIndex)
            self.activeRound = detail
            self.authRequiredAlert = false
            selectHole(1)
            statusMessage = "Ronda iniciada: \(detail.round.course_name ?? "Campo")"
            await refreshRounds()
            return true
        } catch APIError.cloudflareAuthRequired {
            self.authRequiredAlert = true
            return false
        } catch {
            self.statusMessage = "No se pudo crear la ronda: \(error.localizedDescription)"
            return false
        }
    }

    func closeActiveRound() async {
        guard let roundId = activeRound?.round.id else { return }
        do {
            _ = try await APIClient.shared.closeRound(roundId: roundId)
            self.activeRound = nil
            self.statusMessage = "Ronda finalizada y guardada en historial"
            await refreshRounds()
            await refreshStats()
        } catch APIError.cloudflareAuthRequired {
            self.authRequiredAlert = true
        } catch {
            self.statusMessage = "Error al cerrar la ronda: \(error.localizedDescription)"
        }
    }

    func reopenRound(roundId: Int) async {
        do {
            _ = try await APIClient.shared.reopenRound(roundId: roundId)
            await refreshRounds()
            await loadRound(roundId: roundId)
            self.statusMessage = "Ronda reabierta"
        } catch APIError.cloudflareAuthRequired {
            self.authRequiredAlert = true
        } catch {
            self.statusMessage = "Error al reabrir ronda: \(error.localizedDescription)"
        }
    }

    func deleteRound(roundId: Int) async {
        do {
            try await APIClient.shared.deleteRound(roundId: roundId)
            if activeRound?.round.id == roundId {
                self.activeRound = nil
            }
            self.statusMessage = "Ronda eliminada"
            await refreshRounds()
            await refreshStats()
        } catch APIError.cloudflareAuthRequired {
            self.authRequiredAlert = true
        } catch {
            self.statusMessage = "Error al eliminar ronda: \(error.localizedDescription)"
        }
    }

    // MARK: - Medición GPS de Golpe (1. Marcar Salida -> 2. Parar / Marcar Llegada)

    func startShotMeasurement() -> String {
        requestLocationPermissions()
        locationManager.allowsBackgroundLocationUpdates = true
        locationManager.startUpdatingLocation()
        isMeasuringGPS = true

        if let loc = latestLocation, loc.horizontalAccuracy >= 0 && loc.horizontalAccuracy <= 40 {
            let anchor = GPSStartAnchor(
                lat: loc.coordinate.latitude,
                lon: loc.coordinate.longitude,
                accuracyM: loc.horizontalAccuracy,
                timestamp: Date()
            )
            self.gpsStartAnchor = anchor
            self.liveGPSDistanceM = 0
            persistAnchor(anchor)
            AudioServicesPlaySystemSound(1113)
            statusMessage = "Salida GPS fijada (±\(Int(loc.horizontalAccuracy.rounded())) m)"
            return statusMessage
        } else {
            self.gpsStartAnchor = nil
            self.liveGPSDistanceM = 0
            AudioServicesPlaySystemSound(1113)
            statusMessage = "Fijando satélite GPS de salida..."
            return statusMessage
        }
    }

    @discardableResult
    func stopShotMeasurement() -> Int {
        guard isMeasuringGPS || gpsStartAnchor != nil else {
            return manualDistanceM
        }
        var measured = liveGPSDistanceM ?? manualDistanceM
        if let anchor = gpsStartAnchor, let loc = latestLocation {
            let anchorLoc = CLLocation(latitude: anchor.lat, longitude: anchor.lon)
            measured = Int(loc.distance(from: anchorLoc).rounded())
        }
        self.manualDistanceM = max(0, measured)
        self.isMeasuringGPS = false
        self.gpsStartAnchor = nil
        self.liveGPSDistanceM = nil
        clearAnchor()
        locationManager.stopUpdatingLocation()
        AudioServicesPlaySystemSound(1114)
        statusMessage = "Distancia medida: \(manualDistanceM) m"
        return manualDistanceM
    }

    func cancelShotMeasurement() {
        isMeasuringGPS = false
        gpsStartAnchor = nil
        liveGPSDistanceM = nil
        clearAnchor()
        locationManager.stopUpdatingLocation()
        statusMessage = "Medición GPS cancelada"
    }

    // MARK: - Registrar Golpe (Manual o por Siri)

    func recordShot(
        club: GolfClub? = nil,
        distanceM: Int? = nil,
        goodShot: Bool? = nil,
        inFairway: Bool? = nil,
        penalties: Int? = nil,
        holeNumber: Int? = nil
    ) async -> String {
        var resolvedDist = distanceM ?? manualDistanceM
        if distanceM == nil && (isMeasuringGPS || gpsStartAnchor != nil) {
            resolvedDist = stopShotMeasurement()
        }

        let usedClub = club ?? selectedClub
        let isGood = goodShot ?? isGoodShot
        let fairwayVal = inFairway ?? fairwayHit
        let penVal = penalties ?? penaltyStrokes
        let holeNum = holeNumber ?? currentHoleNumber

        self.selectedClub = usedClub
        self.isGoodShot = isGood
        self.fairwayHit = fairwayVal

        guard let detail = activeRound else {
            statusMessage = "No hay ninguna ronda activa."
            return statusMessage
        }
        guard detail.round.isActive else {
            statusMessage = "Ronda finalizada (modo solo lectura)."
            return statusMessage
        }
        let roundId = detail.round.id

        struct ShotCreatePayload: Encodable {
            let client_uuid: String
            let hole: Int
            let hole_number: Int
            let shot_number: Int
            let club: String
            let distance_m: Double?
            let quality: String
            let fairway_hit: Bool?
            let penalty_strokes: Int
        }

        let existingHoleShots = activeRound?.shots.filter { $0.hole_number == holeNum } ?? []
        let nextShotNumber = existingHoleShots.count + 1
        let finalDistance: Double? = (isGood && resolvedDist > 0) ? Double(resolvedDist) : nil
        let sendFairway: Bool? = (usedClub == .dr || inFairway != nil) ? fairwayVal : nil
        let uuid = UUID().uuidString

        // 1. Actualización optimista inmediata en la UI para que el golpe aparezca al instante
        let optimisticShot = ShotDTO(
            id: nil,
            client_uuid: uuid,
            hole_number: holeNum,
            shot_number: nextShotNumber,
            club: usedClub.rawValue,
            distance_m: finalDistance,
            quality: isGood ? "good" : "miss",
            fairway_hit: sendFairway,
            penalty_strokes: penVal
        )
        if var currentDetail = self.activeRound {
            currentDetail.shots.append(optimisticShot)
            self.activeRound = currentDetail
        }

        let payload = ShotCreatePayload(
            client_uuid: uuid,
            hole: holeNum,
            hole_number: holeNum,
            shot_number: nextShotNumber,
            club: usedClub.rawValue,
            distance_m: finalDistance,
            quality: isGood ? "good" : "miss",
            fairway_hit: sendFairway,
            penalty_strokes: penVal
        )

        let path = "/api/rounds/\(roundId)/shots"
        if let bodyData = try? JSONEncoder().encode(payload) {
            await enqueueAndFlush(path: path, method: "POST", bodyData: bodyData)
        }

        // Resetear campos transitorios tras guardar golpe
        self.manualDistanceM = 0
        self.penaltyStrokes = 0
        self.isGoodShot = true
        AudioServicesPlaySystemSound(1057)

        // Si la cola ya se vació contra el servidor, reconciliamos el detalle de la ronda manteniendo el hoyo actual
        if pendingQueueCount == 0 {
            await loadRound(roundId: roundId, preserveHole: true)
            await refreshRounds()
            await refreshStats()
        }

        let fairwayText = sendFairway != nil ? (fairwayVal ? " · Calle" : " · Fuera") : ""
        let distText = resolvedDist > 0 ? " · \(resolvedDist) m" : ""
        statusMessage = "Hoyo \(holeNum): \(usedClub.spokenName)\(distText)\(fairwayText)"
        return statusMessage
    }

    func removeShot(clientUUID: String?) async {
        guard activeRound?.round.isActive == true else { return }
        guard let uuid = clientUUID, !uuid.isEmpty else { return }
        if var currentDetail = self.activeRound {
            currentDetail.shots.removeAll { $0.client_uuid == uuid }
            self.activeRound = currentDetail
        }
        try? await APIClient.shared.deleteShot(clientUUID: uuid)
        if let roundId = activeRound?.round.id {
            await loadRound(roundId: roundId, preserveHole: true)
            await refreshRounds()
        }
    }

    func exitRoundView() {
        self.activeRound = nil
        self.statusMessage = "Vista de ronda cerrada"
    }

    // MARK: - Cerrar Hoyo (y avanzar al siguiente)

    func closeHole(
        strokes: Int? = nil,
        putts: Int? = nil,
        approaches: Int? = nil,
        inFairway: Bool? = nil,
        gir: Bool? = nil,
        penalties: Int? = nil,
        holeNumber: Int? = nil
    ) async -> String {
        guard let roundDetail = activeRound else {
            statusMessage = "No hay ninguna ronda activa"
            return statusMessage
        }
        guard roundDetail.round.isActive else {
            statusMessage = "Esta ronda ya está finalizada (modo lectura)"
            return statusMessage
        }
        let roundId = roundDetail.round.id
        let holeNum = holeNumber ?? currentHoleNumber

        let holeShots = roundDetail.shots.filter { $0.hole_number == holeNum }
        let holeMeta = roundDetail.holes.first { $0.hole_number == holeNum }
        let par = holeMeta?.par ?? 4

        let inferredPutts = putts ?? holeShots.filter { $0.club == GolfClub.putt.rawValue }.count
        let inferredPenalties = penalties ?? holeShots.reduce(0) { $0 + ($1.penalty_strokes ?? 0) }
        let shotBasedStrokes = holeShots.count + inferredPenalties
        let finalStrokes = strokes ?? (shotBasedStrokes > 0 ? shotBasedStrokes : par)
        let finalApproaches = approaches ?? max(0, finalStrokes - inferredPutts - inferredPenalties)

        let drShot = holeShots.first { $0.club == GolfClub.dr.rawValue }
        let finalFairway: Bool? = par >= 4 ? (inFairway ?? drShot?.fairway_hit ?? fairwayHit) : nil

        // GIR automático: llegar a green en <= (Par - 2) golpes sin contar putts
        let strokesToGreen = max(1, finalStrokes - inferredPutts)
        let autoGir = gir ?? (strokesToGreen <= max(1, par - 2))

        struct HoleScorePayload: Encodable {
            let hole_number: Int
            let strokes: Int
            let putts: Int
            let approaches: Int
            let fairway_hit: Bool?
            let gir: Bool
            let penalty_strokes: Int
        }

        let payload = HoleScorePayload(
            hole_number: holeNum,
            strokes: max(1, finalStrokes),
            putts: max(0, inferredPutts),
            approaches: max(0, finalApproaches),
            fairway_hit: finalFairway,
            gir: autoGir,
            penalty_strokes: max(0, inferredPenalties)
        )

        // Actualización optimista del hoyo cerrado
        if var currentDetail = self.activeRound {
            let optimisticHole = HoleScoreDTO(
                hole_number: holeNum,
                par: par,
                strokes: max(1, finalStrokes),
                putts: max(0, inferredPutts),
                approaches: max(0, finalApproaches),
                fairway_hit: finalFairway,
                gir: autoGir,
                penalty_strokes: max(0, inferredPenalties),
                stableford_points: nil
            )
            currentDetail.hole_scores.removeAll { $0.hole_number == holeNum }
            currentDetail.hole_scores.append(optimisticHole)
            self.activeRound = currentDetail
        }

        let path = "/api/rounds/\(roundId)/holes/\(holeNum)"
        if let bodyData = try? JSONEncoder().encode(payload) {
            await enqueueAndFlush(path: path, method: "POST", bodyData: bodyData)
        }

        if pendingQueueCount == 0 {
            await loadRound(roundId: roundId, preserveHole: true)
            await refreshRounds()
            await refreshStats()
        }

        let nextHole = holeNum < 18 ? holeNum + 1 : 18
        selectHole(nextHole)
        AudioServicesPlaySystemSound(1025)

        statusMessage = "Hoyo \(holeNum) cerrado (\(finalStrokes) golpes). Pasando al hoyo \(nextHole)."
        return statusMessage
    }

    // MARK: - CLLocationManagerDelegate

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let st = manager.authorizationStatus
        Task { @MainActor in
            self.authorizationStatus = st
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        Task { @MainActor in
            for loc in locations {
                self.handleLocationUpdate(loc)
            }
        }
    }

    private func handleLocationUpdate(_ loc: CLLocation) {
        latestLocation = loc
        let acc = Int(loc.horizontalAccuracy.rounded())
        currentAccuracyM = acc

        guard isMeasuringGPS else { return }
        guard loc.horizontalAccuracy >= 0 && loc.horizontalAccuracy <= 40 else { return }

        if let anchor = gpsStartAnchor {
            let anchorLoc = CLLocation(latitude: anchor.lat, longitude: anchor.lon)
            let dist = Int(loc.distance(from: anchorLoc).rounded())
            self.liveGPSDistanceM = dist
            self.manualDistanceM = dist
        } else {
            let anchor = GPSStartAnchor(
                lat: loc.coordinate.latitude,
                lon: loc.coordinate.longitude,
                accuracyM: loc.horizontalAccuracy,
                timestamp: Date()
            )
            self.gpsStartAnchor = anchor
            self.liveGPSDistanceM = 0
            persistAnchor(anchor)
            statusMessage = "Salida GPS fijada (±\(acc) m)"
        }
    }

    // MARK: - Cola Offline en Disco

    private func enqueueAndFlush(path: String, method: String, bodyData: Data) async {
        var q = loadQueue()
        q.append(QueuedRequest(id: UUID(), path: path, method: method, bodyData: bodyData, createdAt: Date()))
        saveQueue(q)
        await flushOfflineQueue()
    }

    func flushOfflineQueue() async {
        let q = loadQueue()
        guard !q.isEmpty else {
            pendingQueueCount = 0
            return
        }
        var remaining: [QueuedRequest] = []
        for item in q {
            do {
                let req = try APIClient.shared.buildRequest(path: item.path, method: item.method, body: item.bodyData)
                _ = try await APIClient.shared.sendRaw(req)
                self.authRequiredAlert = false
            } catch APIError.cloudflareAuthRequired {
                self.authRequiredAlert = true
                remaining.append(item)
            } catch {
                remaining.append(item)
            }
        }
        saveQueue(remaining)
    }

    private func loadQueue() -> [QueuedRequest] {
        guard let data = try? Data(contentsOf: queueFileURL),
              let list = try? JSONDecoder().decode([QueuedRequest].self, from: data) else {
            return []
        }
        return list
    }

    private func saveQueue(_ q: [QueuedRequest]) {
        pendingQueueCount = q.count
        if let data = try? JSONEncoder().encode(q) {
            try? data.write(to: queueFileURL, options: .atomic)
        }
    }

    private func loadQueueCount() {
        pendingQueueCount = loadQueue().count
    }

    private func persistAnchor(_ anchor: GPSStartAnchor) {
        if let data = try? JSONEncoder().encode(anchor) {
            try? data.write(to: anchorFileURL, options: .atomic)
        }
    }

    private func restoreAnchorIfNeeded() {
        guard let data = try? Data(contentsOf: anchorFileURL),
              let anchor = try? JSONDecoder().decode(GPSStartAnchor.self, from: data) else {
            return
        }
        self.gpsStartAnchor = anchor
        self.isMeasuringGPS = true
        locationManager.startUpdatingLocation()
    }

    private func clearAnchor() {
        try? FileManager.default.removeItem(at: anchorFileURL)
    }
}
