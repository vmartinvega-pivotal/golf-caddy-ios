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

    @State private var closeHoleStrokes: Int = 4
    @State private var closeHolePutts: Int = 2
    @State private var closeHoleApproaches: Int = 2
    @State private var closeHoleFairway: Bool = true
    @State private var closeHoleGir: Bool = false
    @State private var closeHolePenalties: Int = 0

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
                ToolbarItem(placement: .topBarTrailing) {
                    if caddy.pendingQueueCount > 0 {
                        Button("Cola (\(caddy.pendingQueueCount))") {
                            Task { await caddy.flushOfflineQueue() }
                        }
                        .font(.caption.bold())
                        .tint(.orange)
                    } else {
                        Label("Online", systemImage: "checkmark.circle.fill")
                            .font(.caption.bold())
                            .foregroundStyle(.green)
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
                    strokes: $closeHoleStrokes,
                    putts: $closeHolePutts,
                    approaches: $closeHoleApproaches,
                    fairwayHit: $closeHoleFairway,
                    gir: $closeHoleGir,
                    penalties: $closeHolePenalties
                ) {
                    Task {
                        _ = await caddy.closeHole(
                            strokes: closeHoleStrokes,
                            putts: closeHolePutts,
                            approaches: closeHoleApproaches,
                            inFairway: closeHoleFairway,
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
                VStack(alignment: .trailing, spacing: 6) {
                    HStack(spacing: 6) {
                        Text("Par \(meta.par)")
                            .font(.caption.weight(.black))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.primary)
                            .foregroundStyle(Color(.systemBackground))
                            .clipShape(Capsule())

                        Text("\(meta.distance_m) m")
                            .font(.caption.weight(.black))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.green.opacity(0.18))
                            .foregroundStyle(.green)
                            .clipShape(Capsule())
                    }

                    HStack(spacing: 8) {
                        Text("HCP: \(meta.stroke_index)")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)

                        Text(extra >= 0 ? "+\(extra)" : "\(extra)")
                            .font(.subheadline.weight(.black))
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

    private var roundBannerCard: some View {
        let holeStrokes = strokesForHole(caddy.currentHoleNumber)
        let totalUpToHere = cumulativeStrokesUpToCurrentHole

        return VStack(spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                Text(caddy.activeRound?.round.course_name ?? "Ronda")
                    .font(.subheadline.weight(.black))
                    .lineLimit(2)

                Spacer()

                HStack(spacing: 12) {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text("HOYO \(caddy.currentHoleNumber)")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white.opacity(0.75))
                        Text("\(holeStrokes)")
                            .font(.headline.weight(.black).monospacedDigit())
                            .foregroundStyle(.orange)
                    }

                    Divider()
                        .frame(height: 24)
                        .background(Color.white.opacity(0.25))

                    VStack(alignment: .trailing, spacing: 1) {
                        Text("TOTAL H\(caddy.currentHoleNumber)")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white.opacity(0.75))
                        Text("\(totalUpToHere)")
                            .font(.headline.weight(.black).monospacedDigit())
                            .foregroundStyle(.orange)
                    }
                }
            }

            if isReadOnlyRound {
                Button {
                    caddy.exitRoundView()
                    selectedTab = 2
                } label: {
                    Label("Salir de la ronda", systemImage: "rectangle.portrait.and.arrow.right")
                        .font(.caption.weight(.black))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.16))
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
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
                        .foregroundStyle(.secondary)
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

        if let existing = currentHoleScore {
            // Si el hoyo ya había sido cerrado anteriormente, recuperar todos los valores guardados
            closeHoleStrokes = max(1, existing.strokes)
            let savedPutts = existing.putts ?? holeShots.filter { $0.club == GolfClub.putt.rawValue }.count
            closeHolePutts = max(0, savedPutts)
            let savedPens = existing.penalty_strokes ?? holeShots.reduce(0) { $0 + ($1.penalty_strokes ?? 0) }
            closeHolePenalties = max(0, savedPens)
            if let savedApp = existing.approaches {
                closeHoleApproaches = max(0, savedApp)
            } else {
                closeHoleApproaches = max(0, closeHoleStrokes - closeHolePutts - closeHolePenalties)
            }
            let drShot = holeShots.first { $0.club == GolfClub.dr.rawValue }
            closeHoleFairway = existing.fairway_hit ?? drShot?.fairway_hit ?? caddy.fairwayHit
            if let savedGir = existing.gir {
                closeHoleGir = savedGir
            } else {
                let strokesToGreen = max(1, closeHoleStrokes - closeHolePutts)
                closeHoleGir = strokesToGreen <= max(1, par - 2)
            }
        } else {
            let puttsCount = holeShots.filter { $0.club == GolfClub.putt.rawValue }.count
            let penCount = holeShots.reduce(0) { $0 + ($1.penalty_strokes ?? 0) }
            let strokesVal = max(1, holeShots.count > 0 ? holeShots.count + penCount : par)
            let drShot = holeShots.first { $0.club == GolfClub.dr.rawValue }

            closeHoleStrokes = strokesVal
            closeHolePutts = puttsCount
            closeHolePenalties = penCount
            closeHoleApproaches = max(0, strokesVal - puttsCount - penCount)
            closeHoleFairway = drShot?.fairway_hit ?? caddy.fairwayHit
            let strokesToGreen = max(1, strokesVal - puttsCount)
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
                            Text("Approaches / Golpes a green")
                            Spacer()
                            let appVal = hs.approaches ?? max(0, hs.strokes - (hs.putts ?? 0) - (hs.penalty_strokes ?? 0))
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
                                Text("Salida Driver")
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

// MARK: - Modal Cerrar Hoyo

struct CloseHoleSheetView: View {
    @Environment(\.dismiss) private var dismiss
    let holeNumber: Int
    let par: Int
    @Binding var strokes: Int
    @Binding var putts: Int
    @Binding var approaches: Int
    @Binding var fairwayHit: Bool
    @Binding var gir: Bool
    @Binding var penalties: Int
    let onConfirm: () -> Void

    private func recalculateAutoGir() {
        let strokesToGreen = max(1, strokes - putts)
        gir = strokesToGreen <= max(1, par - 2)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Resultado Hoyo \(holeNumber) (Par \(par))") {
                    Stepper("Golpes totales: \(strokes)", value: $strokes, in: 1...15)
                        .onChange(of: strokes) { _, _ in
                            recalculateAutoGir()
                        }
                    Stepper("Putts: \(putts)", value: $putts, in: 0...8)
                        .onChange(of: putts) { _, _ in
                            recalculateAutoGir()
                        }
                    Stepper("Approaches: \(approaches)", value: $approaches, in: 0...10)
                    Stepper("Penalizaciones: \(penalties)", value: $penalties, in: 0...6)
                    if par >= 4 {
                        Toggle("Salida en calle (Driver)", isOn: $fairwayHit)
                    }
                    Toggle("Green en Regulación (GIR)", isOn: $gir)
                }
                Button("Guardar Hoyo \(holeNumber) y Siguiente") {
                    onConfirm()
                }
                .fontWeight(.black)
            }
            .navigationTitle("Cerrar Hoyo \(holeNumber)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") {
                        dismiss()
                    }
                }
            }
        }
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
                            Text("% Calles (Driver)")
                            Spacer()
                            Text(String(format: "%.1f%%", s.fairway_pct ?? 0)).bold()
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
                                            Task {
                                                await caddy.loadRound(roundId: r.id)
                                                selectedTab = 0
                                            }
                                        } label: {
                                            VStack(alignment: .leading, spacing: 4) {
                                                HStack {
                                                    Text(r.course_name ?? "Campo")
                                                        .font(.headline.weight(.bold))
                                                    Spacer()
                                                    Text("EN CURSO")
                                                        .font(.caption2.weight(.black))
                                                        .padding(.horizontal, 8)
                                                        .padding(.vertical, 3)
                                                        .background(Color.green.opacity(0.18))
                                                        .foregroundStyle(.green)
                                                        .clipShape(Capsule())
                                                }
                                                Text("\(String((r.played_at ?? "").prefix(10))) · HCP Juego: \(r.playing_handicap ?? 0) · Hoyos cerrados: \(r.holes_closed ?? 0)/18")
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
                                                Text("Continuar")
                                                    .font(.caption.weight(.bold))
                                                    .frame(maxWidth: .infinity)
                                                    .padding(.vertical, 6)
                                                    .background(Color.green.opacity(0.15))
                                                    .foregroundStyle(.green)
                                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                            }
                                            .buttonStyle(.plain)

                                            Button {
                                                Task {
                                                    if caddy.activeRound?.round.id == r.id {
                                                        await caddy.closeActiveRound()
                                                    } else {
                                                        _ = try? await APIClient.shared.closeRound(roundId: r.id)
                                                        await caddy.refreshRounds()
                                                        await caddy.refreshStats()
                                                    }
                                                }
                                            } label: {
                                                Text("Finalizar")
                                                    .font(.caption.weight(.bold))
                                                    .frame(maxWidth: .infinity)
                                                    .padding(.vertical, 6)
                                                    .background(Color.orange.opacity(0.15))
                                                    .foregroundStyle(.orange)
                                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                            }
                                            .buttonStyle(.plain)

                                            Button(role: .destructive) {
                                                Task {
                                                    await caddy.deleteRound(roundId: r.id)
                                                }
                                            } label: {
                                                Text("Eliminar")
                                                    .font(.caption.weight(.bold))
                                                    .frame(maxWidth: .infinity)
                                                    .padding(.vertical, 6)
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
                                    Button {
                                        Task {
                                            await caddy.loadRound(roundId: r.id)
                                            selectedTab = 0
                                        }
                                    } label: {
                                        VStack(alignment: .leading, spacing: 4) {
                                            HStack {
                                                Text(r.course_name ?? "Campo")
                                                    .font(.headline.weight(.bold))
                                                Spacer()
                                                if let stb = r.total_stableford {
                                                    Text("\(stb) pts")
                                                        .font(.subheadline.weight(.black))
                                                        .foregroundStyle(.green)
                                                }
                                            }
                                            Text("\(String((r.played_at ?? "").prefix(10))) · HCP Juego: \(r.playing_handicap ?? 0) · Golpes: \(r.total_strokes ?? 0) · Hoyos: \(r.holes_closed ?? 0)/18")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                        Button(role: .destructive) {
                                            Task { await caddy.deleteRound(roundId: r.id) }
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
