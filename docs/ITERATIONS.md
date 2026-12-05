# Registro de Iteraciones (GolfCaddy iOS Nativo)

---

## Iteración 1 — App nativa SwiftUI con Siri, GPS de golpe en 2º plano y Cloudflare Access (`v1`)
- **Qué se hizo:**
  1. Proyecto SwiftUI (`iOS 17+`) definido con **XcodeGen** (`project.yml`) y workflow de **GitHub Actions** (`.github/workflows/build-ipa.yml`) que genera `GolfCaddy-unsigned.ipa` listo para **SideStore**.
  2. Intents nativos de **Siri / Atajos (`GolfSiriIntents.swift`)** para iniciar medición GPS (`StartGolfMeasurementIntent`), pararla (`StopGolfMeasurementIntent`), añadir golpes indicando palo y calle/fuera (`AddGolfShotIntent` y `AddFairwayOrRoughShotIntent`) y cerrar el hoyo avanzando al siguiente (`CloseGolfHoleIntent`).
  3. Medición GPS continua entre salida y llegada de bola con soporte en segundo plano (`UIBackgroundModes: location`) y persistencia de ancla GPS en disco.
  4. Soporte de **Cloudflare Access** mediante Service Token (`CF-Access-Client-Id` / `CF-Access-Client-Secret` en Keychain) + login interactivo OTP por Gmail (`CloudflareLoginSheet`) + cola offline persistente en disco.

---

## Iteración 2 — Creación rápida de rondas desde pestaña Rondas y limpieza de Ajustes (`v2`)
- **Qué se hizo:**
  1. **Pestaña `Rondas` (`RoundsTabView`):** Añadido botón `+ Nueva Ronda` en la barra superior (`.toolbar` arriba a la derecha) y vista vacía (`ContentUnavailableView`) con botón `+ Nueva Ronda` cuando `caddy.rounds.isEmpty`, presentando `NewRoundSheetView { selectedTab = 0 }` para saltar directamente a la pestaña *En el Campo* al comenzar la ronda.
  2. **Pestaña `Ajustes` (`SettingsTabView`):** Eliminada la sección de login interactivo con PIN por Gmail y el parámetro `@Binding var showCloudflareLogin: Bool`, dejando únicamente la configuración del *Servidor Golf Caddy* y el *Cloudflare Service Token* (junto con los comandos de voz Siri).
