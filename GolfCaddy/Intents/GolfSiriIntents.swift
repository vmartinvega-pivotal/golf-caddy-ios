import AppIntents
import Foundation

// 1. Iniciar medición GPS desde la salida del golpe
struct StartGolfMeasurementIntent: AppIntent {
    static var title: LocalizedStringResource = "Iniciar medición de golpe en GolfCaddy"
    static var description = IntentDescription("Fija el punto GPS y la altitud de salida de la bola.")

    static var openAppWhenRun: Bool { false }
    static var authenticationPolicy: IntentAuthenticationPolicy { .alwaysAllowed }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let msg = await GolfCaddyManager.shared.startShotMeasurementAsync()
        return .result(dialog: "\(msg)")
    }
}

// 2. Parar medición GPS al llegar a la bola (con espera activa de señal GNSS y cálculo de desnivel)
struct StopGolfMeasurementIntent: AppIntent {
    static var title: LocalizedStringResource = "Parar medición de golpe en GolfCaddy"
    static var description = IntentDescription("Detiene la medición GPS en la bola y calcula los metros, el desnivel y la distancia equivalente en llano.")

    static var openAppWhenRun: Bool { false }
    static var authenticationPolicy: IntentAuthenticationPolicy { .alwaysAllowed }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let resultMsg = await GolfCaddyManager.shared.stopShotMeasurementAsync()
        return .result(dialog: "\(resultMsg)")
    }
}

// 3. Añadir golpe (con palo, calle/fuera, distancia opcional y parada automática de GPS)
struct AddGolfShotIntent: AppIntent {
    static var title: LocalizedStringResource = "Añadir golpe en GolfCaddy"
    static var description = IntentDescription("Registra un golpe con el palo indicado, si fue a calle o fuera, y detiene la medición GPS si estaba activa.")

    @Parameter(title: "Palo (ej. Hierro 7, Driver, 52, Putter)")
    var clubText: String?

    @Parameter(title: "¿En calle? (true = Calle, false = Fuera)")
    var inFairway: Bool?

    @Parameter(title: "Metros (opcional, si no se indica usa el GPS)")
    var meters: Int?

    @Parameter(title: "¿Buen golpe?", default: true)
    var goodShot: Bool

    @Parameter(title: "Penalizaciones", default: 0)
    var penalties: Int

    static var openAppWhenRun: Bool { false }
    static var authenticationPolicy: IntentAuthenticationPolicy { .alwaysAllowed }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let parsedClub: GolfClub? = clubText.map { GolfClub.fromSpoken($0) }
        let summary = await GolfCaddyManager.shared.recordShot(
            club: parsedClub,
            distanceM: meters,
            goodShot: goodShot,
            inFairway: inFairway,
            penalties: penalties
        )
        return .result(dialog: "\(summary)")
    }
}

// 4. Atajo rápido para decir directamente "Golpe en calle" o "Golpe fuera" con el palo actual o indicado
struct AddFairwayOrRoughShotIntent: AppIntent {
    static var title: LocalizedStringResource = "Registrar golpe calle o fuera en GolfCaddy"
    static var description = IntentDescription("Añade el golpe indicando palo y resultado de calle o fuera.")

    @Parameter(title: "Palo", default: "Hierro 7")
    var clubText: String

    @Parameter(title: "¿Fue a calle?", default: true)
    var inFairway: Bool

    static var openAppWhenRun: Bool { false }
    static var authenticationPolicy: IntentAuthenticationPolicy { .alwaysAllowed }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let club = GolfClub.fromSpoken(clubText)
        let summary = await GolfCaddyManager.shared.recordShot(
            club: club,
            inFairway: inFairway
        )
        return .result(dialog: "\(summary)")
    }
}

// 5. Cerrar el hoyo actual y pasar al siguiente
struct CloseGolfHoleIntent: AppIntent {
    static var title: LocalizedStringResource = "Cerrar hoyo en GolfCaddy"
    static var description = IntentDescription("Cierra el hoyo actual calculando golpes, putts y Stableford y pasa al siguiente hoyo.")

    @Parameter(title: "Golpes totales (opcional, si no se indica suma los golpes registrados)")
    var totalStrokes: Int?

    @Parameter(title: "Putts (opcional)")
    var putts: Int?

    @Parameter(title: "¿Salida en calle? (opcional)")
    var inFairway: Bool?

