import Foundation
import CoreLocation
import Combine
import AudioToolbox
import UIKit

@MainActor
final class GolfCaddyManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = GolfCaddyManager()

    // Datos maestros y estado de ronda
    @Published var courses: [CourseDTO] = []
    @Published var rounds: [RoundSummaryDTO] = []
    @Published var activeRound: RoundDetailDTO? {
        didSet {
            if let ready = siriReadyRoundId,
               activeRound?.round.id != ready || activeRound?.round.isActive != true {
                stopSiriPreparation()
            }
        }
    }
    @Published var isCheckingRounds = true
    @Published var roundsVerified = false
    private var isBootstrapping = false
    @Published var stats: StatsOverviewDTO?
    @Published var selectedStatsCourseId: Int? = nil
    @Published var selectedStatsRoundId: Int? = nil
    @Published var statsLoading = false
    @Published var statsError = false
    private var statsRequest = 0

    // Estado del hoyo y golpe en curso
    @Published var currentHoleNumber: Int = 1
    @Published var selectedClub: GolfClub = .dr
    @Published var isGoodShot: Bool = true
    @Published var fairwayHit: Bool = true // true = Calle, false = Fuera
    @Published var penaltyStrokes: Int = 0
    @Published var manualDistanceM: Int = 0

    // Medición GPS de golpe (Salida -> Llegada) + Desnivel y Distancia "Plays Like"
    @Published var gpsStartAnchor: GPSStartAnchor?
    @Published var liveGPSDistanceM: Int?
    @Published var liveElevationDeltaM: Int?
    @Published var livePlaysLikeDistanceM: Int?
    @Published var lastElevationDeltaM: Int?
    @Published var lastPlaysLikeDistanceM: Int?
    @Published var currentAccuracyM: Int?
    @Published var isMeasuringGPS: Bool = false
    @Published var isAcquiringStartAnchor: Bool = false
    @Published var isAcquiringEndAnchor: Bool = false
    @Published var isRecordingShot: Bool = false
    @Published var measurementUncertaintyM: Int?
    @Published var gpsMessage: String = "Marca salida en parado y espera la confirmación."

    // Versiones desplegadas (iOS + PWA backend)
    let iosAppVersion: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion")
        .map { "v\($0)" } ?? "No informada"
    @Published var pwaVersion: String = "Sin verificar"
    @Published var isServerOnline: Bool = false
    @Published private(set) var serverStatusError: String?
    private var serverStatusRequest = 0

    // Estado de red / Cloudflare / Cola offline
    @Published var pendingQueueCount: Int = 0
    @Published var authRequiredAlert: Bool = false
    @Published var statusMessage: String = "Listo en el campo"
    @Published var authorizationStatus: CLAuthorizationStatus = .notDetermined
    @Published private(set) var preciseLocationEnabled = false
    @Published private(set) var siriReadyRoundId: Int?
    @Published private(set) var backgroundCredentialsOK: Bool?
    @Published private(set) var siriPreparationMessage = "Prepara Siri desde una ronda activa antes de bloquear el iPhone."
    var isSiriReady: Bool { siriReadyRoundId != nil }

    // Preparation is deliberately session-scoped: never auto-restart idle tracking at launch.
    func refreshForegroundPermissions() {
        authorizationStatus = locationManager.authorizationStatus
        preciseLocationEnabled = locationManager.accuracyAuthorization == .fullAccuracy
        backgroundCredentialsOK = KeychainStore.migrateForBackgroundAccess()
        // Existing files keep their data and become available while locked after first unlock.
        for url in [queueFileURL, anchorFileURL] where FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                                                  ofItemAtPath: url.path)
        }
    }

    func prepareSiriForRound() {
        guard UIApplication.shared.applicationState == .active else { return }
        refreshForegroundPermissions()
        guard let round = activeRound?.round, round.isActive else {
            siriPreparationMessage = "Abre una ronda activa para preparar Siri."
            return
        }
        guard authorizationStatus == .authorizedAlways, preciseLocationEnabled else {
            requestLocationPermissions()
            siriPreparationMessage = "Activa Ubicación Siempre y Ubicación exacta en Ajustes del iPhone; después vuelve a preparar Siri."
            return
        }
        guard backgroundCredentialsOK == true else {
            siriPreparationMessage = "No se pudieron preparar las credenciales. Comprueba el token en Ajustes."
            return
        }
        siriReadyRoundId = round.id
        locationManager.startUpdatingLocation()
        siriPreparationMessage = "Siri preparado. GPS activo entre golpes mientras dure esta ronda."
    }

    func stopSiriPreparation() {
        siriReadyRoundId = nil
        siriPreparationMessage = "Preparación de Siri desactivada."
        if !isMeasuringGPS { locationManager.stopUpdatingLocation() }
    }

    private func permissionProblem() -> String? {
        let auth = locationManager.authorizationStatus
        if auth == .notDetermined || auth == .denied || auth == .restricted {
            return "GPS sin permiso. Abre GolfCaddy y activa la ubicación en Ajustes."
        }
        if locationManager.accuracyAuthorization != .fullAccuracy {
            return "Ubicación aproximada. Activa Ubicación exacta en Ajustes del iPhone."
        }
        if UIApplication.shared.applicationState != .active && auth != .authorizedAlways &&
            !isMeasuringGPS && !isSiriReady {
            return "Para iniciar con el iPhone bloqueado, concede Ubicación Siempre y prepara Siri en la ronda."
        }
        return nil
    }

    private func roundUnavailableForVoice() -> String {
        if authRequiredAlert { return "Cloudflare requiere autorización. Abre GolfCaddy y comprueba el token en Ajustes." }
        return roundsVerified ? "No hay ronda activa disponible." : "No se pudo verificar la ronda. Comprueba la conexión y vuelve a intentarlo."
    }

    private let locationManager = CLLocationManager()
    private var acquisitionID: UUID?
    private var stabilizer: GPSStabilizer?
    private var stabilizedFix: GPSFix?
    private var acquisitionError = false
    private var finalGPSFix: GPSFix?
    private var finalGPSDistanceM: Int?
    private var measurementRoundId: Int?
    private var measurementHole: Int?
    private var liveSamples: [GPSFix] = []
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
        self.preciseLocationEnabled = locationManager.accuracyAuthorization == .fullAccuracy
        loadQueueCount()
        // Do not start location tracking until the persisted round is confirmed active.
    }

    func invalidateServerStatus() {
        serverStatusRequest += 1
        isServerOnline = false
        pwaVersion = "Sin verificar"
        serverStatusError = nil
    }

    func refreshServerStatus() async {
        serverStatusRequest += 1
        let request = serverStatusRequest
        do {
            let health = try await APIClient.shared.checkHealth()
            guard request == serverStatusRequest, !Task.isCancelled else { return }
            self.isServerOnline = health.ok
            self.pwaVersion = health.ok ? (health.version ?? "No informada") : "Sin verificar"
            self.serverStatusError = health.ok ? nil : "⚠️ Respuesta inesperada"
        } catch {
            guard request == serverStatusRequest, !Task.isCancelled else { return }
            self.isServerOnline = false
            self.pwaVersion = "Sin verificar"
            self.serverStatusError = "❌ \(error.localizedDescription)"
        }
    }

    func bootstrap() async {
        guard !isBootstrapping else { return }
        isBootstrapping = true
        isCheckingRounds = true
        defer { isCheckingRounds = false; isBootstrapping = false }
        await flushOfflineQueue()
        await refreshServerStatus()
        await refreshCourses()
        let verified = await refreshRounds()
        if verified {
            if let open = rounds.first(where: { $0.isActive }) {
                roundsVerified = await loadRound(roundId: open.id, preserveHole: activeRound?.round.id == open.id, requireActive: true)
            } else {
                // A verified empty/closed-only list must not resurrect stale GPS state.
                cancelShotMeasurement()
                activeRound = nil
            }
        }
        await refreshStats()
    }

    private func recoverActiveRoundIfNeeded() async -> Bool {
        if let round = activeRound?.round { return round.isActive }
        guard await refreshRounds(), let open = rounds.first(where: { $0.isActive }) else { return false }
        let confirmed = await loadRound(roundId: open.id, requireActive: true)
        if !confirmed { roundsVerified = false }
        return confirmed
    }

    func requestLocationPermissions() {
        guard UIApplication.shared.applicationState == .active else { return }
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

    @discardableResult
    func refreshRounds() async -> Bool {
        do {
            self.rounds = try await APIClient.shared.fetchRounds()
            self.authRequiredAlert = false
            self.roundsVerified = true
            if let ready = siriReadyRoundId, !rounds.contains(where: { $0.id == ready && $0.isActive }) {
                stopSiriPreparation()
                if activeRound?.round.id == ready && activeRound?.round.isActive == true {
                    cancelShotMeasurement()
                    activeRound = nil
                }
            }
            return true
        } catch APIError.cloudflareAuthRequired {
            self.authRequiredAlert = true
        } catch {}
        roundsVerified = false
        return false
    }

    func refreshStats() async {
        statsRequest += 1
        let request = statsRequest
        let courseId = selectedStatsCourseId
        let roundId = selectedStatsRoundId
        statsLoading = true
        statsError = false
        do {
            let result = try await APIClient.shared.fetchStats(courseId: courseId, roundId: roundId)
            guard request == statsRequest else { return }
            stats = result
        } catch {
            guard request == statsRequest else { return }
            statsError = true
        }
        statsLoading = false
    }

    @discardableResult
    func loadRound(roundId: Int, preserveHole: Bool = false, requireActive: Bool = false) async -> Bool {
        do {
            let detail = try await APIClient.shared.fetchRoundDetail(roundId: roundId)
            if requireActive && !detail.round.isActive {
                cancelShotMeasurement()
                activeRound = nil
                return false
            }
            if isMeasuringGPS && (measurementRoundId != detail.round.id || !detail.round.isActive) {
                cancelShotMeasurement()
            }
            if self.activeRound?.round.id != detail.round.id && !isMeasuringGPS {
                clearMeasuredDistance()
            }
            self.activeRound = detail
            self.authRequiredAlert = false
            if detail.round.isActive && !isMeasuringGPS && gpsStartAnchor == nil && !preserveHole {
                restoreAnchorIfNeeded()
            }
            if !preserveHole {
                let closedHoles = Set(detail.hole_scores.map { $0.hole_number })
                let nextOpen = (1...18).first(where: { !closedHoles.contains($0) }) ?? 1
                selectHole(measurementRoundId == roundId && isMeasuringGPS ? (measurementHole ?? nextOpen) : nextOpen)
            } else {
                applyDefaultClubForCurrentHole()
            }
            return true
        } catch APIError.cloudflareAuthRequired {
            self.authRequiredAlert = true
        } catch {}
        return false
    }

    // MARK: - Selección de Hoyo y Palo por defecto según el Par

    func selectHole(_ holeNumber: Int) {
        let clamped = min(18, max(1, holeNumber))
        if isMeasuringGPS && measurementHole != clamped { cancelShotMeasurement() }
        self.currentHoleNumber = clamped
        self.fairwayHit = true
        self.penaltyStrokes = 0
        clearMeasuredDistance()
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
        guard !isBootstrapping else { return false }
        requestLocationPermissions()
        do {
            let detail = try await APIClient.shared.createRound(courseId: courseId, handicapIndex: handicapIndex)
            cancelShotMeasurement()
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
            cancelShotMeasurement()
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
                cancelShotMeasurement()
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

    // MARK: - Cálculo de Desnivel y Distancia Equivalente ("Plays Like")

    func computePlaysLikeDistance(horizontalM: Int, elevationDeltaM: Int?) -> Int {
        guard horizontalM > 0, let dh = elevationDeltaM, abs(dh) >= 2 else {
            return horizontalM
        }
        // Cuesta arriba (+): +1.10 m por metro subido; Cuesta abajo (-): -0.85 m por metro bajado
        let factor = dh > 0 ? 1.10 : 0.85
        return max(0, Int((Double(horizontalM) + Double(dh) * factor).rounded()))
    }

    // MARK: - Medición: capturas independientes, posteriores a cada pulsación

    private func gpsFix(_ loc: CLLocation) -> GPSFix {
        GPSFix(lat: loc.coordinate.latitude, lon: loc.coordinate.longitude,
               acc: loc.horizontalAccuracy, t: loc.timestamp.timeIntervalSince1970,
               speed: loc.speed >= 0 ? loc.speed : nil,
               altitude: loc.verticalAccuracy > 0 ? loc.altitude : nil,
               verticalAccuracy: loc.verticalAccuracy > 0 ? loc.verticalAccuracy : nil)
    }

    private func anchorFix(_ anchor: GPSStartAnchor) -> GPSFix {
        GPSFix(lat: anchor.lat, lon: anchor.lon, acc: anchor.accuracyM,
               t: anchor.timestamp.timeIntervalSince1970, speed: nil,
               altitude: anchor.altitudeValidated == true ? anchor.altitudeM : nil,
               verticalAccuracy: anchor.altitudeValidated == true ? anchor.verticalAccuracyM : nil)
    }

    private func clearMeasuredDistance() {
        manualDistanceM = 0
        lastElevationDeltaM = nil
        lastPlaysLikeDistanceM = nil
        measurementUncertaintyM = nil
        finalGPSFix = nil
        finalGPSDistanceM = nil
    }

    func useManualDistance() {
        // Edición explícita: no mezclar la distancia manual con metadatos de un GPS anterior.
        let value = manualDistanceM
        if isMeasuringGPS { cancelShotMeasurement() }
        clearMeasuredDistance()
        manualDistanceM = value
        gpsMessage = "Distancia manual."
    }

    private func captureStablePoint(id: UUID, arrival: Bool) async -> GPSFix? {
        let start = Date().timeIntervalSince1970
        let filter = GPSStabilizer(startedAt: start, arrival: arrival)
        // Use a monotonic deadline even if the wall clock changes while Siri awaits GPS.
        let deadline = ProcessInfo.processInfo.systemUptime + filter.timeout
        stabilizer = filter
        stabilizedFix = nil
        acquisitionError = false
        currentAccuracyM = nil
        locationManager.startUpdatingLocation()
        while acquisitionID == id && !Task.isCancelled && !acquisitionError {
            let now = Date().timeIntervalSince1970
            let uptime = ProcessInfo.processInfo.systemUptime
            guard uptime < deadline else { break }
            if let fix = stabilizedFix, now-fix.t <= 3, fix.t <= now+0.5 { return fix }
            if stabilizedFix != nil { stabilizedFix = nil }
            let phase = arrival ? "llegada" : "salida"
            let remaining = max(0, Int(ceil(deadline-uptime)))
            let message = "Estabilizando \(phase): \(stabilizer?.diagnostic ?? filter.diagnostic) · \(remaining) s"
            if gpsMessage != message { gpsMessage = message }
            do { try await Task.sleep(nanoseconds: 150_000_000) }
            catch { break }
        }
        // Never substitute a live preview, pre-command fix or stale sample.
        return nil
    }

    func startShotMeasurementAsync() async -> String {
        guard acquisitionID == nil, !isMeasuringGPS, !isRecordingShot else {
            return "Ya hay una medición en curso. Termínala o cancélala."
        }
        if let problem = permissionProblem() {
            requestLocationPermissions()
            gpsMessage = problem
            return problem
        }
        if activeRound == nil {
            guard await recoverActiveRoundIfNeeded() else { return roundUnavailableForVoice() }
        }
        guard !Task.isCancelled else { return "Medición cancelada." }
        guard acquisitionID == nil, !isMeasuringGPS, !isRecordingShot,
              let round = activeRound?.round, round.isActive else {
            return "No hay ronda activa disponible o ya hay una medición."
        }
        clearMeasuredDistance()
        clearAnchor()
        let id = UUID()
        acquisitionID = id
        measurementRoundId = round.id
        measurementHole = currentHoleNumber
        isMeasuringGPS = true
        isAcquiringStartAnchor = true
        gpsStartAnchor = nil
        liveGPSDistanceM = nil
        liveSamples.removeAll()
        gpsMessage = "Estabilizando salida: quédate quieto hasta la confirmación."
        let fix = await captureStablePoint(id: id, arrival: false)
        guard acquisitionID == id else { return "Medición cancelada." }
        let reason = acquisitionError ? "Ubicación no disponible." : (stabilizer?.diagnostic ?? "Sin señal GPS.")
        acquisitionID = nil
        stabilizer = nil
        stabilizedFix = nil
        isAcquiringStartAnchor = false
        guard let fix, !Task.isCancelled else {
            cancelShotMeasurement()
            gpsMessage = Task.isCancelled ? "Medición cancelada." : "Salida no confirmada (máx. 30 s). \(reason) Vuelve a marcar salida en parado."
            statusMessage = gpsMessage
            return gpsMessage
        }
        let anchor = GPSStartAnchor(lat: fix.lat, lon: fix.lon, altitudeM: fix.altitude,
                                    accuracyM: fix.acc, verticalAccuracyM: fix.verticalAccuracy,
                                    timestamp: Date(timeIntervalSince1970: fix.t),
                                    roundId: round.id, holeNumber: measurementHole,
                                    altitudeValidated: fix.altitude != nil)
        gpsStartAnchor = anchor
        let persisted = persistAnchor(anchor)
        liveGPSDistanceM = 0
        gpsMessage = "Salida fijada (precisión GPS aprox. \(Int(ceil(fix.acc))) m). Ya puedes caminar."
        if !persisted { gpsMessage += " No se pudo guardar la salida en disco; mantén la app abierta." }
        statusMessage = gpsMessage
        AudioServicesPlaySystemSound(1113)
        return gpsMessage
    }

    func stopShotMeasurementAsync() async -> String {
        guard await recoverActiveRoundIfNeeded() else { return roundUnavailableForVoice() }
        if !isMeasuringGPS && gpsStartAnchor == nil { restoreAnchorIfNeeded() }
        guard acquisitionID == nil else { return "Espera a que termine la estabilización actual." }
        guard let anchor = gpsStartAnchor, isMeasuringGPS else {
            gpsMessage = "No hay salida GPS confirmada. Inicia primero la medición."
            return gpsMessage
        }
        if let round = activeRound?.round, round.id != measurementRoundId || !round.isActive || measurementHole != currentHoleNumber {
            cancelShotMeasurement()
            return "La salida pertenece a otro hoyo o ronda. Vuelve a medir."
        }
        if let problem = permissionProblem() { return problem + " Salida conservada." }
        guard !Task.isCancelled else { return "Llegada cancelada. Salida conservada." }
        let id = UUID()
        acquisitionID = id
        isAcquiringEndAnchor = true
        liveGPSDistanceM = nil
        liveElevationDeltaM = nil
        livePlaysLikeDistanceM = nil
        liveSamples.removeAll()
        gpsMessage = "Estabilizando llegada: quédate quieto junto a la bola."
        let fix = await captureStablePoint(id: id, arrival: true)
        guard acquisitionID == id else { return "Medición cancelada." }
        let reason = acquisitionError ? "Ubicación no disponible." : (stabilizer?.diagnostic ?? "Sin señal GPS.")
        acquisitionID = nil
        stabilizer = nil
        stabilizedFix = nil
        isAcquiringEndAnchor = false
        guard let fix, !Task.isCancelled else {
            gpsMessage = (Task.isCancelled ? "Llegada cancelada." : "Llegada no confirmada (máx. 20 s). \(reason)") + " Salida conservada; vuelve a marcar llegada junto a la bola."
            statusMessage = gpsMessage
            return gpsMessage
        }
        let result = GPSStabilizer.measurement(anchorFix(anchor), fix)
        let slope = result.meters.flatMap { GPSStabilizer.slope(anchorFix(anchor), fix, meters: $0) }
        cancelShotMeasurement()
        measurementUncertaintyM = result.uncertainty
        guard let meters = result.meters else {
            gpsMessage = "Distancia demasiado corta para el margen GPS (~\(result.uncertainty) m). Introduce metros manualmente o guarda sin distancia."
            statusMessage = gpsMessage
            return gpsMessage
        }
        manualDistanceM = meters
        finalGPSDistanceM = meters
        finalGPSFix = fix
        lastElevationDeltaM = slope?.delta
        lastPlaysLikeDistanceM = slope?.playsLike
        if let slope {
            gpsMessage = "Horizontal: \(meters) metros. Desnivel \(slope.delta) metros. Equivalente estimado \(slope.playsLike) metros. Margen GPS aproximado \(result.uncertainty) metros."
        } else {
            gpsMessage = "Horizontal: \(meters) m · margen GPS ~\(result.uncertainty) m. Desnivel no verificable; sin corrección."
        }
        statusMessage = gpsMessage
        AudioServicesPlaySystemSound(1114)
        return gpsMessage
    }

    func cancelShotMeasurement() {
        acquisitionID = nil
        stabilizer = nil
        stabilizedFix = nil
        isMeasuringGPS = false
        isAcquiringStartAnchor = false
        isAcquiringEndAnchor = false
        gpsStartAnchor = nil
        liveGPSDistanceM = nil
        liveElevationDeltaM = nil
        livePlaysLikeDistanceM = nil
        liveSamples.removeAll()
        measurementRoundId = nil
        measurementHole = nil
        currentAccuracyM = nil
        clearMeasuredDistance()
        clearAnchor()
        if !isSiriReady { locationManager.stopUpdatingLocation() }
        gpsMessage = "Medición GPS cancelada."
        statusMessage = gpsMessage
    }

    func cancelMeasurementFromVoice() async -> String {
        guard !isRecordingShot else { return "Espera a que termine el registro del golpe." }
        if activeRound == nil {
            guard await recoverActiveRoundIfNeeded() else { return roundUnavailableForVoice() }
        }
        guard !isRecordingShot, !Task.isCancelled else { return "No se canceló la medición: operación en curso o interrumpida." }
        guard isMeasuringGPS || finalGPSFix != nil || measurementUncertaintyM != nil else {
            return "No hay medición GPS pendiente."
        }
        cancelShotMeasurement()
        return gpsMessage
    }

    func measurementStatusFromVoice() async -> String {
        if activeRound == nil {
            guard await recoverActiveRoundIfNeeded() else { return roundUnavailableForVoice() }
        }
        guard activeRound?.round.isActive == true else { return "No hay ronda activa disponible." }
        if acquisitionID != nil { return gpsMessage }
        if isMeasuringGPS && gpsStartAnchor != nil {
            return "Salida confirmada. Marca llegada cuando estés quieto junto a la bola."
        }
        if let meters = finalGPSDistanceM {
            return "Distancia confirmada: \(meters) metros. Pendiente de registrar el golpe."
        }
        if measurementUncertaintyM != nil { return gpsMessage }
        return "No hay medición en curso. " + (isSiriReady ? "Siri preparado." : "Puedes marcar salida.")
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
        guard !isRecordingShot, acquisitionID == nil else {
            return "Espera a que termine la operación en curso."
        }
        isRecordingShot = true
        defer { isRecordingShot = false }
        if !isMeasuringGPS && gpsStartAnchor == nil { restoreAnchorIfNeeded() }
        if activeRound == nil {
            guard await recoverActiveRoundIfNeeded() else { return roundUnavailableForVoice() }
        }
        guard let detail = activeRound, detail.round.isActive else { return roundUnavailableForVoice() }
        guard !Task.isCancelled else { return "Registro cancelado." }
        let roundId = detail.round.id
        let holeNum = holeNumber ?? currentHoleNumber
        let usedClub = club ?? selectedClub
        let isGood = goodShot ?? isGoodShot
        let fairwayVal = inFairway ?? fairwayHit
        let penVal = penalties ?? penaltyStrokes

        if !isGood || distanceM != nil {
            if isMeasuringGPS { cancelShotMeasurement() }
        } else if isMeasuringGPS {
            guard measurementRoundId == roundId, measurementHole == holeNum else {
                cancelShotMeasurement()
                return "La medición pertenecía a otro hoyo o ronda. Vuelve a medir."
            }
            let message = await stopShotMeasurementAsync()
            guard !isMeasuringGPS, finalGPSFix != nil || measurementUncertaintyM != nil else {
                return message
            }
        }
        guard !Task.isCancelled else { return "Registro cancelado." }
        guard activeRound?.round.id == roundId, activeRound?.round.isActive == true,
              currentHoleNumber == holeNum || holeNumber != nil else {
            return "El hoyo o la ronda cambió durante la medición; no se guardó el golpe."
        }
        let unresolvedShort = isGood && distanceM == nil && manualDistanceM == 0 && measurementUncertaintyM != nil
        let resolvedDist = isGood ? (distanceM ?? manualDistanceM) : 0
        let gpsValid = isGood && distanceM == nil && finalGPSDistanceM == resolvedDist && finalGPSFix != nil
        let elevDelta = gpsValid ? lastElevationDeltaM : nil
        let playsLikeDist = gpsValid && resolvedDist > 0 ? lastPlaysLikeDistanceM : nil
        let savedFix = gpsValid ? finalGPSFix : nil

        // The distance selector excludes putter; an explicit voice-recorded putt must not select a hidden club.
        if usedClub != .putt {
            self.selectedClub = usedClub
        }
        self.isGoodShot = isGood
        self.fairwayHit = fairwayVal

        struct ShotCreatePayload: Encodable {
            let client_uuid: String
            let hole: Int
            let hole_number: Int
            let shot_number: Int
            let club: String
            let distance_m: Double?
            let elevation_delta_m: Int?
            let plays_like_distance_m: Int?
            let quality: String
            let source: String
            let lat: Double?
            let lon: Double?
            let accuracy_m: Int?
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
            elevation_delta_m: (isGood && resolvedDist > 0) ? elevDelta : nil,
            plays_like_distance_m: playsLikeDist,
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
            elevation_delta_m: (isGood && resolvedDist > 0) ? elevDelta : nil,
            plays_like_distance_m: playsLikeDist,
            quality: isGood ? "good" : "miss",
            source: gpsValid ? "gps" : "ios",
            lat: savedFix?.lat,
            lon: savedFix?.lon,
            accuracy_m: gpsValid ? measurementUncertaintyM : nil,
            fairway_hit: sendFairway,
            penalty_strokes: penVal
        )

        let path = "/api/rounds/\(roundId)/shots"
        if let bodyData = try? JSONEncoder().encode(payload) {
            await enqueueAndFlush(path: path, method: "POST", bodyData: bodyData)
        }

        clearMeasuredDistance()
        gpsMessage = unresolvedShort ? "Golpe registrado sin distancia: demasiado corta para el margen GPS." : "Golpe registrado. Marca la siguiente salida en parado."
        self.penaltyStrokes = 0
        self.isGoodShot = true
        AudioServicesPlaySystemSound(1057)

        if pendingQueueCount == 0 {
            await loadRound(roundId: roundId, preserveHole: true)
            await refreshRounds()
            await refreshStats()
        }

        let fairwayText = sendFairway != nil ? (fairwayVal ? " · Calle" : " · Fuera") : ""
        let distText: String
        if resolvedDist > 0 {
            if let pl = playsLikeDist, let dh = elevDelta, abs(dh) >= 2 {
                let sgn = dh > 0 ? "+" : ""
                distText = " · \(resolvedDist) m (\(sgn)\(dh)m → \(pl)m)"
            } else {
                distText = " · \(resolvedDist) m"
            }
        } else {
            distText = unresolvedShort ? " · sin distancia fiable" : ""
        }
        statusMessage = "Golpe registrado. Hoyo \(holeNum): \(usedClub.spokenName)\(distText)\(fairwayText)"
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
        cancelShotMeasurement()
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
        if activeRound == nil {
            guard await recoverActiveRoundIfNeeded() else { return roundUnavailableForVoice() }
        }
        guard let roundDetail = activeRound else { return "No hay ronda activa disponible." }
        guard roundDetail.round.isActive else {
            statusMessage = "Esta ronda ya está finalizada (modo lectura)"
            return statusMessage
        }
        guard !isRecordingShot else { return "Espera a que termine el registro del golpe." }
        if isMeasuringGPS { cancelShotMeasurement() }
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
            self.preciseLocationEnabled = manager.accuracyAuthorization == .fullAccuracy
            if st != .authorizedAlways || !self.preciseLocationEnabled {
                if self.isSiriReady { self.stopSiriPreparation() }
            }
            if st == .denied || st == .restricted || !self.preciseLocationEnabled {
                self.acquisitionError = true
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            // locationUnknown is normal during acquisition; allow the full window.
            if (error as? CLError)?.code == .denied { self.acquisitionError = true }
            else if self.acquisitionID != nil {
                // Reset the stationary window across a temporary interruption; retain deadline.
                self.stabilizer?.interrupt()
                self.stabilizedFix = nil
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        Task { @MainActor in
            for loc in locations { self.handleLocationUpdate(loc) }
        }
    }

    private func handleLocationUpdate(_ loc: CLLocation) {
        guard isMeasuringGPS else { return }
        let fix = gpsFix(loc)
        let now = Date().timeIntervalSince1970
        if acquisitionID != nil {
            guard stabilizedFix == nil else { return }
            if fix.acc.isFinite, fix.acc > 0, fix.acc < 100_000 {
                currentAccuracyM = Int(ceil(fix.acc))
            }
            stabilizedFix = stabilizer?.add(fix, now: now)
            return
        }
        guard fix.acc.isFinite, fix.acc > 0, fix.acc < 100_000,
              fix.lat.isFinite, fix.lon.isFinite, abs(fix.lat)<=90, abs(fix.lon)<=180,
              now-fix.t <= 3, fix.t <= now+0.5 else { return }
        currentAccuracyM = Int(ceil(fix.acc))

        // Preview only: never write to manualDistanceM or use it when stopping.
        guard let anchor = gpsStartAnchor, fix.acc <= 10, fix.t >= anchor.timestamp.timeIntervalSince1970 else { return }
        if let last = liveSamples.last, fix.t <= last.t { return }
        liveSamples = Array((liveSamples.filter { fix.t-$0.t <= 4 } + [fix]).suffix(10))
        let recent = Array(liveSamples.suffix(3))
        let weights = recent.map { 1 / pow(max(2, $0.acc), 2) }
        let totalWeight = weights.reduce(0, +)
        let lat = zip(recent, weights).reduce(0.0) { $0 + $1.0.lat * $1.1 } / totalWeight
        let lon = zip(recent, weights).reduce(0.0) { $0 + $1.0.lon * $1.1 } / totalWeight
        let alt = GPSStabilizer.stableAltitude(liveSamples)
        let preview = GPSFix(lat: lat, lon: lon, acc: fix.acc, t: fix.t, speed: fix.speed,
                             altitude: alt?.altitude, verticalAccuracy: alt?.accuracy)
        let raw = GPSStabilizer.distance(anchorFix(anchor), preview)
        let deadzone = max(3.5, hypot(anchor.accuracyM, fix.acc))
        liveGPSDistanceM = raw <= deadzone ? 0 : Int(raw.rounded())
        let slope = liveGPSDistanceM.flatMap { GPSStabilizer.slope(anchorFix(anchor), preview, meters: $0) }
        liveElevationDeltaM = slope?.delta
        livePlaysLikeDistanceM = slope?.playsLike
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
            try? data.write(to: queueFileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }

    private func loadQueueCount() {
        pendingQueueCount = loadQueue().count
    }

    private func persistAnchor(_ anchor: GPSStartAnchor) -> Bool {
        do {
            let data = try JSONEncoder().encode(anchor)
            try data.write(to: anchorFileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            return true
        } catch { return false }
    }

    private func restoreAnchorIfNeeded() {
        guard let round = activeRound?.round, round.isActive else { return }
        guard let data = try? Data(contentsOf: anchorFileURL) else { return }
        guard let anchor = try? JSONDecoder().decode(GPSStartAnchor.self, from: data),
              let roundId = anchor.roundId, let hole = anchor.holeNumber,
              anchor.accuracyM > 0, anchor.accuracyM <= 10 else {
            clearAnchor()
            return
        }
        if round.id != roundId { clearAnchor(); return }
        self.measurementRoundId = roundId
        self.measurementHole = hole
        self.currentHoleNumber = hole
        self.gpsStartAnchor = anchor
        self.gpsMessage = "Salida recuperada. Marca llegada en parado."
        self.isMeasuringGPS = true
        self.isAcquiringStartAnchor = false
        locationManager.startUpdatingLocation()
    }

    private func clearAnchor() {
        try? FileManager.default.removeItem(at: anchorFileURL)
    }
}
