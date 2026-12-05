import SwiftUI

struct ContentView: View {
    @EnvironmentObject var caddy: GolfCaddyManager
    @State private var selectedTab: Int = 0
    @State private var showCloudflareLogin = false

    var body: some View {
        TabView(selection: $selectedTab) {
            FieldTabView(selectedTab: $selectedTab, showCloudflareLogin: $showCloudflareLogin)
                .tabItem {
                    Label("En el Campo", systemImage: "flag.fill")
                }
                .tag(0)

            StatsTabView()
                .tabItem {
                    Label("Estadísticas", systemImage: "chart.bar.fill")
                }
                .tag(1)

            RoundsTabView(selectedTab: $selectedTab)
                .tabItem {
                    Label("Rondas", systemImage: "list.bullet.clipboard.fill")
                }
                .tag(2)

            SettingsTabView()
                .tabItem {
                    Label("Ajustes", systemImage: "key.fill")
                }
                .tag(3)
        }
        .tint(Color(red: 0.08, green: 0.50, blue: 0.24))
        .sheet(isPresented: $showCloudflareLogin) {
            CloudflareLoginSheet {
                Task {
                    await caddy.flushOfflineQueue()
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

                    if caddy.activeRound == nil {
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
            .navigationTitle("Golf Caddy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if caddy.pendingQueueCount > 0 {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Cola (\(caddy.pendingQueueCount))") {
                            Task { await caddy.flushOfflineQueue() }
                        }
                        .font(.caption.bold())
                        .tint(.orange)
                    }
                }
            }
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
                        .background(Color(.secondarySystemBackground))
                        .foregroundStyle(.primary)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
            }
        }
        .padding(20)
        .background(Color(.systemBackground))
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
                    .background(Color(.secondarySystemBackground))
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
                            .foregroundStyle(Color(.systemBackground))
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
                    .background(Color(.secondarySystemBackground))
                    .clipShape(Circle())
            }
            .disabled(caddy.currentHoleNumber >= 18)
        }
        .padding(12)
        .background(Color(.systemBackground))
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
                    .foregroundStyle(Color(.systemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }
        }
        .padding(12)
        .background(Color(.systemBackground))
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
                            .background(caddy.selectedClub == club ? Color.primary : Color(.secondarySystemBackground))
                            .foregroundStyle(caddy.selectedClub == club ? Color(.systemBackground) : .primary)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
        }
        .padding(12)
        .background(Color(.systemBackground))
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
                        .background(caddy.isGoodShot ? Color(red: 0.08, green: 0.50, blue: 0.24) : Color(.secondarySystemBackground))
                        .foregroundStyle(caddy.isGoodShot ? .white : .primary)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }

                Button {
                    caddy.isGoodShot = false
                } label: {
                    Text("✕ Malo (Solo suma)")
                        .font(.caption.weight(.black))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(!caddy.isGoodShot ? Color.red : Color(.secondarySystemBackground))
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
                        .background(caddy.fairwayHit ? Color.green.opacity(0.22) : Color(.secondarySystemBackground))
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
                        .background(!caddy.fairwayHit ? Color.orange.opacity(0.22) : Color(.secondarySystemBackground))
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
                .background(Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }
        .padding(12)
        .background(Color(.systemBackground))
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
                Button("-5") {
                    caddy.manualDistanceM = max(0, caddy.manualDistanceM - 5)
                }
                .font(.headline.weight(.black))
                .frame(width: 52, height: 48)
                .background(Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 12))

                Spacer()
                Text("\(caddy.manualDistanceM) m")
                    .font(.title.weight(.black).monospacedDigit())
                Spacer()

                Button("+5") {
                    caddy.manualDistanceM += 5
                }
                .font(.headline.weight(.black))
                .frame(width: 52, height: 48)
                .background(Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            if caddy.isMeasuringGPS {
                HStack(spacing: 8) {
                    Button {
                        _ = caddy.stopShotMeasurement()
                    } label: {
                        Label("2. Parar medición en bola", systemImage: "stop.circle.fill")
                            .font(.subheadline.weight(.black))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(Color.orange)
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }

                    Button("✕") {
                        caddy.cancelShotMeasurement()
                    }
                    .font(.headline.weight(.black))
                    .frame(width: 46, height: 46)
                    .background(Color(.secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
            } else {
                Button {
                    _ = caddy.startShotMeasurement()
                } label: {
                    Label("1. Iniciar medición salida GPS", systemImage: "location.fill")
                        .font(.subheadline.weight(.black))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(Color(.secondarySystemBackground))
                        .foregroundStyle(.primary)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
            }
        }
        .padding(12)
        .background(Color(.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    private var actionButtonsCard: some View {
        HStack(spacing: 10) {
            Button {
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

            Button {
                prepareCloseHoleModal()
                showCloseHoleSheet = true
            } label: {
                Label("CERRAR HOYO", systemImage: "flag.checkered")
                    .font(.subheadline.weight(.black))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Color.primary)
                    .foregroundStyle(Color(.systemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 16))
            }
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
                            Text("\(Int(d.rounded())) m")
                                .font(.subheadline.weight(.black))
                                .foregroundStyle(.green)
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
        .background(Color(.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }
}

private extension Color {
    static let amberBadge = Color.orange.opacity(0.16)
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
                    .background(Color(.systemBackground))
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
                                                .background(fairwayHit ? Color.green : Color(.secondarySystemBackground))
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
                                                .background(!fairwayHit ? Color.orange : Color(.secondarySystemBackground))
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
                                                    .background(teeClub == club.rawValue ? Color.primary : Color(.secondarySystemBackground))
                                                    .foregroundStyle(teeClub == club.rawValue ? Color(.systemBackground) : .primary)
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
                    .background(Color(.systemBackground))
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
            .background(Color(.systemGroupedBackground))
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
                        .background(Color(.secondarySystemBackground))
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

// MARK: - Pestaña 2: Estadísticas

struct StatsTabView: View {
    @EnvironmentObject var caddy: GolfCaddyManager

    var body: some View {
        NavigationStack {
            List {
                if let s = caddy.stats {
                    Section("Resumen General") {
                        HStack {
                            Text("Rondas jugadas")
                            Spacer()
                            Text("\(s.total_rounds ?? 0)").bold()
                        }
                        HStack {
                            Text("% Calles (Salidas)")
                            Spacer()
                            Text(String(format: "%.1f%%", s.fairway_pct ?? 0)).bold()
                        }
                        if let drPct = s.driver_fairway_pct {
                            HStack {
                                Text("% Calles con Driver (\(s.driver_holes_count ?? 0) hoyos)")
                                Spacer()
                                Text(String(format: "%.1f%%", drPct)).bold()
                            }
                        }
                        HStack {
                            Text("% GIR")
                            Spacer()
                            Text(String(format: "%.1f%%", s.gir_pct ?? 0)).bold()
                        }
                        HStack {
                            Text("Putts / hoyo")
                            Spacer()
                            Text(String(format: "%.2f", s.avg_putts_per_hole ?? 0)).bold()
                        }
                    }

                    Section("Distancias Medias por Palo") {
                        ForEach(s.clubs ?? []) { c in
                            HStack {
                                Text(c.club)
                                    .font(.headline.weight(.black))
                                    .frame(width: 48, alignment: .leading)
                                Text("\(c.count) golpes")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text("\(Int(c.avg_distance_m.rounded())) m")
                                    .font(.headline.weight(.black))
                                    .foregroundStyle(.green)
                            }
                        }
                    }
                } else {
                    ProgressView("Cargando estadísticas...")
                }
            }
            .navigationTitle("Estadísticas")
            .refreshable {
                await caddy.refreshStats()
            }
            .task {
                await caddy.refreshStats()
            }
        }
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
                    }
                } else {
                    List {
                        if !activeRounds.isEmpty {
                            Section("Ronda en Curso") {
                                ForEach(activeRounds) { r in
                                    VStack(alignment: .leading, spacing: 8) {
                                        Button {
                                            roundToContinue = r
                                        } label: {
                                            VStack(alignment: .leading, spacing: 4) {
                                                HStack(alignment: .top) {
                                                    Text(r.course_name ?? "Campo")
                                                        .font(.headline.weight(.bold))
                                                    Spacer()
                                                    VStack(alignment: .trailing, spacing: 3) {
                                                        Text("EN CURSO")
                                                            .font(.caption2.weight(.black))
                                                            .padding(.horizontal, 8)
                                                            .padding(.vertical, 3)
                                                            .background(Color.green.opacity(0.18))
                                                            .foregroundStyle(.green)
                                                            .clipShape(Capsule())
                                                        Text("\(r.total_strokes ?? 0) golpes · \(r.total_stableford ?? 0) pts")
                                                            .font(.caption.weight(.black).monospacedDigit())
                                                            .foregroundStyle(.orange)
                                                    }
                                                }
                                                Text("\(String((r.played_at ?? "").prefix(10))) · HCP Juego: \(r.playing_handicap ?? 0) · Hoyos cerrados: \(r.holes_closed ?? 0)/18")
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                        .buttonStyle(.plain)

                                        HStack(spacing: 10) {
                                            Button {
                                                roundToContinue = r
                                            } label: {
                                                Text("Continuar")
                                                    .font(.caption.weight(.bold))
                                                    .frame(maxWidth: .infinity)
                                                    .padding(.vertical, 7)
                                                    .background(Color.green.opacity(0.15))
                                                    .foregroundStyle(.green)
                                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                            }
                                            .buttonStyle(.plain)

                                            Button {
                                                roundToFinish = r
                                            } label: {
                                                Text("Finalizar")
                                                    .font(.caption.weight(.bold))
                                                    .frame(maxWidth: .infinity)
                                                    .padding(.vertical, 7)
                                                    .background(Color.orange.opacity(0.15))
                                                    .foregroundStyle(.orange)
                                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                            }
                                            .buttonStyle(.plain)

                                            Button(role: .destructive) {
                                                roundToDelete = r
                                            } label: {
                                                Text("Eliminar")
                                                    .font(.caption.weight(.bold))
                                                    .frame(maxWidth: .infinity)
                                                    .padding(.vertical, 7)
                                                    .background(Color.red.opacity(0.15))
                                                    .foregroundStyle(.red)
                                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                    .padding(.vertical, 4)
                                }
                            }
                        }

                        Section("Rondas Terminadas (\(finishedRounds.count))") {
                            if finishedRounds.isEmpty {
                                Text("Todavía no has finalizado ninguna ronda.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            } else {
                                ForEach(finishedRounds) { r in
                                    VStack(alignment: .leading, spacing: 8) {
                                        Button {
                                            Task {
                                                await caddy.loadRound(roundId: r.id)
                                                selectedTab = 0
                                            }
                                        } label: {
                                            VStack(alignment: .leading, spacing: 5) {
                                                HStack(alignment: .top, spacing: 8) {
                                                    Text(r.course_name ?? "Campo")
                                                        .font(.headline.weight(.bold))
                                                        .foregroundStyle(.primary)
                                                    Spacer()
                                                    HStack(spacing: 6) {
                                                        Text("\(r.total_strokes ?? 0) golpes")
                                                            .font(.caption.weight(.black).monospacedDigit())
                                                            .padding(.horizontal, 8)
                                                            .padding(.vertical, 3)
                                                            .background(Color.orange.opacity(0.16))
                                                            .foregroundStyle(.orange)
                                                            .clipShape(Capsule())

                                                        if let stb = r.total_stableford {
                                                            Text("\(stb) pts")
                                                                .font(.caption.weight(.black).monospacedDigit())
                                                                .padding(.horizontal, 8)
                                                                .padding(.vertical, 3)
                                                                .background(Color.green.opacity(0.16))
                                                                .foregroundStyle(.green)
                                                                .clipShape(Capsule())
                                                        }
                                                    }
                                                }
                                                Text("\(String((r.played_at ?? "").prefix(10))) · HCP Juego: \(r.playing_handicap ?? 0) · Hoyos: \(r.holes_closed ?? 0)/18")
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                        .buttonStyle(.plain)

                                        HStack(spacing: 10) {
                                            Button {
                                                Task {
                                                    await caddy.loadRound(roundId: r.id)
                                                    selectedTab = 0
                                                }
                                            } label: {
                                                Label("Ver tarjeta", systemImage: "eye.fill")
                                                    .font(.caption.weight(.bold))
                                                    .frame(maxWidth: .infinity)
                                                    .padding(.vertical, 7)
                                                    .background(Color(.secondarySystemBackground))
                                                    .foregroundStyle(.primary)
                                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                            }
                                            .buttonStyle(.plain)

                                            Button(role: .destructive) {
                                                roundToDelete = r
                                            } label: {
                                                Label("Eliminar", systemImage: "trash.fill")
                                                    .font(.caption.weight(.bold))
                                                    .frame(maxWidth: .infinity)
                                                    .padding(.vertical, 7)
                                                    .background(Color.red.opacity(0.15))
                                                    .foregroundStyle(.red)
                                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                    .padding(.vertical, 4)
                                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                        Button(role: .destructive) {
                                            roundToDelete = r
                                        } label: {
                                            Label("Eliminar", systemImage: "trash")
                                        }
                                        Button {
                                            Task {
                                                await caddy.reopenRound(roundId: r.id)
                                                selectedTab = 0
                                            }
                                        } label: {
                                            Label("Reabrir", systemImage: "arrow.uturn.backward")
                                        }
                                        .tint(.orange)
                                    }
                                }
                            }
                        }
                    }
                    .refreshable {
                        await caddy.refreshRounds()
                    }
                }
            }
            .navigationTitle("Rondas")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showNewRoundSheet = true
                    } label: {
                        Label("Nueva Ronda", systemImage: "plus")
                            .font(.subheadline.weight(.bold))
                    }
                }
            }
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
                                let ok = try await APIClient.shared.checkHealth()
                                feedback = ok ? "✅ Conectado a Golf Caddy" : "⚠️ Respuesta inesperada"
                                await caddy.flushOfflineQueue()
                                await caddy.refreshCourses()
                                await caddy.refreshRounds()
                            } catch {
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
            .navigationTitle("Ajustes")
        }
    }
}
