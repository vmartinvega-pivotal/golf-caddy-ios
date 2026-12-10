import SwiftUI

// MARK: - Paleta Dark Theme (Estilo WalkTracker)

private extension Color {
    static let wtBackground = Color.black
    static let wtCard = Color(red: 0.11, green: 0.11, blue: 0.12)
    static let wtCardElevated = Color(red: 0.15, green: 0.15, blue: 0.17)
    static let wtBorder = Color.white.opacity(0.08)
    static let wtGreen = Color(red: 0.13, green: 0.77, blue: 0.37)
    static let wtGreenTint = Color(red: 0.13, green: 0.77, blue: 0.37).opacity(0.18)
    static let wtRed = Color(red: 0.94, green: 0.27, blue: 0.27)
    static let wtRedTint = Color(red: 0.94, green: 0.27, blue: 0.27).opacity(0.16)
    static let amberBadge = Color.orange.opacity(0.18)
}

// MARK: - Cabecera Superior Unificada (Nombre App + Versiones PWA/iOS + Título de Pantalla)

struct AppTopBrandHeader: View {
    @EnvironmentObject var caddy: GolfCaddyManager
    let screenTitle: String
    var trailingAction: (() -> Void)? = nil
    var trailingIcon: String? = nil
    var trailingLabel: String? = nil

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.wtGreenTint)
                            .frame(width: 28, height: 28)
                        Image(systemName: "figure.golf")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Color.wtGreen)
                    }

                    Text("GolfCaddy")
                        .font(.title3.weight(.black))
                        .foregroundStyle(.white)
                }

                Spacer()

                if caddy.pendingQueueCount > 0 {
                    Button {
                        Task { await caddy.flushOfflineQueue() }
                    } label: {
                        Text("Cola (\(caddy.pendingQueueCount))")
                            .font(.caption2.weight(.black))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(Color.orange.opacity(0.22))
                            .foregroundStyle(.orange)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 6) {
                    Circle()
                        .fill(caddy.isServerOnline ? Color.wtGreen : Color.orange)
                        .frame(width: 7, height: 7)

                    Text("PWA \(caddy.pwaVersion) · iOS \(caddy.iosAppVersion)")
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.92))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.wtCard)
                .overlay(Capsule().stroke(Color.wtBorder, lineWidth: 1))
                .clipShape(Capsule())
            }

            ZStack {
                Text(screenTitle)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, alignment: .center)

                if let action = trailingAction, let icon = trailingIcon {
                    HStack {
                        Spacer()
                        Button(action: action) {
                            HStack(spacing: 4) {
                                Image(systemName: icon)
                                if let lbl = trailingLabel {
                                    Text(lbl)
                                }
                            }
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.wtGreenTint)
                            .foregroundStyle(Color.wtGreen)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(Color.wtBackground)
    }
}

struct ContentView: View {
    @EnvironmentObject var caddy: GolfCaddyManager
    @State private var selectedTab: Int = 0
    @State private var showCloudflareLogin = false

    init() {
        let tabAppearance = UITabBarAppearance()
        tabAppearance.configureWithOpaqueBackground()
        tabAppearance.backgroundColor = UIColor.black
        tabAppearance.shadowColor = UIColor.white.withAlphaComponent(0.08)
        UITabBar.appearance().standardAppearance = tabAppearance
        UITabBar.appearance().scrollEdgeAppearance = tabAppearance
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            FieldTabView(selectedTab: $selectedTab, showCloudflareLogin: $showCloudflareLogin)
                .tabItem {
                    Label("Ronda", systemImage: "figure.golf")
                }
                .tag(0)

            StatsTabView()
                .tabItem {
                    Label("Estadísticas", systemImage: "chart.bar.fill")
                }
                .tag(1)

            RoundsTabView(selectedTab: $selectedTab)
                .tabItem {
                    Label("Mis Rondas", systemImage: "map.fill")
                }
                .tag(2)

            SettingsTabView()
                .tabItem {
                    Label("Ajustes", systemImage: "gearshape.fill")
                }
                .tag(3)
        }
        .tint(Color.wtGreen)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showCloudflareLogin) {
            CloudflareLoginSheet {
                Task {
                    await caddy.flushOfflineQueue()
                    await caddy.refreshServerStatus()
                    await caddy.refreshCourses()
                    await caddy.refreshRounds()
                    await caddy.refreshStats()
                }
            }
        }
    }
}

// MARK: - Pestaña 1: En el Campo (Golpe a golpe + GPS + Cierre / Detalle de Hoyo)

struct FieldTabView: View {
    @EnvironmentObject var caddy: GolfCaddyManager
    @Binding var selectedTab: Int
    @Binding var showCloudflareLogin: Bool

    @State private var showNewRoundSheet = false
    @State private var showCloseHoleSheet = false
    @State private var showHoleDetailSheet = false
    @State private var showFinishRoundConfirm = false
    @State private var showDeleteRoundConfirm = false
    @FocusState private var isDistanceInputFocused: Bool

    // Estado del modal Cerrar Hoyo desglosado por componentes
    @State private var closeHoleRecordedClubShots: Int = 0
    @State private var closeHoleApproaches: Int = 0
    @State private var closeHolePutts: Int = 2
    @State private var closeHolePenalties: Int = 0
    @State private var closeHoleFairway: Bool = true
    @State private var closeHoleTeeClub: String = GolfClub.dr.rawValue
    @State private var closeHoleGir: Bool = false

