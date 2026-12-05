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
    @Published var selectedStatsCourseId: Int? = nil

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
    @Published var isAcquiringStartAnchor: Bool = false

    // Estado de red / Cloudflare / Cola offline
    @Published var pendingQueueCount: Int = 0
    @Published var authRequiredAlert: Bool = false
    @Published var statusMessage: String = "Listo en el campo"
    @Published var authorizationStatus: CLAuthorizationStatus = .notDetermined

    private let locationManager = CLLocationManager()
    private var latestLocation: CLLocation?
    private var anchorSamples: [CLLocation] = []
    private var arrivalSamples: [CLLocation] = []
    private let queueFileURL: URL
    private let anchorFileURL: URL

    private override init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        self.queueFileURL = docs.appendingPathComponent("golf_offline_queue.json")
        self.anchorFileURL = docs.appendingPathComponent("golf_gps_anchor.json")
        super.init()

        locationManager.delegate = self
        locationManager.activityType = .otherNavigation
        locationManager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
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

    func refreshStats(courseId: Int? = nil) async {
        let effectiveCourseId = courseId ?? selectedStatsCourseId
        do {
            self.stats = try await APIClient.shared.fetchStats(courseId: effectiveCourseId)
        } catch {}
    }

    func loadRound(roundId: Int, preserveHole: Bool = false) async {
        do {
            let detail = try await APIClient.shared.fetchRoundDetail(roundId: roundId)
            self.activeRound = detail
            self.authRequiredAlert = false
            if !preserveHole {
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

    // MARK: - Medición GPS de Golpe con Filtrado Estadístico (Centroide Ponderado + Deadzone Anti-Deriva)

    func startShotMeasurement() -> String {
        requestLocationPermissions()
        locationManager.allowsBackgroundLocationUpdates = true
        locationManager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        locationManager.startUpdatingLocation()

        isMeasuringGPS = true
        isAcquiringStartAnchor = true
        gpsStartAnchor = nil
        liveGPSDistanceM = 0
        anchorSamples.removeAll()
        arrivalSamples.removeAll()
        clearAnchor()

        // Si ya tenemos una lectura fresca (< 4s) y de alta precisión (<= 15m), sembramos la 1ª muestra
        // pero seguimos refinando el centroide con las siguientes 2-3 lecturas limpias del chip GNSS.
        if let loc = latestLocation,
           abs(loc.timestamp.timeIntervalSinceNow) <= 4.0,
           loc.horizontalAccuracy > 0 && loc.horizontalAccuracy <= 15.0 {
            anchorSamples.append(loc)
            let initialAnchor = GPSStartAnchor(
                lat: loc.coordinate.latitude,
                lon: loc.coordinate.longitude,
                accuracyM: loc.horizontalAccuracy,
                timestamp: Date()
            )
            self.gpsStartAnchor = initialAnchor
            persistAnchor(initialAnchor)
            AudioServicesPlaySystemSound(1113)
            statusMessage = "Estabilizando punto de salida (±\(Int(loc.horizontalAccuracy.rounded())) m)..."
            return statusMessage
        } else {
            AudioServicesPlaySystemSound(1113)
            statusMessage = "Esperando señal GPS precisa de salida..."
            return statusMessage
        }
    }

    @discardableResult
    func stopShotMeasurement() -> Int {
        guard isMeasuringGPS || gpsStartAnchor != nil else {
            return manualDistanceM
        }
        var measured = liveGPSDistanceM ?? manualDistanceM
        if let anchor = gpsStartAnchor {
            let anchorLoc = CLLocation(latitude: anchor.lat, longitude: anchor.lon)
            if let endLoc = bestFilteredEndLocation() {
                let rawDist = endLoc.distance(from: anchorLoc)
                let combinedRadius = max(anchor.accuracyM, max(0, endLoc.horizontalAccuracy))
                let deadzone = min(8.0, max(3.5, combinedRadius * 0.45))
                measured = rawDist < deadzone ? 0 : Int(rawDist.rounded())
            }
        }
        self.manualDistanceM = max(0, measured)
        self.isMeasuringGPS = false
        self.isAcquiringStartAnchor = false
        self.gpsStartAnchor = nil
        self.liveGPSDistanceM = nil
        self.anchorSamples.removeAll()
        self.arrivalSamples.removeAll()
        clearAnchor()
        locationManager.stopUpdatingLocation()
        AudioServicesPlaySystemSound(1114)
        statusMessage = "Distancia medida: \(manualDistanceM) m"
        return manualDistanceM
    }

    func cancelShotMeasurement() {
        isMeasuringGPS = false
        isAcquiringStartAnchor = false
        gpsStartAnchor = nil
        liveGPSDistanceM = nil
        anchorSamples.removeAll()
        arrivalSamples.removeAll()
        clearAnchor()
        locationManager.stopUpdatingLocation()
        statusMessage = "Medición GPS cancelada"
    }

    private func weightedCentroid(from samples: [CLLocation]) -> (lat: Double, lon: Double, accuracy: Double)? {
        guard !samples.isEmpty else { return nil }
        var sumW = 0.0
        var sumLat = 0.0
        var sumLon = 0.0
        var bestAcc = Double.greatestFiniteMagnitude
        for s in samples {
            let acc = max(2.0, s.horizontalAccuracy)
            // Ponderación inversa al cuadrado del error (1 / sigma^2)
            let w = 1.0 / (acc * acc)
            sumW += w
            sumLat += s.coordinate.latitude * w
            sumLon += s.coordinate.longitude * w
            if acc < bestAcc { bestAcc = acc }
        }
        guard sumW > 0 else { return nil }
        let effectiveAcc = max(2.0, bestAcc / sqrt(Double(samples.count)))
        return (sumLat / sumW, sumLon / sumW, effectiveAcc)
    }

    private func bestFilteredEndLocation() -> CLLocation? {
        let valid = arrivalSamples.filter {
            abs($0.timestamp.timeIntervalSinceNow) <= 8.0 &&
            $0.horizontalAccuracy > 0 &&
            $0.horizontalAccuracy <= 20.0
        }
        if let centroid = weightedCentroid(from: Array(valid.suffix(4))) {
            return CLLocation(
                coordinate: CLLocationCoordinate2D(latitude: centroid.lat, longitude: centroid.lon),
                altitude: 0,
                horizontalAccuracy: centroid.accuracy,
                verticalAccuracy: -1,
                timestamp: Date()
            )
        }
        if let loc = latestLocation, loc.horizontalAccuracy > 0 && loc.horizontalAccuracy <= 25.0 {
            return loc
        }
        return nil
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
        let holePar = detail.holes.first { $0.hole_number == holeNum }?.par ?? 4
        let finalDistance: Double? = (isGood && resolvedDist > 0) ? Double(resolvedDist) : nil
        let isTeeShotOnPar4Or5 = (holePar >= 4 && (nextShotNumber == 1 || usedClub == .dr))
        let sendFairway: Bool? = (isTeeShotOnPar4Or5 || inFairway != nil) ? fairwayVal : nil
        let uuid = UUID().uuidString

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

        self.manualDistanceM = 0
        self.penaltyStrokes = 0
        self.isGoodShot = true
        AudioServicesPlaySystemSound(1057)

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
        teeClub: String? = nil,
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
        let fullSwingShots = holeShots.filter { $0.club != GolfClub.putt.rawValue }.count
        let finalApproaches = approaches ?? 0
        let shotBasedStrokes = fullSwingShots + finalApproaches + inferredPutts + inferredPenalties
        let finalStrokes = strokes ?? (shotBasedStrokes > 0 ? shotBasedStrokes : par)

        let firstShot = holeShots.first
        let drShot = holeShots.first { $0.club == GolfClub.dr.rawValue }
        let resolvedTeeClub: String? = par >= 4 ? (teeClub ?? firstShot?.club ?? drShot?.club) : nil
        let finalFairway: Bool? = par >= 4 ? (inFairway ?? firstShot?.fairway_hit ?? drShot?.fairway_hit ?? fairwayHit) : nil

        let strokesToGreen = max(1, finalStrokes - inferredPutts)
        let autoGir = gir ?? (strokesToGreen <= max(1, par - 2))

        struct HoleScorePayload: Encodable {
            let hole_number: Int
            let strokes: Int
            let putts: Int
            let approaches: Int
            let fairway_hit: Bool?
            let tee_club: String?
            let gir: Bool
            let penalty_strokes: Int
        }

        let payload = HoleScorePayload(
            hole_number: holeNum,
            strokes: max(1, finalStrokes),
            putts: max(0, inferredPutts),
            approaches: max(0, finalApproaches),
            fairway_hit: finalFairway,
            tee_club: resolvedTeeClub,
            gir: autoGir,
            penalty_strokes: max(0, inferredPenalties)
        )

        if var currentDetail = self.activeRound {
            let optimisticHole = HoleScoreDTO(
                hole_number: holeNum,
                par: par,
                strokes: max(1, finalStrokes),
                putts: max(0, inferredPutts),
                approaches: max(0, finalApproaches),
                fairway_hit: finalFairway,
                tee_club: resolvedTeeClub,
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
        // 1. Descartar lecturas obsoletas (> 5 segundos) o sin fijación válida
        guard loc.horizontalAccuracy > 0 else { return }
        guard abs(loc.timestamp.timeIntervalSinceNow) <= 5.0 else { return }

        latestLocation = loc
        let acc = Int(loc.horizontalAccuracy.rounded())
        currentAccuracyM = acc

        guard isMeasuringGPS else { return }

        // 2. Exigir precisión alta (<= 20 m) para evitar saltos de celda/Wi-Fi/multipath
        guard loc.horizontalAccuracy <= 20.0 else { return }

        // 3. Fase de estabilización del punto de salida (primeras 3 muestras limpias en <= 4s)
        if isAcquiringStartAnchor {
            if let first = anchorSamples.first {
                let elapsed = loc.timestamp.timeIntervalSince(first.timestamp)
                let jump = loc.distance(from: first)
                // Si el usuario aún no se ha desplazado (< 6m) y han pasado <= 4s, promediar centroide
                if elapsed <= 4.0 && jump <= 6.0 && anchorSamples.count < 3 {
                    anchorSamples.append(loc)
                } else {
                    isAcquiringStartAnchor = false
                }
            } else {
                anchorSamples.append(loc)
            }

            if let centroid = weightedCentroid(from: anchorSamples) {
                let anchor = GPSStartAnchor(
                    lat: centroid.lat,
                    lon: centroid.lon,
                    accuracyM: centroid.accuracy,
                    timestamp: anchorSamples.first?.timestamp ?? Date()
                )
                self.gpsStartAnchor = anchor
                persistAnchor(anchor)
                if anchorSamples.count >= 3 {
                    isAcquiringStartAnchor = false
                    statusMessage = "Salida GPS fijada (±\(Int(centroid.accuracy.rounded())) m)"
                } else {
                    statusMessage = "Estabilizando salida (\(anchorSamples.count)/3 · ±\(acc) m)"
                }
            }
            if isAcquiringStartAnchor {
                self.liveGPSDistanceM = 0
                return
            }
        }

        // 4. Medición continua desde el centroide de salida con filtro de suavizado y deadzone
        guard let anchor = gpsStartAnchor else { return }
        let anchorLoc = CLLocation(latitude: anchor.lat, longitude: anchor.lon)

        // Ignorar picos de velocidad imposibles a pie/buggy (> 14 m/s ~ 50 km/h) respecto a la última muestra
        if let prev = arrivalSamples.last {
            let dt = max(0.5, loc.timestamp.timeIntervalSince(prev.timestamp))
            let speed = loc.distance(from: prev) / dt
            if speed > 14.0 && loc.horizontalAccuracy > prev.horizontalAccuracy {
                return
            }
        }

        arrivalSamples.append(loc)
        if arrivalSamples.count > 5 {
            arrivalSamples.removeFirst(arrivalSamples.count - 5)
        }

        // Si el usuario está quieto cerca de la salida, evitar que la deriva GNSS marque 9m-30m
        let rawDist = loc.distance(from: anchorLoc)
        let combinedRadius = max(anchor.accuracyM, loc.horizontalAccuracy)
        let deadzone = min(8.0, max(3.5, combinedRadius * 0.45))

        if rawDist < deadzone {
            self.liveGPSDistanceM = 0
            self.manualDistanceM = 0
        } else if let smoothed = weightedCentroid(from: Array(arrivalSamples.suffix(3))) {
            let smoothLoc = CLLocation(latitude: smoothed.lat, longitude: smoothed.lon)
            let smoothDist = smoothLoc.distance(from: anchorLoc)
            let finalDist = smoothDist < deadzone ? 0 : Int(smoothDist.rounded())
            self.liveGPSDistanceM = finalDist
            self.manualDistanceM = finalDist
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
        self.isAcquiringStartAnchor = false
        locationManager.startUpdatingLocation()
    }

    private func clearAnchor() {
        try? FileManager.default.removeItem(at: anchorFileURL)
    }
}