    static var openAppWhenRun: Bool { false }
    static var authenticationPolicy: IntentAuthenticationPolicy { .alwaysAllowed }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let msg = await GolfCaddyManager.shared.closeHole(
            strokes: totalStrokes,
            putts: putts,
            inFairway: inFairway
        )
        return .result(dialog: "\(msg)")
    }
}

// 6. Cancelar solo una medición pendiente, sin borrar golpes guardados.
struct CancelGolfMeasurementIntent: AppIntent {
    static var title: LocalizedStringResource = "Cancelar medición en GolfCaddy"
    static var description = IntentDescription("Descarta la medición GPS pendiente sin borrar ningún golpe.")
    static var openAppWhenRun: Bool { false }
    static var authenticationPolicy: IntentAuthenticationPolicy { .alwaysAllowed }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let msg = await GolfCaddyManager.shared.cancelMeasurementFromVoice()
        return .result(dialog: "\(msg)")
    }
}

// 7. Consultar el estado sin fijar un nuevo punto ni registrar golpes.
struct GolfMeasurementStatusIntent: AppIntent {
    static var title: LocalizedStringResource = "Estado de medición en GolfCaddy"
    static var description = IntentDescription("Consulta si la salida está confirmada o la distancia está lista.")
    static var openAppWhenRun: Bool { false }
    static var authenticationPolicy: IntentAuthenticationPolicy { .alwaysAllowed }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let msg = await GolfCaddyManager.shared.measurementStatusFromVoice()
        return .result(dialog: "\(msg)")
    }
}

// 8. Frases rápidas integradas en Siri y la app Atajos
struct GolfCaddyShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartGolfMeasurementIntent(),
            phrases: [
                "Inicia medición en \(.applicationName)",
                "Marca salida en \(.applicationName)",
                "Empieza medición de golpe en \(.applicationName)",
                "Empieza a medir con \(.applicationName)",
                "Empieza una medición con \(.applicationName)",
                "Inicia medición con \(.applicationName)",
                "Inicia golpe en \(.applicationName)",
                "Mide mi golpe con \(.applicationName)",
                "Marca la salida con \(.applicationName)",
                "\(.applicationName), empieza a medir"
            ],
            shortTitle: "Iniciar Medición GPS",
            systemImageName: "location.fill"
        )
        AppShortcut(
            intent: StopGolfMeasurementIntent(),
            phrases: [
                "Para medición en \(.applicationName)",
                "Para medición con \(.applicationName)",
                "Detén medición en \(.applicationName)",
                "Marca bola en \(.applicationName)",
                "Deja de medir con \(.applicationName)",
                "Termina golpe en \(.applicationName)",
                "Finaliza la medición en \(.applicationName)",
                "Marca la llegada con \(.applicationName)",
                "Marca llegada con \(.applicationName)",
                "\(.applicationName), para de medir"
            ],
            shortTitle: "Parar Medición GPS",
            systemImageName: "stop.circle.fill"
        )
        AppShortcut(
            intent: AddGolfShotIntent(),
            phrases: [
                "Añade golpe en \(.applicationName)",
                "Registra golpe en \(.applicationName)",
                "Apunta golpe en \(.applicationName)",
                "Guarda el golpe con \(.applicationName)",
                "Anota un golpe en \(.applicationName)"
            ],
            shortTitle: "Añadir Golpe",
            systemImageName: "figure.golf"
        )
        AppShortcut(
            intent: CloseGolfHoleIntent(),
            phrases: [
                "Cierra hoyo en \(.applicationName)",
                "Termina hoyo en \(.applicationName)",
                "Siguiente hoyo en \(.applicationName)",
                "Cierra el hoyo con \(.applicationName)",
                "Pasa al siguiente hoyo en \(.applicationName)"
            ],
            shortTitle: "Cerrar Hoyo",
            systemImageName: "flag.fill"
        )
        AppShortcut(
            intent: CancelGolfMeasurementIntent(),
            phrases: [
                "Cancela medición en \(.applicationName)",
                "Anula la medición con \(.applicationName)",
                "Cancela el GPS de \(.applicationName)"
            ],
            shortTitle: "Cancelar Medición GPS",
            systemImageName: "xmark.circle"
        )
        AppShortcut(
            intent: GolfMeasurementStatusIntent(),
            phrases: [
                "Estado de medición en \(.applicationName)",
                "Cómo va la medición en \(.applicationName)",
                "Está midiendo \(.applicationName)"
            ],
            shortTitle: "Estado de Medición GPS",
            systemImageName: "location.circle"
        )
    }
}