    private let clubColumns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 5)

    private var isReadOnlyRound: Bool {
        guard let rnd = caddy.activeRound?.round else { return false }
        return !rnd.isActive
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                AppTopBrandHeader(screenTitle: "Ronda")

                ScrollView {
                    VStack(spacing: 12) {
                    if caddy.authRequiredAlert {
                        Button {
                            showCloudflareLogin = true
                        } label: {
                            HStack {
                                Image(systemName: "exclamationmark.triangle.fill")
                                Text("Cloudflare Access bloqueó la conexión. Pulsa para meter código OTP o configura el Service Token en Ajustes.")
                                    .font(.caption.bold())
                                    .multilineTextAlignment(.leading)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.orange.opacity(0.18))
                            .foregroundStyle(.orange)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                    }

                    if caddy.isCheckingRounds && caddy.activeRound == nil {
                        ProgressView("Comprobando rondas…")
                            .padding()
                    } else if caddy.activeRound == nil && !caddy.roundsVerified {
                        VStack(spacing: 12) {
                            Text("No se pudo verificar si hay una ronda activa.")
                                .font(.subheadline)
                            Button("Reintentar") { Task { await caddy.bootstrap() } }
                                .font(.subheadline.bold())
                        }
                        .padding()
                    } else if caddy.activeRound == nil {
                        noActiveRoundCard
                    } else {
                        // Selector de Hoyo con Par, Distancia, HCP y golpes extra (+2 / +1 / +0)
                        holeHeaderCard

                        // Banner Ronda con golpes del hoyo y golpes acumulados hasta este hoyo
                        roundBannerCard

                        if isReadOnlyRound {
                            // En ronda finalizada: solo lectura con botón Ver Detalle de Hoyo
                            readOnlyActionCard
                        } else {
                            // 1. Selección de Palo
                            clubGridCard

                            // 2. Resultado (Bueno / Malo) + Calle / Fuera + Penalización
                            shotOutcomeCard

                            // 3. Distancia GPS (Iniciar / Parar) o Manual
                            distanceCard

                            // Botones principales: Añadir Golpe + Cerrar Hoyo
                            actionButtonsCard
                        }

                        // Golpes registrados en este hoyo
                        holeShotsListCard
                    }
                    }
                    .padding()
                }
            }
            .background(Color.wtBackground)
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showNewRoundSheet) {
                NewRoundSheetView()
            }
            .sheet(isPresented: $showCloseHoleSheet) {
                CloseHoleSheetView(
                    holeNumber: caddy.currentHoleNumber,
                    par: currentHoleMeta?.par ?? 4,
                    strokeIndex: currentHoleMeta?.stroke_index ?? 18,
                    strokesReceived: currentHoleMeta?.strokes_received ?? 0,
                    recordedShots: currentHoleShots,
                    recordedClubShots: $closeHoleRecordedClubShots,
                    approaches: $closeHoleApproaches,
                    putts: $closeHolePutts,
                    penalties: $closeHolePenalties,
                    fairwayHit: $closeHoleFairway,
                    teeClub: $closeHoleTeeClub,
                    gir: $closeHoleGir
                ) { totalCalculatedStrokes in
                    Task {
                        _ = await caddy.closeHole(
                            strokes: totalCalculatedStrokes,
                            putts: closeHolePutts,
                            approaches: closeHoleApproaches,
                            inFairway: closeHoleFairway,
                            teeClub: closeHoleTeeClub,
                            gir: closeHoleGir,
                            penalties: closeHolePenalties
                        )
                        showCloseHoleSheet = false
                    }
                }
            }
            .sheet(isPresented: $showHoleDetailSheet) {
                HoleDetailSheetView(
                    holeNumber: caddy.currentHoleNumber,
                    holeMeta: currentHoleMeta,
                    holeScore: currentHoleScore,
                    shots: currentHoleShots
                )
            }
            .confirmationDialog(
                "¿Finalizar esta ronda?",
                isPresented: $showFinishRoundConfirm,
                titleVisibility: .visible
            ) {
                Button("Finalizar y guardar ronda") {
                    Task {
                        await caddy.closeActiveRound()
                        selectedTab = 2
                    }
                }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("La ronda quedará marcada como terminada en el historial de Rondas.")
            }
            .confirmationDialog(
                "¿Eliminar esta ronda por completo?",
                isPresented: $showDeleteRoundConfirm,
                titleVisibility: .visible
            ) {
                Button("Eliminar ronda", role: .destructive) {
                    if let rid = caddy.activeRound?.round.id {
                        Task {
                            await caddy.deleteRound(roundId: rid)
                            selectedTab = 2
                        }
                    }
                }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Se borrarán todos los golpes y tarjetas de esta ronda de forma irreversible.")
            }
        }
    }

    private var noActiveRoundCard: some View {
        VStack(spacing: 16) {
            Image(systemName: "figure.golf")
                .font(.system(size: 46))
                .foregroundStyle(Color(red: 0.08, green: 0.50, blue: 0.24))

            Text("No hay ninguna ronda en curso")
                .font(.title3.weight(.black))

            Text("Inicia una nueva ronda seleccionando campo y hándicap, o consulta tus rondas terminadas en el historial.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button {
                showNewRoundSheet = true
            } label: {
                Label("Iniciar Nueva Ronda", systemImage: "plus.circle.fill")
                    .font(.headline.weight(.black))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Color(red: 0.08, green: 0.50, blue: 0.24))
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }

            if !caddy.rounds.isEmpty {
                Button {
                    selectedTab = 2
                } label: {
                    Label("Ver historial de rondas (\(caddy.rounds.count))", systemImage: "list.bullet.clipboard")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color.wtCardElevated)
                        .foregroundStyle(.primary)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
            }
        }
        .padding(20)
        .background(Color.wtCard)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .shadow(color: .black.opacity(0.05), radius: 6, y: 2)
    }

    private var currentHoleMeta: CourseHoleDTO? {
        caddy.activeRound?.holes.first { $0.hole_number == caddy.currentHoleNumber }
    }

    private var currentHoleScore: HoleScoreDTO? {
        caddy.activeRound?.hole_scores.first { $0.hole_number == caddy.currentHoleNumber }
    }

    private var currentHoleShots: [ShotDTO] {
        (caddy.activeRound?.shots ?? []).filter { $0.hole_number == caddy.currentHoleNumber }
    }

    private func strokesForHole(_ holeNum: Int) -> Int {
        guard let detail = caddy.activeRound else { return 0 }
        if let closed = detail.hole_scores.first(where: { $0.hole_number == holeNum }) {
            return closed.strokes
        }
        let hShots = detail.shots.filter { $0.hole_number == holeNum }
        let hPens = hShots.reduce(0) { $0 + ($1.penalty_strokes ?? 0) }
        return hShots.count + hPens
    }

    private var cumulativeStrokesUpToCurrentHole: Int {
        guard caddy.activeRound != nil else { return 0 }
        return (1...caddy.currentHoleNumber).reduce(0) { partial, h in
            partial + strokesForHole(h)
        }
    }

    private var holeHeaderCard: some View {
        HStack(spacing: 10) {
            Button {
                if caddy.currentHoleNumber > 1 {
                    caddy.selectHole(caddy.currentHoleNumber - 1)
                }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.headline.bold())
                    .frame(width: 40, height: 40)
                    .background(Color.wtCardElevated)
                    .clipShape(Circle())
            }
            .disabled(caddy.currentHoleNumber <= 1)

            Spacer()

            VStack(spacing: 2) {
                Text("HOYO")
                    .font(.caption2.weight(.heavy))
                    .foregroundStyle(.secondary)
                Text("\(caddy.currentHoleNumber)")
                    .font(.title.weight(.black))
            }

            Spacer()

            if let meta = currentHoleMeta {
                let extra = meta.strokes_received
                HStack(spacing: 10) {
                    VStack(alignment: .center, spacing: 6) {
                        Text("Par \(meta.par)")
                            .font(.caption.weight(.black))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3)
                            .background(Color.primary)
                            .foregroundStyle(Color.wtCard)
                            .clipShape(Capsule())

                        Text("HCP: \(meta.stroke_index)")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .center, spacing: 6) {
                        Text("\(meta.distance_m) m")
                            .font(.caption.weight(.black))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3)
                            .background(Color.green.opacity(0.18))
                            .foregroundStyle(.green)
                            .clipShape(Capsule())

                        Text(extra >= 0 ? "+\(extra)" : "\(extra)")
                            .font(.caption.weight(.black))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 3)
                            .background(Color.amberBadge)
                            .foregroundStyle(Color.orange)
                            .clipShape(Capsule())
                    }
                }
            }

            Spacer()

            Button {
                if caddy.currentHoleNumber < 18 {
                    caddy.selectHole(caddy.currentHoleNumber + 1)
                }
            } label: {
                Image(systemName: "chevron.right")
                    .font(.headline.bold())
                    .frame(width: 40, height: 40)
                    .background(Color.wtCardElevated)
                    .clipShape(Circle())
            }
            .disabled(caddy.currentHoleNumber >= 18)
        }
        .padding(12)
        .background(Color.wtCard)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.05), radius: 5, y: 2)
    }

    private func hcpPointsForHole(_ holeNum: Int) -> Int {
        guard let detail = caddy.activeRound else { return 0 }
        if let closed = detail.hole_scores.first(where: { $0.hole_number == holeNum }),
           let pts = closed.stableford_points {
            return pts
        }
        let strokes = strokesForHole(holeNum)
        guard strokes > 0, let meta = detail.holes.first(where: { $0.hole_number == holeNum }) else { return 0 }
        let net = strokes - meta.strokes_received
        return max(0, 2 - (net - meta.par))
    }

    private func scratchPointsForHole(_ holeNum: Int) -> Int {
        guard let detail = caddy.activeRound else { return 0 }
        let strokes = strokesForHole(holeNum)
        guard strokes > 0, let meta = detail.holes.first(where: { $0.hole_number == holeNum }) else { return 0 }
        return max(0, 2 - (strokes - meta.par))
    }

    private var cumulativeHcpPointsUpToCurrentHole: Int {
        guard caddy.activeRound != nil else { return 0 }
        return (1...caddy.currentHoleNumber).reduce(0) { partial, h in
            partial + hcpPointsForHole(h)
        }
    }

    private var cumulativeScratchPointsUpToCurrentHole: Int {
        guard caddy.activeRound != nil else { return 0 }
        return (1...caddy.currentHoleNumber).reduce(0) { partial, h in
            partial + scratchPointsForHole(h)
        }
    }

    private var roundBannerCard: some View {
        let holeStrokes = strokesForHole(caddy.currentHoleNumber)
        let totalUpToHere = cumulativeStrokesUpToCurrentHole
        let holeHcpPts = hcpPointsForHole(caddy.currentHoleNumber)
        let totalHcpPts = cumulativeHcpPointsUpToCurrentHole
        let holeScratchPts = scratchPointsForHole(caddy.currentHoleNumber)
        let totalScratchPts = cumulativeScratchPointsUpToCurrentHole

        return VStack(spacing: 12) {
            HStack(alignment: .center, spacing: 8) {
                Text(caddy.activeRound?.round.course_name ?? "Ronda")
                    .font(.headline.weight(.black))
                    .lineLimit(2)

                Spacer()

                if isReadOnlyRound {
                    Button {
                        caddy.exitRoundView()
                    } label: {
                        Label("Salir", systemImage: "xmark.circle.fill")
                            .font(.subheadline.weight(.black))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Color.white.opacity(0.22))
                            .foregroundStyle(.white)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack(spacing: 8) {
                // Bloque 1: Golpes Hoyo / Total
                VStack(spacing: 3) {
                    Text("GOLPES H\(caddy.currentHoleNumber) / TOT")
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(.white.opacity(0.75))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(holeStrokes)")
                            .font(.system(size: 24, weight: .black, design: .rounded).monospacedDigit())
                            .foregroundStyle(.white)
                        Text("/")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white.opacity(0.5))
                        Text("\(totalUpToHere)")
                            .font(.system(size: 24, weight: .black, design: .rounded).monospacedDigit())
                            .foregroundStyle(.orange)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .padding(.horizontal, 6)
                .background(Color.white.opacity(0.09))
                .clipShape(RoundedRectangle(cornerRadius: 12))

                // Bloque 2: Puntos HCP Hoyo / Total
                VStack(spacing: 3) {
                    Text("PTS HCP H\(caddy.currentHoleNumber) / TOT")
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(.green.opacity(0.95))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(holeHcpPts)")
                            .font(.system(size: 24, weight: .black, design: .rounded).monospacedDigit())
                            .foregroundStyle(.green)
                        Text("/")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white.opacity(0.5))
                        Text("\(totalHcpPts)")
                            .font(.system(size: 24, weight: .black, design: .rounded).monospacedDigit())
                            .foregroundStyle(.green)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .padding(.horizontal, 6)
                .background(Color.green.opacity(0.16))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.green.opacity(0.35), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 12))

                // Bloque 3: Puntos Scratch Hoyo / Total
                VStack(spacing: 3) {
                    Text("SCRATCH H\(caddy.currentHoleNumber) / TOT")
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(.cyan.opacity(0.95))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(holeScratchPts)")
                            .font(.system(size: 24, weight: .black, design: .rounded).monospacedDigit())
                            .foregroundStyle(.cyan)
                        Text("/")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white.opacity(0.5))
                        Text("\(totalScratchPts)")
                            .font(.system(size: 24, weight: .black, design: .rounded).monospacedDigit())
                            .foregroundStyle(.cyan)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .padding(.horizontal, 6)
                .background(Color.cyan.opacity(0.14))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.cyan.opacity(0.35), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            if isReadOnlyRound {
                Button {
                    caddy.exitRoundView()
                } label: {
                    Label("Salir de la ronda (Volver a inicio)", systemImage: "rectangle.portrait.and.arrow.right")
                        .font(.subheadline.weight(.black))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Color.white.opacity(0.18))
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
            } else {
                HStack(spacing: 8) {
                    Button {
                        showFinishRoundConfirm = true
                    } label: {
                        Label("Finalizar Ronda", systemImage: "checkmark.seal.fill")
                            .font(.caption.weight(.black))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(Color.green.opacity(0.28))
                            .foregroundStyle(.green)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }

                    Button {
                        showDeleteRoundConfirm = true
                    } label: {
                        Label("Eliminar Ronda", systemImage: "trash.fill")
                            .font(.caption.weight(.black))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(Color.red.opacity(0.25))
                            .foregroundStyle(.red)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
        }
        .padding(12)
        .background(Color(red: 0.06, green: 0.09, blue: 0.16))
        .foregroundStyle(.white)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var readOnlyActionCard: some View {
        VStack(spacing: 10) {
            HStack {
                Label("Ronda finalizada · Solo lectura", systemImage: "lock.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                Spacer()
                if let stb = currentHoleScore?.stableford_points {
                    Text("\(stb) pts")
                        .font(.caption.weight(.black))
                        .foregroundStyle(.green)
                }
            }

            Button {
                showHoleDetailSheet = true
            } label: {
                Label("Ver detalle del hoyo \(caddy.currentHoleNumber)", systemImage: "doc.text.magnifyingglass")
                    .font(.subheadline.weight(.black))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Color.primary)
                    .foregroundStyle(Color.wtCard)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }
        }
        .padding(12)
        .background(Color.wtCard)
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    private var clubGridCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("1. PALO")
                    .font(.caption2.weight(.heavy))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(caddy.selectedClub.spokenName)
                    .font(.caption.weight(.black))
            }

            LazyVGrid(columns: clubColumns, spacing: 8) {
                ForEach(GolfClub.allCases) { club in
                    Button {
                        caddy.selectedClub = club
                    } label: {
                        Text(club.rawValue)
                            .font(.subheadline.weight(.black))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(caddy.selectedClub == club ? Color.primary : Color.wtCardElevated)
                            .foregroundStyle(caddy.selectedClub == club ? Color.wtCard : .primary)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
        }
        .padding(12)
        .background(Color.wtCard)
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    private var shotOutcomeCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("2. RESULTADO Y DIRECCIÓN")
                .font(.caption2.weight(.heavy))
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                Button {
                    caddy.isGoodShot = true
                } label: {
                    Text("✓ Bueno (Media)")
                        .font(.caption.weight(.black))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(caddy.isGoodShot ? Color(red: 0.08, green: 0.50, blue: 0.24) : Color.wtCardElevated)
                        .foregroundStyle(caddy.isGoodShot ? .white : .primary)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }

                Button {
                    caddy.isGoodShot = false
                    caddy.cancelShotMeasurement()
                } label: {
                    Text("✕ Malo (Solo suma)")
                        .font(.caption.weight(.black))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(!caddy.isGoodShot ? Color.red : Color.wtCardElevated)
                        .foregroundStyle(!caddy.isGoodShot ? .white : .primary)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }

            HStack(spacing: 8) {
                Button {
                    caddy.fairwayHit = true
                } label: {
                    Text("🟢 Calle")
                        .font(.caption.weight(.black))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(caddy.fairwayHit ? Color.green.opacity(0.22) : Color.wtCardElevated)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(caddy.fairwayHit ? Color.green : .clear, lineWidth: 2))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }

                Button {
                    caddy.fairwayHit = false
                } label: {
                    Text("🟠 Fuera")
                        .font(.caption.weight(.black))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(!caddy.fairwayHit ? Color.orange.opacity(0.22) : Color.wtCardElevated)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(!caddy.fairwayHit ? Color.orange : .clear, lineWidth: 2))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }

                Picker("Penalización", selection: $caddy.penaltyStrokes) {
                    Text("0 Pen").tag(0)
                    Text("+1 Pen").tag(1)
                    Text("+2 Pen").tag(2)
                }
                .pickerStyle(.menu)
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .background(Color.wtCardElevated)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }
        .padding(12)
        .background(Color.wtCard)
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    private var distanceCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("3. DISTANCIA DEL GOLPE")
                    .font(.caption2.weight(.heavy))
                    .foregroundStyle(.secondary)
                Spacer()
                if let acc = caddy.currentAccuracyM {
                    Text("GPS ±\(acc) m")
                        .font(.caption2.bold())
                        .foregroundStyle(acc <= 10 ? .green : .orange)
                }
            }

            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "ruler")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.secondary)

                    if caddy.isMeasuringGPS {
                        Text(caddy.liveGPSDistanceM.map { "≈\($0)" } ?? "—")
                            .font(.system(size: 30, weight: .black, design: .rounded).monospacedDigit())
                            .frame(minWidth: 72)
                    } else {
                        TextField("0", value: Binding(
                            get: { caddy.manualDistanceM },
                            set: { value in
                                caddy.manualDistanceM = min(450, max(0, value))
                                caddy.useManualDistance()
                            }
                        ), format: .number)
                            .keyboardType(.numberPad)
                            .focused($isDistanceInputFocused)
                            .multilineTextAlignment(.center)
                            .font(.system(size: 30, weight: .black, design: .rounded).monospacedDigit())
                            .frame(minWidth: 72)
                    }

                    Text("m")
                        .font(.title3.weight(.black))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .padding(.horizontal, 12)
                .background(Color.wtCardElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(isDistanceInputFocused ? Color(red: 0.08, green: 0.50, blue: 0.24) : Color.clear, lineWidth: 2)
                )
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .onTapGesture {
                    if !caddy.isMeasuringGPS { isDistanceInputFocused = true }
                }

                if isDistanceInputFocused {
                    Button("Listo") {
                        isDistanceInputFocused = false
                    }
                    .font(.subheadline.weight(.black))
                    .padding(.horizontal, 14)
                    .frame(height: 52)
                    .background(Color(red: 0.08, green: 0.50, blue: 0.24))
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                } else if caddy.manualDistanceM > 0 {
                    Button {
                        caddy.manualDistanceM = 0
                        caddy.useManualDistance()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                            .frame(width: 48, height: 52)
                            .background(Color.wtCardElevated)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                }
            }

            if let dh = (caddy.isMeasuringGPS ? caddy.liveElevationDeltaM : caddy.lastElevationDeltaM),
               abs(dh) >= 2 {
                let pl = (caddy.isMeasuringGPS ? caddy.livePlaysLikeDistanceM : caddy.lastPlaysLikeDistanceM)
                    ?? caddy.computePlaysLikeDistance(horizontalM: caddy.manualDistanceM, elevationDeltaM: dh)
                let isUp = dh > 0
                HStack(spacing: 8) {
                    Image(systemName: isUp ? "arrow.up.right.circle.fill" : "arrow.down.right.circle.fill")
                        .foregroundStyle(isUp ? .orange : .cyan)
                    Text(isUp ? "Cuesta arriba: +\(dh) m" : "Cuesta abajo: \(dh) m")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(isUp ? .orange : .cyan)
                    Spacer()
                    if pl > 0 {
                        Text("Equiv. ≈\(pl) m en llano")
                            .font(.caption.weight(.black))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background((isUp ? Color.orange : Color.cyan).opacity(0.16))
                            .foregroundStyle(isUp ? .orange : .cyan)
                            .clipShape(Capsule())
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Color.wtCardElevated)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }

            Text(caddy.gpsMessage)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if caddy.isMeasuringGPS {
                HStack(spacing: 8) {
                    Button {
                        isDistanceInputFocused = false
                        Task { _ = await caddy.stopShotMeasurementAsync() }
                    } label: {
                        Label(caddy.isAcquiringStartAnchor ? "Estabilizando salida…" :
                              (caddy.isAcquiringEndAnchor ? "Estabilizando llegada…" : "2. Parar medición en bola"),
                              systemImage: "stop.circle.fill")
                            .font(.subheadline.weight(.black))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(Color.orange)
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .disabled(caddy.isAcquiringStartAnchor || caddy.isAcquiringEndAnchor || caddy.isRecordingShot)

                    Button("✕") {
                        caddy.cancelShotMeasurement()
                    }
                    .font(.headline.weight(.black))
                    .frame(width: 46, height: 46)
                    .background(Color.wtCardElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
            } else {
                Button {
                    isDistanceInputFocused = false
                    Task { _ = await caddy.startShotMeasurementAsync() }
                } label: {
                    Label("1. Iniciar medición salida GPS", systemImage: "location.fill")
                        .font(.subheadline.weight(.black))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(Color.wtCardElevated)
                        .foregroundStyle(.primary)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .disabled(caddy.isRecordingShot)
            }
        }
        .padding(12)
        .background(Color.wtCard)
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    private var actionButtonsCard: some View {
        HStack(spacing: 10) {
            Button {
                isDistanceInputFocused = false
                Task {
                    _ = await caddy.recordShot()
                }
            } label: {
                Label("AÑADIR GOLPE", systemImage: "plus.circle.fill")
                    .font(.subheadline.weight(.black))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Color(red: 0.08, green: 0.50, blue: 0.24))
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
            }
            .disabled(caddy.isRecordingShot || caddy.isAcquiringStartAnchor || caddy.isAcquiringEndAnchor)

            Button {
                prepareCloseHoleModal()
                showCloseHoleSheet = true
            } label: {
                Label("CERRAR HOYO", systemImage: "flag.checkered")
                    .font(.subheadline.weight(.black))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Color.primary)
                    .foregroundStyle(Color.wtCard)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
            }
            .disabled(caddy.isRecordingShot || caddy.isAcquiringStartAnchor || caddy.isAcquiringEndAnchor)
        }
    }

    private func prepareCloseHoleModal() {
        let holeShots = currentHoleShots
        let par = currentHoleMeta?.par ?? 4

        // Golpes grabados de palos largos/hierros/wedges (sin contar putts)
        let recordedClubShotsCount = holeShots.filter { $0.club != GolfClub.putt.rawValue }.count
        let recordedPuttsCount = holeShots.filter { $0.club == GolfClub.putt.rawValue }.count
        let recordedPenaltiesCount = holeShots.reduce(0) { $0 + ($1.penalty_strokes ?? 0) }
        let firstTeeShot = holeShots.first
        let drShot = holeShots.first { $0.club == GolfClub.dr.rawValue }
        let defaultTeeClub = firstTeeShot?.club ?? (caddy.selectedClub != .putt ? caddy.selectedClub.rawValue : GolfClub.dr.rawValue)

        if let existing = currentHoleScore {
            // Hoyo ya cerrado: recuperar exactamente los valores guardados
            let savedPutts = max(0, existing.putts ?? recordedPuttsCount)
            let savedPens = max(0, existing.penalty_strokes ?? recordedPenaltiesCount)
            let savedApp = max(0, existing.approaches ?? 0)

            // Si el usuario tiene golpes grabados con palo en el hoyo, mostramos esos; si cerró en modo rápido, deducimos los golpes largos
            if recordedClubShotsCount > 0 {
                closeHoleRecordedClubShots = recordedClubShotsCount
            } else {
                closeHoleRecordedClubShots = max(0, existing.strokes - savedPutts - savedApp - savedPens)
            }
            closeHoleApproaches = savedApp
            closeHolePutts = savedPutts
            closeHolePenalties = savedPens
            closeHoleTeeClub = existing.tee_club ?? defaultTeeClub
            closeHoleFairway = existing.fairway_hit ?? firstTeeShot?.fairway_hit ?? drShot?.fairway_hit ?? caddy.fairwayHit
            if let savedGir = existing.gir {
                closeHoleGir = savedGir
            } else {
                let strokesToGreen = max(1, existing.strokes - savedPutts)
                closeHoleGir = strokesToGreen <= max(1, par - 2)
            }
        } else {
            // Hoyo nuevo sin cerrar:
            // - Golpes de hierros/driver/wedges grabados = recordedClubShotsCount
            // - Approaches empieza en 0 (para que el usuario añada los approaches cortos de alrededor del green)
            // - Putts = putts grabados con palo Putt (o 2 por defecto si no grabó ningún putt)
            // - Penalizaciones = penalizaciones acumuladas en los golpes del hoyo
            closeHoleRecordedClubShots = recordedClubShotsCount
            closeHoleApproaches = 0
            closeHolePutts = recordedPuttsCount > 0 ? recordedPuttsCount : 2
            closeHolePenalties = recordedPenaltiesCount
            closeHoleTeeClub = defaultTeeClub
            closeHoleFairway = firstTeeShot?.fairway_hit ?? drShot?.fairway_hit ?? caddy.fairwayHit

            let initialTotal = max(1, closeHoleRecordedClubShots + closeHoleApproaches + closeHolePutts + closeHolePenalties)
            let strokesToGreen = max(1, initialTotal - closeHolePutts)
            closeHoleGir = strokesToGreen <= max(1, par - 2)
        }
    }

    private var holeShotsListCard: some View {
        let holeShots = currentHoleShots
        let closedScore = currentHoleScore
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("GOLPES EN HOYO \(caddy.currentHoleNumber) (\(holeShots.count))")
                    .font(.caption2.weight(.heavy))
                    .foregroundStyle(.secondary)
                Spacer()
                if let cs = closedScore {
                    Text("Cerrado: \(cs.strokes) golpes (\(cs.stableford_points ?? 0) pts)")
                        .font(.caption2.weight(.black))
                        .foregroundStyle(.green)
                }
            }

            if holeShots.isEmpty {
                Text("Aún no has registrado golpes en este hoyo.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(holeShots.enumerated()), id: \.offset) { idx, shot in
                    HStack(spacing: 8) {
                        Text("#\(idx + 1) · \(shot.club)")
                            .font(.subheadline.weight(.bold))
                        if let fw = shot.fairway_hit {
                            Text(fw ? "Calle" : "Fuera")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(fw ? Color.green.opacity(0.18) : Color.orange.opacity(0.18))
                                .clipShape(Capsule())
                        }
                        if let pen = shot.penalty_strokes, pen > 0 {
                            Text("+\(pen)P")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Color.red.opacity(0.18))
                                .foregroundStyle(.red)
                                .clipShape(Capsule())
                        }
                        Spacer()
                        if let d = shot.distance_m, d > 0 {
                            VStack(alignment: .trailing, spacing: 1) {
                                Text("\(Int(d.rounded())) m")
                                    .font(.subheadline.weight(.black))
                                    .foregroundStyle(.green)
                                if let dh = shot.elevation_delta_m, abs(dh) >= 2,
                                   let pl = shot.plays_like_distance_m {
                                    Text("\(dh > 0 ? "+" : "")\(dh)m · eq. \(pl)m")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(dh > 0 ? .orange : .cyan)
                                }
                            }
                        } else {
                            Text(shot.quality == "miss" ? "Malo" : "—")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        if !isReadOnlyRound, shot.client_uuid != nil {
                            Button {
                                Task { await caddy.removeShot(clientUUID: shot.client_uuid) }
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 3)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.wtCard)
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }
}



// MARK: - Modal Detalle del Hoyo (Solo Lectura en Rondas Cerradas)

struct HoleDetailSheetView: View {
    @Environment(\.dismiss) private var dismiss
    let holeNumber: Int
    let holeMeta: CourseHoleDTO?
    let holeScore: HoleScoreDTO?
    let shots: [ShotDTO]

    var body: some View {
        NavigationStack {
            List {
                Section("Resumen Hoyo \(holeNumber)") {
                    if let meta = holeMeta {
                        HStack {
                            Text("Par / Distancia / HCP")
                            Spacer()
                            Text("Par \(meta.par) · \(meta.distance_m) m · HCP \(meta.stroke_index)")
                                .font(.subheadline.weight(.bold))
                        }
                    }

                    if let hs = holeScore {
                        HStack {
                            Text("Golpes totales")
                            Spacer()
                            Text("\(hs.strokes)")
                                .font(.headline.weight(.black))
                        }
                        HStack {
                            Text("Putts")
                            Spacer()
                            Text("\(hs.putts ?? shots.filter { $0.club == GolfClub.putt.rawValue }.count)")
                                .bold()
                        }
                        HStack {
                            Text("Approaches / Golpes cortos")
                            Spacer()
                            let appVal = hs.approaches ?? 0
                            Text("\(appVal)")
                                .bold()
                        }
                        HStack {
                            Text("Penalizaciones")
                            Spacer()
                            let penVal = hs.penalty_strokes ?? shots.reduce(0) { $0 + ($1.penalty_strokes ?? 0) }
                            Text(penVal > 0 ? "+\(penVal)" : "0")
                                .bold()
                                .foregroundStyle(penVal > 0 ? .red : .primary)
                        }
                        if (holeMeta?.par ?? 4) >= 4, let fw = hs.fairway_hit {
                            HStack {
                                Text(hs.tee_club != nil ? "Salida en calle (\(hs.tee_club!))" : "Salida en calle")
                                Spacer()
                                Text(fw ? "🟢 En calle" : "🟠 Fuera de calle")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(fw ? .green : .orange)
                            }
                        }
                        if let gir = hs.gir {
                            HStack {
                                Text("Green en Regulación (GIR)")
                                Spacer()
                                Text(gir ? "✅ Sí" : "❌ No")
                                    .font(.subheadline.weight(.bold))
                            }
                        }
                        if let stb = hs.stableford_points {
                            HStack {
                                Text("Puntos Stableford")
                                Spacer()
                                Text("\(stb) pts")
                                    .font(.headline.weight(.black))
                                    .foregroundStyle(.green)
                            }
                        }
                    } else {
                        let penVal = shots.reduce(0) { $0 + ($1.penalty_strokes ?? 0) }
                        let puttVal = shots.filter { $0.club == GolfClub.putt.rawValue }.count
                        HStack {
                            Text("Putts registrados")
                            Spacer()
                            Text("\(puttVal)").bold()
                        }
                        HStack {
                            Text("Penalizaciones")
                            Spacer()
                            Text(penVal > 0 ? "+\(penVal)" : "0").bold()
                        }
                    }
                }

                Section("Golpes Grabados y Distancias (\(shots.count))") {
                    if shots.isEmpty {
                        Text("No se grabaron golpes individuales en este hoyo.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(Array(shots.enumerated()), id: \.offset) { idx, shot in
                            HStack(spacing: 8) {
                                Text("#\(idx + 1) · \(shot.club)")
                                    .font(.subheadline.weight(.bold))

                                if let fw = shot.fairway_hit {
                                    Text(fw ? "Calle" : "Fuera")
                                        .font(.caption2.weight(.bold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(fw ? Color.green.opacity(0.18) : Color.orange.opacity(0.18))
                                        .clipShape(Capsule())
                                }

                                if let pen = shot.penalty_strokes, pen > 0 {
                                    Text("+\(pen) Pen")
                                        .font(.caption2.weight(.bold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.red.opacity(0.18))
                                        .foregroundStyle(.red)
                                        .clipShape(Capsule())
                                }

                                Spacer()

                                if let d = shot.distance_m, d > 0 {
                                    Text("\(Int(d.rounded())) m")
                                        .font(.subheadline.weight(.black))
                                        .foregroundStyle(.green)
                                } else {
                                    Text(shot.quality == "miss" ? "Malo" : "—")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Detalle Hoyo \(holeNumber)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Cerrar") {
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - Modal Nueva Ronda (con botón Cancelar para salir sin bloquear)

struct NewRoundSheetView: View {
    @EnvironmentObject var caddy: GolfCaddyManager
    @Environment(\.dismiss) private var dismiss

    var onCreated: (() -> Void)? = nil

    @State private var selectedCourseId: Int = 1
    @State private var handicapText: String = "22.0"
    @State private var isCreating: Bool = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Selecciona Campo") {
                    if caddy.courses.isEmpty {
                        HStack {
                            ProgressView()
                            Text("Cargando campos...")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .task {
                            await caddy.refreshCourses()
                            if let first = caddy.courses.first {
                                selectedCourseId = first.id
                            }
                        }
                    } else {
                        Picker("Campo", selection: $selectedCourseId) {
                            ForEach(caddy.courses) { c in
                                Text("\(c.name) (\(c.tees ?? "Amarillas"))").tag(c.id)
                            }
                        }
                    }
                }
                Section("Hándicap Exacto") {
                    TextField("22.0", text: $handicapText)
                        .keyboardType(.decimalPad)
                }
                Section {
                    Button {
                        let hcp = Double(handicapText.replacingOccurrences(of: ",", with: ".")) ?? 22.0
                        let cid = caddy.courses.first(where: { $0.id == selectedCourseId })?.id ?? caddy.courses.first?.id ?? 1
                        isCreating = true
                        Task {
                            let ok = await caddy.startNewRound(courseId: cid, handicapIndex: hcp)
                            isCreating = false
                            if ok {
                                onCreated?()
                                dismiss()
                            }
                        }
                    } label: {
                        HStack {
                            Spacer()
                            if isCreating {
                                ProgressView()
                            } else {
                                Text("Comenzar Ronda")
                                    .fontWeight(.black)
                            }
                            Spacer()
                        }
                    }
                    .disabled(isCreating)
                }
            }
            .navigationTitle("Nueva Ronda")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") {
                        dismiss()
                    }
                }
            }
            .onAppear {
                if let first = caddy.courses.first {
                    selectedCourseId = first.id
                }
            }
        }
    }
}

// MARK: - Modal Cerrar Hoyo (Desglose claro + Puntos HCP/Scratch + Diseño Deportivo)

struct CloseHoleSheetView: View {
    @Environment(\.dismiss) private var dismiss
    let holeNumber: Int
    let par: Int
    let strokeIndex: Int
    let strokesReceived: Int
    let recordedShots: [ShotDTO]

    @Binding var recordedClubShots: Int
    @Binding var approaches: Int
    @Binding var putts: Int
    @Binding var penalties: Int
    @Binding var fairwayHit: Bool
    @Binding var teeClub: String
    @Binding var gir: Bool

    private let teeClubOptions: [GolfClub] = [.dr, .w3, .w5, .i5, .i6, .i7, .i8, .i9, .pw]

    let onConfirm: (Int) -> Void

    // Total del hoyo calculado dinámicamente sumando cada componente
    private var totalStrokes: Int {
        max(1, recordedClubShots + approaches + putts + penalties)
    }

    // Puntos Stableford con Hándicap (Neto)
    private var hcpStablefordPoints: Int {
        let netScore = totalStrokes - strokesReceived
        let diff = netScore - par
        return max(0, 2 - diff)
    }

    // Puntos Stableford Scratch (Bruto, sin golpes extra)
    private var scratchStablefordPoints: Int {
        let diff = totalStrokes - par
        return max(0, 2 - diff)
    }

    // Etiqueta del resultado respecto al Par (Birdie, Par, Bogey, Doble Bogey...)
    private var scoreRelativeLabel: String {
        let diff = totalStrokes - par
        switch diff {
        case ...(-2): return "Eagle (\(diff))"
        case -1: return "Birdie (-1)"
        case 0: return "Par (E)"
        case 1: return "Bogey (+1)"
        case 2: return "Doble Bogey (+2)"
        default: return "+\(diff) sobre Par"
        }
    }

    private func recalculateAutoGir() {
        let strokesToGreen = max(1, totalStrokes - putts)
        gir = strokesToGreen <= max(1, par - 2)
    }

    private var clubShotsSummaryText: String {
        let nonPuttShots = recordedShots.filter { $0.club != GolfClub.putt.rawValue }
        if nonPuttShots.isEmpty {
            return "Sin golpes grabados con palo (puedes ajustarlos abajo)"
        }
        let list = nonPuttShots.map { s -> String in
            if let d = s.distance_m, d > 0 {
                return "\(s.club) (\(Int(d.rounded()))m)"
            }
            return s.club
        }
        return list.joined(separator: " · ")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                    VStack(spacing: 14) {
                    // 1. Tarjeta Marcador Principal: Golpes Totales + Puntos HCP y Scratch
                    VStack(spacing: 12) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("HOYO \(holeNumber) · PAR \(par)")
                                    .font(.caption.weight(.heavy))
                                    .foregroundStyle(.white.opacity(0.75))
                                Text("HCP \(strokeIndex) · \(strokesReceived >= 0 ? "+\(strokesReceived)" : "\(strokesReceived)") golpes extra")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.orange)
                            }
                            Spacer()
                            Text(scoreRelativeLabel)
                                .font(.caption.weight(.black))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Color.white.opacity(0.14))
                                .clipShape(Capsule())
                        }

                        HStack(spacing: 10) {
                            // Caja 1: Golpes Totales del Hoyo
                            VStack(spacing: 3) {
                                Text("GOLPES TOTALES")
                                    .font(.system(size: 10, weight: .heavy))
                                    .foregroundStyle(.white.opacity(0.72))
                                Text("\(totalStrokes)")
                                    .font(.system(size: 32, weight: .black, design: .rounded).monospacedDigit())
                                    .foregroundStyle(.white)
                                Text("\(recordedClubShots) palos + \(approaches) app + \(putts) putt\(penalties > 0 ? " + \(penalties) pen" : "")")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.75))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .padding(.horizontal, 6)
                            .background(Color.white.opacity(0.08))
                            .clipShape(RoundedRectangle(cornerRadius: 14))

                            // Caja 2: Puntos con HCP (Stableford Neto)
                            VStack(spacing: 3) {
                                Text("PUNTOS HCP")
                                    .font(.system(size: 10, weight: .heavy))
                                    .foregroundStyle(.green.opacity(0.9))
                                Text("\(hcpStablefordPoints)")
                                    .font(.system(size: 32, weight: .black, design: .rounded).monospacedDigit())
                                    .foregroundStyle(.green)
                                Text("Neto \(totalStrokes - strokesReceived)")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.75))
                            }
                            .frame(width: 92)
                            .padding(.vertical, 10)
                            .background(Color.green.opacity(0.18))
                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.green.opacity(0.45), lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 14))

                            // Caja 3: Puntos Scratch (Stableford Bruto)
                            VStack(spacing: 3) {
                                Text("SCRATCH")
                                    .font(.system(size: 10, weight: .heavy))
                                    .foregroundStyle(.orange.opacity(0.95))
                                Text("\(scratchStablefordPoints)")
                                    .font(.system(size: 32, weight: .black, design: .rounded).monospacedDigit())
                                    .foregroundStyle(.orange)
                                Text("Bruto \(totalStrokes)")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.75))
                            }
                            .frame(width: 92)
                            .padding(.vertical, 10)
                            .background(Color.orange.opacity(0.16))
                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.orange.opacity(0.45), lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                    }
                    .padding(14)
                    .background(Color(red: 0.06, green: 0.09, blue: 0.16))
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 20))

                    // 2. Desglose de Golpes del Hoyo (4 filas independientes y claras)
                    VStack(spacing: 10) {
                        HStack {
                            Text("DESGLOSE DE GOLPES DEL HOYO")
                                .font(.caption2.weight(.heavy))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("Suma = \(totalStrokes)")
                                .font(.caption.weight(.black))
                                .foregroundStyle(.primary)
                        }

                        // Fila A: Golpes de Hierros / Driver / Sands
                        strokeCounterRow(
                            icon: "figure.golf",
                            iconColor: Color(red: 0.08, green: 0.50, blue: 0.24),
                            title: "Golpes de hierros / Driver",
                            subtitle: clubShotsSummaryText,
                            value: $recordedClubShots,
                            minVal: 0,
                            maxVal: 12
                        )

                        Divider()

                        // Fila B: Golpes de Approaches (empieza en 0 si no se cerraron antes)
                        strokeCounterRow(
                            icon: "scope",
                            iconColor: .blue,
                            title: "Golpes de approaches",
                            subtitle: "Aproximaciones cortas alrededor de green",
                            value: $approaches,
                            minVal: 0,
                            maxVal: 8
                        )

                        Divider()

                        // Fila C: Golpes de Putts
                        strokeCounterRow(
                            icon: "flag.fill",
                            iconColor: .purple,
                            title: "Golpes de putts",
                            subtitle: "Golpes realizados en el green",
                            value: $putts,
                            minVal: 0,
                            maxVal: 8
                        )

                        Divider()

                        // Fila D: Penalizaciones
                        strokeCounterRow(
                            icon: "exclamationmark.triangle.fill",
                            iconColor: .red,
                            title: "Penalizaciones",
                            subtitle: "Agua, fuera de límites o dropaje (+1 / +2)",
                            value: $penalties,
                            minVal: 0,
                            maxVal: 6
                        )
                    }
                    .padding(14)
                    .background(Color.wtCard)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                    .shadow(color: .black.opacity(0.04), radius: 5, y: 2)

                    // 3. Estadísticas del Hoyo: Salida en calle (cualquier palo) + GIR
                    VStack(spacing: 12) {
                        if par >= 4 {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Label("Salida en calle", systemImage: "arrow.up.forward.circle.fill")
                                            .font(.subheadline.weight(.bold))
                                        Text("Palo de salida: \(teeClub)")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    HStack(spacing: 6) {
                                        Button {
                                            fairwayHit = true
                                        } label: {
                                            Text("Calle")
                                                .font(.caption.weight(.black))
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 7)
                                                .background(fairwayHit ? Color.green : Color.wtCardElevated)
                                                .foregroundStyle(fairwayHit ? .white : .primary)
                                                .clipShape(Capsule())
                                        }

                                        Button {
                                            fairwayHit = false
                                        } label: {
                                            Text("Fuera")
                                                .font(.caption.weight(.black))
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 7)
                                                .background(!fairwayHit ? Color.orange : Color.wtCardElevated)
                                                .foregroundStyle(!fairwayHit ? .white : .primary)
                                                .clipShape(Capsule())
                                        }
                                    }
                                }

                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 6) {
                                        ForEach(teeClubOptions) { club in
                                            Button {
                                                teeClub = club.rawValue
                                            } label: {
                                                Text(club.rawValue)
                                                    .font(.caption2.weight(.black))
                                                    .padding(.horizontal, 10)
                                                    .padding(.vertical, 5)
                                                    .background(teeClub == club.rawValue ? Color.primary : Color.wtCardElevated)
                                                    .foregroundStyle(teeClub == club.rawValue ? Color.wtCard : .primary)
                                                    .clipShape(Capsule())
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }

                            Divider()
                        }

                        Toggle(isOn: $gir) {
                            VStack(alignment: .leading, spacing: 2) {
                                Label("Green en Regulación (GIR)", systemImage: "checkmark.circle.fill")
                                    .font(.subheadline.weight(.bold))
                                Text("Calculado automáticamente según golpes y putts")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .tint(Color(red: 0.08, green: 0.50, blue: 0.24))
                    }
                    .padding(14)
                    .background(Color.wtCard)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                    .shadow(color: .black.opacity(0.04), radius: 5, y: 2)

                    // 4. Botón Confirmar Cierre
                    Button {
                        onConfirm(totalStrokes)
                    } label: {
                        HStack {
                            Image(systemName: "checkmark.seal.fill")
                            Text("Guardar Hoyo \(holeNumber) (\(totalStrokes) golpes · \(hcpStablefordPoints) pts)")
                                .font(.headline.weight(.black))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(Color(red: 0.08, green: 0.50, blue: 0.24))
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                }
                .padding()
            }
            .background(Color.wtBackground)
            .navigationTitle("Cerrar Hoyo \(holeNumber)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") {
                        dismiss()
                    }
                }
            }
            .onChange(of: recordedClubShots) { _, _ in recalculateAutoGir() }
            .onChange(of: approaches) { _, _ in recalculateAutoGir() }
            .onChange(of: putts) { _, _ in recalculateAutoGir() }
            .onChange(of: penalties) { _, _ in recalculateAutoGir() }
        }
    }

    @ViewBuilder
    private func strokeCounterRow(
        icon: String,
        iconColor: Color,
        title: String,
        subtitle: String,
        value: Binding<Int>,
        minVal: Int,
        maxVal: Int
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(iconColor)
                .frame(width: 30, height: 30)
                .background(iconColor.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.bold))
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer()

            HStack(spacing: 8) {
                Button {
                    if value.wrappedValue > minVal {
                        value.wrappedValue -= 1
                    }
                } label: {
                    Image(systemName: "minus")
                        .font(.caption.weight(.black))
                        .frame(width: 32, height: 32)
                        .background(Color.wtCardElevated)
                        .foregroundStyle(value.wrappedValue > minVal ? .primary : .tertiary)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(value.wrappedValue <= minVal)

                Text("\(value.wrappedValue)")
                    .font(.headline.weight(.black).monospacedDigit())
                    .frame(minWidth: 22)

                Button {
                    if value.wrappedValue < maxVal {
                        value.wrappedValue += 1
                    }
                } label: {
                    Image(systemName: "plus")
                        .font(.caption.weight(.black))
                        .frame(width: 32, height: 32)
                        .background(iconColor.opacity(0.16))
                        .foregroundStyle(iconColor)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(value.wrappedValue >= maxVal)
            }
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Pestaña 2: Estadísticas (Dashboard Deportivo Completo: Totales, Por Campo, Salidas, Juego Corto y Palos)

struct StatsTabView: View {
    @EnvironmentObject var caddy: GolfCaddyManager
    @State private var selectedCourseFilter: Int? = nil

    private var activeScopeTitle: String {
        if let cid = selectedCourseFilter,
           let found = caddy.stats?.by_course?.first(where: { $0.course_id == cid }) {
            return found.course_name
        }
        return "Todos los campos"
    }

    private func formatPct(_ value: Double?) -> String {
        guard let v = value else { return "—" }
        return String(format: "%.1f%%", v)
    }

    private func formatAvg(_ value: Double?) -> String {
        guard let v = value else { return "—" }
        return String(format: "%.2f", v)
    }

    private func formatVsPar(_ diff: Int?) -> String {
        guard let d = diff else { return "—" }
        if d == 0 { return "E" }
        return d > 0 ? "+\(d)" : "\(d)"
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                AppTopBrandHeader(screenTitle: "Estadísticas")

                ScrollView {
                    VStack(spacing: 14) {
                    if let s = caddy.stats {
                        if let courseList = s.by_course, !courseList.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    courseFilterChip(title: "Todos (\(courseList.reduce(0) { $0 + $1.rounds_count }))", courseId: nil)
                                    ForEach(courseList) { c in
                                        if let cid = c.course_id {
                                            courseFilterChip(
                                                title: "\(c.course_name.replacingOccurrences(of: " (Amarillas)", with: "")) (\(c.rounds_count))",
                                                courseId: cid
                                            )
                                        }
                                    }
                                }
                                .padding(.horizontal, 2)
                            }
                        }

                        heroScoreboardCard(s)
                        teeAccuracyCard(s)
                        shortGameAndParCard(s)

                        if let scratch = s.scratch_distribution, let net = s.net_distribution {
                            scoreDistributionCard(scratch: scratch, net: net)
                        }

                        if selectedCourseFilter == nil, let coursesStats = s.by_course, !coursesStats.isEmpty {
                            coursesComparisonCard(coursesStats)
                        }

                        clubsDistancesCard(s.clubs ?? [])
                    } else {
                        ProgressView("Cargando estadísticas...")
                            .padding(.top, 40)
                    }
                    }
                    .padding()
                }
            }
            .background(Color.wtBackground)
            .toolbar(.hidden, for: .navigationBar)
            .refreshable {
                await caddy.refreshStats(courseId: selectedCourseFilter)
            }
            .task {
                caddy.selectedStatsCourseId = selectedCourseFilter
                await caddy.refreshStats(courseId: selectedCourseFilter)
            }
        }
    }

    @ViewBuilder
    private func courseFilterChip(title: String, courseId: Int?) -> some View {
        let isSelected = selectedCourseFilter == courseId
        Button {
            selectedCourseFilter = courseId
            caddy.selectedStatsCourseId = courseId
            Task {
                await caddy.refreshStats(courseId: courseId)
            }
        } label: {
            Text(title)
                .font(.caption.weight(.black))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(isSelected ? Color(red: 0.08, green: 0.50, blue: 0.24) : Color.wtCard)
                .foregroundStyle(isSelected ? .white : .primary)
                .overlay(
                    Capsule()
                        .stroke(isSelected ? Color.clear : Color.primary.opacity(0.12), lineWidth: 1)
                )
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func heroScoreboardCard(_ s: StatsOverviewDTO) -> some View {
        VStack(spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(selectedCourseFilter == nil ? "RENDIMIENTO GLOBAL" : "ESTADÍSTICAS DEL CAMPO")
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(.white.opacity(0.72))
                    Text(activeScopeTitle)
                        .font(.headline.weight(.black))
                        .lineLimit(1)
                }
                Spacer()
                Text("\(s.total_rounds ?? 0) rondas · \(s.total_holes ?? 0) hoyos")
                    .font(.caption2.weight(.black))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.14))
                    .clipShape(Capsule())
            }

            HStack(spacing: 8) {
                VStack(spacing: 3) {
                    Text("STABLEFORD / 18H")
                        .font(.system(size: 9, weight: .heavy))
                        .foregroundStyle(.green.opacity(0.95))
                    Text(s.stableford_avg_18 != nil ? String(format: "%.1f", s.stableford_avg_18!) : "—")
                        .font(.system(size: 26, weight: .black, design: .rounded).monospacedDigit())
                        .foregroundStyle(.green)
                    Text("pts medios")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.72))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Color.green.opacity(0.16))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.green.opacity(0.4), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 14))

                VStack(spacing: 3) {
                    Text("GIR EN GREEN")
                        .font(.system(size: 9, weight: .heavy))
                        .foregroundStyle(.cyan.opacity(0.95))
                    Text(formatPct(s.gir_pct))
                        .font(.system(size: 26, weight: .black, design: .rounded).monospacedDigit())
                        .foregroundStyle(.cyan)
                    Text("\(s.gir_count ?? 0) / \(s.total_holes ?? 0) hoyos")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.72))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Color.cyan.opacity(0.14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.cyan.opacity(0.38), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 14))

                VStack(spacing: 3) {
                    Text("PENALIZ. / RONDA")
                        .font(.system(size: 9, weight: .heavy))
                        .foregroundStyle(.orange.opacity(0.95))
                    Text(formatAvg(s.penalties_per_round))
                        .font(.system(size: 26, weight: .black, design: .rounded).monospacedDigit())
                        .foregroundStyle(.orange)
                    Text("\(s.penalties_total ?? 0) totales")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.72))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Color.orange.opacity(0.15))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.orange.opacity(0.38), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 14))
            }

            HStack(spacing: 8) {
                miniDarkBadge(title: "Bruto vs Par", value: formatVsPar(s.scratch_vs_par), color: .white)
                miniDarkBadge(title: "Neto vs Par", value: formatVsPar(s.net_vs_par), color: .green)
                miniDarkBadge(title: "Recuperación", value: formatPct(s.up_down_pct), color: .cyan)
            }
        }
        .padding(14)
        .background(Color(red: 0.06, green: 0.09, blue: 0.16))
        .foregroundStyle(.white)
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    private func miniDarkBadge(title: String, value: String, color: Color) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(0.7))
            Text(value)
                .font(.subheadline.weight(.black).monospacedDigit())
                .foregroundStyle(color)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 7)
        .background(Color.white.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func teeAccuracyCard(_ s: StatsOverviewDTO) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("SALIDAS A CALLE (PAR 4 Y 5)", systemImage: "arrow.up.forward.circle.fill")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(s.fairway_hits ?? 0)/\(s.fairway_attempts ?? 0) calles")
                    .font(.caption.weight(.black))
                    .foregroundStyle(.green)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Total salidas (cualquier palo)")
                        .font(.subheadline.weight(.bold))
                    Spacer()
                    Text(formatPct(s.fairway_pct))
                        .font(.title3.weight(.black).monospacedDigit())
                        .foregroundStyle(.green)
                }

                GeometryReader { geo in
                    let pct = min(1.0, max(0.0, (s.fairway_pct ?? 0.0) / 100.0))
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.wtCardElevated)
                            .frame(height: 10)
                        Capsule()
                            .fill(Color(red: 0.08, green: 0.50, blue: 0.24))
                            .frame(width: geo.size.width * pct, height: 10)
                    }
                }
                .frame(height: 10)
            }

            if let clubRows = s.fairway_by_club, !clubRows.isEmpty {
                Divider()

                Text("Desglose por palo de salida")
                    .font(.caption2.weight(.heavy))
                    .foregroundStyle(.secondary)

                ForEach(clubRows) { row in
                    VStack(spacing: 4) {
                        HStack {
                            Text(row.club)
                                .font(.caption.weight(.black))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(row.club == "Dr" ? Color.orange.opacity(0.18) : Color.wtCardElevated)
                                .foregroundStyle(row.club == "Dr" ? .orange : .primary)
                                .clipShape(Capsule())

                            Text("\(row.hits) de \(row.attempts) salidas")
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            Spacer()

                            Text(formatPct(row.fir_pct))
                                .font(.subheadline.weight(.black).monospacedDigit())
                                .foregroundStyle((row.fir_pct ?? 0) >= 50 ? .green : .orange)
                        }

                        GeometryReader { geo in
                            let pct = min(1.0, max(0.0, (row.fir_pct ?? 0.0) / 100.0))
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(Color.wtCardElevated)
                                    .frame(height: 6)
                                Capsule()
                                    .fill((row.fir_pct ?? 0) >= 50 ? Color.green : Color.orange)
                                    .frame(width: geo.size.width * pct, height: 6)
                            }
                        }
                        .frame(height: 6)
                    }
                }
            }
        }
        .padding(14)
        .background(Color.wtCard)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.04), radius: 5, y: 2)
    }

    private func shortGameAndParCard(_ s: StatsOverviewDTO) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("PUTTS Y APPROACHES POR HOYO Y PAR", systemImage: "scope")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(.secondary)
                Spacer()
            }

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Image(systemName: "flag.fill")
                            .foregroundStyle(.purple)
                        Text("Putts / hoyo")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                    }
                    Text(formatAvg(s.avg_putts_per_hole))
                        .font(.title2.weight(.black).monospacedDigit())
                    Text("\(s.putts_total ?? 0) putts en \(s.total_holes ?? 0) hoyos")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Color.purple.opacity(0.09))
                .clipShape(RoundedRectangle(cornerRadius: 14))

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Image(systemName: "scope")
                            .foregroundStyle(.blue)
                        Text("Approaches / hoyo")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                    }
                    Text(formatAvg(s.avg_approaches_per_hole))
                        .font(.title2.weight(.black).monospacedDigit())
                    Text("\(s.approaches_total ?? 0) app en \(s.total_holes ?? 0) hoyos")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Color.blue.opacity(0.09))
                .clipShape(RoundedRectangle(cornerRadius: 14))
            }

            if let parRows = s.by_par, !parRows.isEmpty {
                Divider()

                HStack(spacing: 6) {
                    Text("TIPO")
                        .frame(width: 58, alignment: .leading)
                    Text("HOYOS")
                        .frame(width: 44, alignment: .center)
                    Text("MEDIA")
                        .frame(maxWidth: .infinity, alignment: .center)
                    Text("APP/H")
                        .frame(maxWidth: .infinity, alignment: .center)
                    Text("PUTT/H")
                        .frame(maxWidth: .infinity, alignment: .center)
                    Text("GIR")
                        .frame(width: 46, alignment: .trailing)
                }
                .font(.system(size: 10, weight: .heavy))
                .foregroundStyle(.secondary)

                ForEach(parRows) { row in
                    HStack(spacing: 6) {
                        Text("Par \(row.par)")
                            .font(.caption.weight(.black))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.primary)
                            .foregroundStyle(Color.wtCard)
                            .clipShape(Capsule())
                            .frame(width: 58, alignment: .leading)

                        Text("\(row.holes_count)")
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 44, alignment: .center)

                        Text(row.avg_score != nil ? String(format: "%.2f", row.avg_score!) : "—")
                            .font(.caption.weight(.black).monospacedDigit())
                            .frame(maxWidth: .infinity, alignment: .center)

                        Text(formatAvg(row.approaches_avg))
                            .font(.caption.weight(.black).monospacedDigit())
                            .foregroundStyle(.blue)
                            .frame(maxWidth: .infinity, alignment: .center)

                        Text(formatAvg(row.putts_avg))
                            .font(.caption.weight(.black).monospacedDigit())
                            .foregroundStyle(.purple)
                            .frame(maxWidth: .infinity, alignment: .center)

                        Text(formatPct(row.gir_pct))
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(.green)
                            .frame(width: 46, alignment: .trailing)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .padding(14)
        .background(Color.wtCard)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.04), radius: 5, y: 2)
    }

    private func scoreDistributionCard(scratch: ScoreDistributionDTO, net: ScoreDistributionDTO) -> some View {
        let items: [(String, Int, Int, Color)] = [
            ("Birdie o mejor", (scratch.eagle_or_better ?? 0) + (scratch.birdie ?? 0), (net.eagle_or_better ?? 0) + (net.birdie ?? 0), .green),
            ("Par", scratch.par ?? 0, net.par ?? 0, .blue),
            ("Bogey", scratch.bogey ?? 0, net.bogey ?? 0, .orange),
            ("Doble Bogey+", (scratch.double_bogey ?? 0) + (scratch.triple_plus ?? 0), (net.double_bogey ?? 0) + (net.triple_plus ?? 0), .red)
        ]

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("DISTRIBUCIÓN DE RESULTADOS", systemImage: "chart.bar.xaxis")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("Bruto · Neto HCP")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 8) {
                ForEach(items, id: \.0) { label, br, nt, col in
                    VStack(spacing: 4) {
                        Text(label)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text("\(br)")
                                .font(.headline.weight(.black).monospacedDigit())
                                .foregroundStyle(col)
                            Text("/ \(nt)")
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 4)
                    .background(col.opacity(0.10))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
        }
        .padding(14)
        .background(Color.wtCard)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.04), radius: 5, y: 2)
    }

    private func coursesComparisonCard(_ coursesStats: [CourseStatSummaryDTO]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("RENDIMIENTO POR CAMPO", systemImage: "map.fill")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("Toca para filtrar")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            ForEach(coursesStats) { c in
                courseComparisonRow(c)
            }
        }
        .padding(14)
        .background(Color.wtCard)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.04), radius: 5, y: 2)
    }

    private func courseComparisonRow(_ c: CourseStatSummaryDTO) -> some View {
        let mediaText = c.avg_strokes_round != nil ? String(format: "%.1f", c.avg_strokes_round!) : "—"
        let mejorText = c.best_strokes_round != nil ? "\(c.best_strokes_round!)" : "—"
        let roundsSuffix = c.rounds_count == 1 ? "" : "s"

        return Button {
            if let cid = c.course_id {
                selectedCourseFilter = cid
                caddy.selectedStatsCourseId = cid
                Task {
                    await caddy.refreshStats(courseId: cid)
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(c.course_name)
                            .font(.subheadline.weight(.black))
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.leading)
                        Text("\(c.rounds_count) ronda\(roundsSuffix) · \(c.holes_count) hoyos")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let avgStb = c.avg_stableford_round {
                        Text(String(format: "%.1f pts", avgStb))
                            .font(.caption.weight(.black).monospacedDigit())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.green.opacity(0.16))
                            .foregroundStyle(.green)
                            .clipShape(Capsule())
                    }
                }

                HStack(spacing: 8) {
                    courseMetricPill(label: "Media", value: mediaText)
                    courseMetricPill(label: "Mejor", value: mejorText)
                    courseMetricPill(label: "Calles", value: formatPct(c.fir_pct))
                    courseMetricPill(label: "Putts/H", value: formatAvg(c.putts_avg))
                    courseMetricPill(label: "Pen/R", value: formatAvg(c.penalties_per_round))
                }
            }
            .padding(10)
            .background(Color.wtCardElevated)
            .clipShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }

    private func courseMetricPill(label: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.caption.weight(.black).monospacedDigit())
                .foregroundStyle(.primary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 5)
        .background(Color.wtCard)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func clubsDistancesCard(_ clubs: [ClubStatDTO]) -> some View {
        let maxClubAvg = clubs.map(\.avg_distance_m).max() ?? 250.0

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("DISTANCIAS MEDIAS POR PALO", systemImage: "figure.golf")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("Solo golpes buenos")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if clubs.isEmpty {
                Text("Aún no hay golpes buenos con distancia registrada en este filtro.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(clubs) { c in
                    VStack(spacing: 4) {
                        HStack(spacing: 8) {
                            Text(c.club)
                                .font(.subheadline.weight(.black))
                                .frame(width: 44, alignment: .leading)

                            Text("\(c.count) golpes")
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            Spacer()

                            if let maxD = c.max_distance_m, maxD > 0 {
                                Text("Máx \(Int(maxD.rounded())) m")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }

                            Text("\(Int(c.avg_distance_m.rounded())) m")
                                .font(.subheadline.weight(.black).monospacedDigit())
                                .foregroundStyle(.green)
                                .frame(width: 58, alignment: .trailing)
                        }

                        GeometryReader { geo in
                            let ratio = maxClubAvg > 0 ? min(1.0, max(0.08, c.avg_distance_m / maxClubAvg)) : 0.1
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(Color.wtCardElevated)
                                    .frame(height: 6)
                                Capsule()
                                    .fill(Color(red: 0.08, green: 0.50, blue: 0.24))
                                    .frame(width: geo.size.width * ratio, height: 6)
                            }
                        }
                        .frame(height: 6)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .padding(14)
        .background(Color.wtCard)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.04), radius: 5, y: 2)
    }
}

