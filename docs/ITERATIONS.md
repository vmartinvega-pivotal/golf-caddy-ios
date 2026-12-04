# Registro de Iteraciones (GolfCaddy iOS Nativo)

---

## Iteración 1 — App nativa SwiftUI con Siri, GPS de golpe en 2º plano y Cloudflare Access (`v1`)
- **Qué se hizo:**
  1. Proyecto SwiftUI (`iOS 17+`) definido con **XcodeGen** (`project.yml`) y workflow de **GitHub Actions** (`.github/workflows/build-ipa.yml`) que genera `GolfCaddy-unsigned.ipa` listo para **SideStore**.
  2. Intents nativos de **Siri / Atajos (`GolfSiriIntents.swift`)** para iniciar medición GPS (`StartGolfMeasurementIntent`), pararla (`StopGolfMeasurementIntent`), añadir golpes indicando palo y calle/fuera (`AddGolfShotIntent` y `AddFairwayOrRoughShotIntent`) y cerrar el hoyo avanzando al siguiente (`CloseGolfHoleIntent`).
  3. Medición GPS continua entre salida y llegada de bola con soporte en segundo plano (`UIBackgroundModes: location`) y persistencia de ancla GPS en disco.
  4. Soporte de **Cloudflare Access** mediante Service Token (`CF-Access-Client-Id` / `CF-Access-Client-Secret` en Keychain) + login interactivo OTP por Gmail (`CloudflareLoginSheet`) + cola offline persistente en disco.
