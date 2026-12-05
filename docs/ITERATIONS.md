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

---

## Iteración 3 — Sincronización total con API FastAPI, gestión de rondas, info completa de hoyo y palo por defecto (`v3`)
- **Qué se hizo:**
  1. **Corrección del desajuste JSON (`GolfModels.swift` + `APIClient.swift`):** Adaptados `CourseDTO`, `RoundSummaryDTO`, `RoundDetailDTO`, `ShotDTO` y `HoleScoreDTO` al contrato real del backend FastAPI (`tee_name`, `slope`, `round_date`, `exact_hcp`, `playing_hcp`, `pars`, `distances`, `stroke_indexes`, `strokes_per_hole`, `hole`, `hole_stats`, `score`, `penalties`, `stableford_pts`, y respuesta directa de `POST /api/rounds`). Esto desbloquea la carga de campos, hoyos, historial de rondas y guardado/listado de golpes.
  2. **Estado inicial sin falsa ronda activa + Finalizar / Eliminar ronda (`GolfCaddyManager.swift` + `ContentView.swift`):** Al arrancar (`bootstrap()`), solo se abre una ronda si `status == "active"`; si todas están cerradas, se muestra el estado inicial limpio con acceso directo a *Nueva Ronda* e *Historial*. Añadidos botones **Finalizar Ronda** (`POST /api/rounds/{id}/close`) y **Eliminar Ronda** (`DELETE /api/rounds/{id}`) tanto en el banner de *En el Campo* como en la pestaña *Rondas* (separada en *Ronda en Curso* y *Rondas Terminadas*).
  3. **Registro de golpes inmediato (`recordShot`):** Actualización optimista instantánea en `activeRound.shots` al pulsar **AÑADIR GOLPE** (sin esperar ni perder el hoyo actual al recargar) y botón para eliminar golpes individuales (`DELETE /api/shots/{client_uuid}`).
  4. **Modal `Nueva Ronda` desbloqueado (`NewRoundSheetView`):** Añadido botón `Cancelar` en barra superior (`ToolbarItem(placement: .cancellationAction)`) para cerrar el modal en cualquier momento sin quedar atrapado.
  5. **Cabecera completa de Hoyo y Palo por defecto según Par (`selectHole` / `applyDefaultClubForCurrentHole`):** Muestra **Par**, **Metros**, **HCP del hoyo (`stroke_index`)** y **golpes extra concedidos por hándicap** (`+X golpes · Par personal`). Al iniciar cada hoyo sin golpes previos, selecciona **Driver (`Dr`)** por defecto en Par 4 y Par 5, y **Hierro 8 (`8i`)** en Par 3.

---

## Iteración 4 — Modo lectura en rondas terminadas, detalle de hoyo, precarga en cierre de hoyo y cabecera refinada (`v4`)
- **Qué se hizo:**
  1. **Modo solo lectura en rondas finalizadas (`FieldTabView` + `HoleDetailSheetView`):** Al abrir una ronda con estado cerrado (`!isActive`), se ocultan los controles de registro de golpes, **Finalizar Ronda** y **Eliminar Ronda**, mostrando en su lugar el botón **Salir de la ronda** y **Ver detalle del hoyo X**, que despliega un modal de solo lectura con golpes totales, putts, approaches, penalizaciones, salida Driver, GIR, Stableford y listado de golpes grabados con sus distancias.
  2. **Eliminado botón `+ Ronda` superior en la pestaña `En el Campo`:** Se mantiene el acceso limpio para iniciar ronda desde la pantalla inicial cuando no hay ronda activa y desde la pestaña `Rondas`.
  3. **Precarga completa al reabrir `Cerrar Hoyo` en rondas en curso (`prepareCloseHoleModal` + `CloseHoleSheetView` + `HoleScoreDTO.approaches`):** Si el hoyo ya había sido cerrado anteriormente, el modal recupera exactamente los golpes totales, putts, approaches, penalizaciones, salida en calle (Driver) y GIR guardados en el servidor.
  4. **Cabecera de hoyo y banner de ronda simplificados:**
     - Muestra `HCP: <valor>` (sin repetir «Hoyo») y badge naranja más visible (`+2`, `+1`, `+0`) sin duplicar el par.
     - En el banner del campo se elimina el subtítulo secundario y se muestran en naranja los **golpes del hoyo actual (`HOYO X`)** y los **golpes totales acumulados hasta ese hoyo (`TOTAL HX`)**.