// MARK: - Pestaña 3: Rondas (En curso + Historial de Rondas Terminadas)

struct RoundsTabView: View {
    @EnvironmentObject var caddy: GolfCaddyManager
    @Binding var selectedTab: Int
    @State private var showNewRoundSheet = false

    @State private var roundToContinue: RoundSummaryDTO?
    @State private var roundToFinish: RoundSummaryDTO?
    @State private var roundToDelete: RoundSummaryDTO?

    private var activeRounds: [RoundSummaryDTO] {
        caddy.rounds.filter { $0.isActive }
    }

    private var finishedRounds: [RoundSummaryDTO] {
        caddy.rounds.filter { !$0.isActive }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                AppTopBrandHeader(
                    screenTitle: "Mis Rondas",
                    trailingAction: { showNewRoundSheet = true },
                    trailingIcon: "plus",
                    trailingLabel: "Nueva"
                )

                Group {
                    if caddy.rounds.isEmpty {
                        ContentUnavailableView {
                            Label("Sin rondas registradas", systemImage: "figure.golf")
                        } description: {
                            Text("Crea tu primera ronda para empezar a registrar golpes y distancias en el campo.")
                        } actions: {
                            Button {
                                showNewRoundSheet = true
                            } label: {
                                Label("Nueva Ronda", systemImage: "plus")
                                    .font(.headline.weight(.bold))
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(Color.wtGreen)
                        }
                    } else {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 14) {
                        if !activeRounds.isEmpty {
                                    Text("RONDA EN CURSO (\(activeRounds.count))")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(.gray)
                                        .padding(.horizontal, 4)

                                    ForEach(activeRounds) { r in
                                        walkTrackerRoundCard(r: r, isActive: true)
                                    }
                                }

                                Text("RONDAS GUARDADAS (\(finishedRounds.count))")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.gray)
                                    .padding(.horizontal, 4)
                                    .padding(.top, activeRounds.isEmpty ? 0 : 4)

                                if finishedRounds.isEmpty {
                                    Text("Todavía no has finalizado ninguna ronda.")
                                        .font(.caption)
                                        .foregroundStyle(.gray)
                                        .padding(16)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(Color.wtCard)
                                        .clipShape(RoundedRectangle(cornerRadius: 18))
                                } else {
                                    ForEach(finishedRounds) { r in
                                        walkTrackerRoundCard(r: r, isActive: false)
                                    }
                                }
                            }
                            .padding()
                        }
                        .refreshable {
                        await caddy.refreshRounds()
                    }
                }
            }
            }
            .background(Color.wtBackground)
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showNewRoundSheet) {
                NewRoundSheetView {
                    selectedTab = 0
                }
            }
            .confirmationDialog(
                "¿Continuar esta ronda en el campo?",
                isPresented: Binding(
                    get: { roundToContinue != nil },
                    set: { if !$0 { roundToContinue = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("Continuar ronda") {
                    if let target = roundToContinue {
                        roundToContinue = nil
                        Task {
                            await caddy.loadRound(roundId: target.id)
                            selectedTab = 0
                        }
                    }
                }
                Button("Cancelar", role: .cancel) {
                    roundToContinue = nil
                }
            } message: {
                Text("Se abrirá la ronda de \(roundToContinue?.course_name ?? "este campo") en la pantalla principal.")
            }
            .confirmationDialog(
                "¿Finalizar esta ronda?",
                isPresented: Binding(
                    get: { roundToFinish != nil },
                    set: { if !$0 { roundToFinish = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("Finalizar y guardar ronda") {
                    if let target = roundToFinish {
                        roundToFinish = nil
                        Task {
                            if caddy.activeRound?.round.id == target.id {
                                await caddy.closeActiveRound()
                            } else {
                                _ = try? await APIClient.shared.closeRound(roundId: target.id)
                                await caddy.refreshRounds()
                                await caddy.refreshStats()
                            }
                        }
                    }
                }
                Button("Cancelar", role: .cancel) {
                    roundToFinish = nil
                }
            } message: {
                Text("La ronda de \(roundToFinish?.course_name ?? "este campo") pasará al historial de rondas terminadas.")
            }
            .confirmationDialog(
                "¿Eliminar esta ronda por completo?",
                isPresented: Binding(
                    get: { roundToDelete != nil },
                    set: { if !$0 { roundToDelete = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("Eliminar ronda", role: .destructive) {
                    if let target = roundToDelete {
                        roundToDelete = nil
                        Task {
                            await caddy.deleteRound(roundId: target.id)
                        }
                    }
                }
                Button("Cancelar", role: .cancel) {
                    roundToDelete = nil
                }
            } message: {
                Text("Se borrarán permanentemente todos los golpes y resultados de \(roundToDelete?.course_name ?? "esta ronda").")
            }
        }
    }

    @ViewBuilder
    private func walkTrackerRoundCard(r: RoundSummaryDTO, isActive: Bool) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Button {
                if isActive {
                    roundToContinue = r
                } else {
                    Task {
                        await caddy.loadRound(roundId: r.id)
                        selectedTab = 0
                    }
                }
            } label: {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.wtGreenTint)
                            .frame(width: 46, height: 46)
                        Image(systemName: "figure.golf")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(Color.wtGreen)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(r.course_name ?? "Campo de Golf")
                                .font(.headline.weight(.bold))
                                .foregroundStyle(.white)
                                .lineLimit(1)

                            if isActive {
                                Text("EN CURSO")
                                    .font(.system(size: 9, weight: .black))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.wtGreenTint)
                                    .foregroundStyle(Color.wtGreen)
                                    .clipShape(Capsule())
                            }
                        }

                        Text("\(String((r.played_at ?? "").prefix(16)).replacingOccurrences(of: "T", with: ", ")) · HCP \(r.playing_handicap ?? 0)")
                            .font(.caption)
                            .foregroundStyle(.gray)
                    }

                    Spacer()

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.gray)
                }
            }
            .buttonStyle(.plain)

            HStack(spacing: 18) {
                HStack(spacing: 6) {
                    Image(systemName: "figure.golf")
                        .font(.caption)
                        .foregroundStyle(.gray)
                    Text("\(r.total_strokes ?? 0)\ngolpes")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.85))
                }

                HStack(spacing: 6) {
                    Image(systemName: "star.fill")
                        .font(.caption)
                        .foregroundStyle(.gray)
                    Text("\(r.total_stableford ?? 0)\npts")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.85))
                }

                HStack(spacing: 6) {
                    Image(systemName: "flag.fill")
                        .font(.caption)
                        .foregroundStyle(.gray)
                    Text("\(r.holes_closed ?? 0)/18\nhoyos")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.85))
                }

                Spacer()
            }

            HStack(spacing: 10) {
                Button {
                    Task {
                        await caddy.loadRound(roundId: r.id)
                        selectedTab = 0
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "map")
                        Text("Ver tarjeta")
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(Color.wtCardElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)

                if isActive {
                    Button {
                        roundToFinish = r
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.seal.fill")
                            Text("Cerrar\nronda")
                                .multilineTextAlignment(.leading)
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.wtGreen)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(Color.wtGreenTint)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                } else {
                    Button {
                        Task {
                            await caddy.reopenRound(roundId: r.id)
                            selectedTab = 0
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.uturn.backward")
                            Text("Reabrir\nronda")
                                .multilineTextAlignment(.leading)
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.wtGreen)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(Color.wtGreenTint)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    roundToDelete = r
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "trash")
                        Text("Bo-\nrrar")
                            .multilineTextAlignment(.leading)
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.wtRed)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(Color.wtRedTint)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background(Color.wtCard)
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.wtBorder, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}

// MARK: - Pestaña 4: Ajustes Cloudflare Access y Siri

struct SettingsTabView: View {
    @EnvironmentObject var caddy: GolfCaddyManager

    @State private var serverURL: String = APIClient.shared.baseURLString
    @State private var clientId: String = APIClient.shared.cfClientId
    @State private var clientSecret: String = APIClient.shared.cfClientSecret
    @State private var feedback: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Versiones") {
                    LabeledContent("iOS instalada", value: caddy.iosAppVersion)
                    LabeledContent("PWA desplegada (servidor)", value: caddy.pwaVersion)
                    Button("Actualizar versiones") {
                        Task { await caddy.refreshServerStatus() }
                    }
                    Text(caddy.isServerOnline ? "Consultado al servidor configurado." : "Servidor sin verificar. No se presupone su versión.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("Servidor Golf Caddy (Docker + Tunnel)") {
                    TextField("https://golf.vicentemartinvega.com", text: $serverURL)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                }

                Section {
                    TextField("CF-Access-Client-Id", text: $clientId)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    SecureField("CF-Access-Client-Secret", text: $clientSecret)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)

                    Button("Guardar Token y Probar Conexión") {
                        APIClient.shared.saveCredentials(
                            baseURL: serverURL,
                            clientId: clientId,
                            clientSecret: clientSecret
                        )
                        Task {
                            do {
                                let health = try await APIClient.shared.checkHealth()
                                caddy.isServerOnline = health.ok
                                caddy.pwaVersion = health.ok ? (health.version ?? "No informada") : "Sin verificar"
                                feedback = health.ok ? "✅ Conectado a Golf Caddy (PWA \(caddy.pwaVersion))" : "⚠️ Respuesta inesperada"
                                await caddy.flushOfflineQueue()
                                await caddy.refreshCourses()
                                await caddy.refreshRounds()
                            } catch {
                                caddy.isServerOnline = false
                                caddy.pwaVersion = "Sin verificar"
                                feedback = "❌ \(error.localizedDescription)"
                            }
                        }
                    }
                    .fontWeight(.bold)

                    if let fb = feedback {
                        Text(fb).font(.caption)
                    }
                } header: {
                    Text("Cloudflare Service Token")
                } footer: {
                    Text("Crea un Service Token en Cloudflare Zero Trust → Access → Service Auth y asígnalo a golf.vicentemartinvega.com para que Siri y el GPS nunca se bloqueen por caducidad de sesión.")
                }

                Section("Comandos de voz con Siri") {
                    Button("Activar permiso GPS «Siempre»") {
                        caddy.requestLocationPermissions()
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("• «Oye Siri, inicia medición en GolfCaddy»")
                        Text("• «Oye Siri, para medición en GolfCaddy»")
                        Text("• «Oye Siri, añade golpe en GolfCaddy» (palo, calle/fuera)")
                        Text("• «Oye Siri, cierra hoyo en GolfCaddy»")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .task { await caddy.refreshServerStatus() }
            .scrollContentBackground(.hidden)
            .background(Color.wtBackground)
        }
    }
}
