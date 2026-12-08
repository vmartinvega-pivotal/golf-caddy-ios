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

---

## Iteración 5 — Icono de App en iOS, GPS filtrado anti-deriva, resumen de rondas con golpes y nuevo Cierre de Hoyo (`v5`)
- **Qué se hizo:**
  1. **Icono de la aplicación en iPhone (`Assets.xcassets/AppIcon.appiconset` + `project.yml`):** Añadido catálogo de assets compilado (`ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon`) con icono `1024x1024` (green, bandera y bola de golf) para que SideStore e iOS muestren el icono nativo en la pantalla de inicio.
  2. **Resumen de rondas con golpes totales (`RoundsTabView`):** Tanto en *Ronda en Curso* como en *Rondas Terminadas* se muestran ahora los **golpes totales** junto a los **puntos Stableford** en la cabecera de cada fila de ronda.
  3. **Medición GPS estabilizada y anti-deriva (`GolfCaddyManager.swift`):**
     - Cambiado modo de navegación a `kCLLocationAccuracyBestForNavigation` + `activityType = .otherNavigation`.
     - Descarte estricto de lecturas obsoletas (`> 5 s`) o con mala precisión horizontal (`> 20 m`).
     - Estabilización inicial del punto de salida promediando el centroide ponderado por precisión inversa ($1/\sigma^2$) de las primeras 3 muestras limpias en los primeros 4 segundos.
     - Zona muerta dinámica (`deadzone` de `3.5 m` a `8 m`) y suavizado móvil en llegada para evitar saltos falsos de `9 m`–`30 m` cuando el jugador permanece quieto.
  4. **Rediseño completo del modal `Cerrar Hoyo` (`CloseHoleSheetView` + `prepareCloseHoleModal`):**
     - `Approaches` inicia en `0` en hoyos nuevos (en lugar de copiarse desde los golpes grabados), permitiendo sumar approaches cortos independientes.
     - Desglose claro en 4 contadores independientes: **Golpes de hierros / Driver**, **Golpes de approaches**, **Golpes de putts** y **Penalizaciones**, cuya suma calcula en tiempo real los **Golpes Totales** del hoyo.
     - Marcador superior deportivo con **Golpes Totales**, **Puntos HCP (Stableford Neto)** y **Puntos Scratch (Stableford Bruto)** junto a la diferencia respecto al Par.

---

## Iteración 6 — Alineación de HCP en cabecera y Salida en Calle independiente del palo (`v6`)
- **Qué se hizo:**
  1. **Alineación centrada de `Par` y `HCP` en cabecera (`FieldTabView.holeHeaderCard`):** Reestructurada la tarjeta derecha en dos columnas centradas (`Par X` centrado sobre `HCP: Y` y `Metros` centrado sobre `+Z` golpes extra), eliminando el desplazamiento hacia la derecha de `HCP` respecto a `Par`.
  2. **Salida en calle independiente del palo + registro del palo de salida (`tee_club`):**
     - En la pantalla principal (`GolfCaddyManager.recordShot`), el selector `Calle / Fuera` registra `fairway_hit` en cualquier golpe de salida (golpe #1 en hoyos Par 4 y Par 5), tanto si sales con `Dr` como si sales con madera o hierro.
     - En `CloseHoleSheetView` y `HoleDetailSheetView` se sustituye «Salida en calle (Driver)» por **«Salida en calle»** (`Calle` / `Fuera`) acompañado de un selector rápido del **palo de salida** (`Dr`, `3W`, `5W`, `5i`, `6i`, `7i`, `8i`, `9i`, `PW`), precargado automáticamente desde el primer golpe grabado del hoyo.
     - En `StatsTabView` se muestran ahora por separado **`% Calles (Salidas)`** (todas las salidas en Par 4/5) y **`% Calles con Driver (X hoyos)`** (solo los hoyos en los que se salió con Driver).
---

## Iteración 7 — Salida directa de rondas cerradas, confirmaciones en Rondas, limpieza superior y marcador ampliado (`v7`)
- **Qué se hizo:**
  1. **Salida directa de rondas terminadas (`FieldTabView.roundBannerCard`):** Al visualizar una ronda cerrada en modo solo lectura, el botón **Salir** (en la cabecera superior derecha del banner) y **Salir de la ronda (Volver a inicio)** cierran la vista de esa ronda (`caddy.exitRoundView()`) y devuelven directamente a la pantalla inicial limpia para iniciar una ronda nueva sin necesidad de cerrar la aplicación.
  2. **Confirmaciones de seguridad en la pestaña `Rondas` (`RoundsTabView`):** Añadidos diálogos de confirmación (`confirmationDialog`) para **Continuar**, **Finalizar** y **Eliminar** en la ronda en curso, así como botón visible **Eliminar** con confirmación en todas las **Rondas Terminadas** (evitando borrados o cierres accidentales).
  3. **Limpieza de barra superior (`FieldTabView`):** Eliminado el indicador verde `Online` con el tick en la esquina superior derecha de la pantalla principal (manteniendo únicamente el aviso naranja `Cola (N)` si hubiera golpes pendientes de sincronizar).
  4. **Marcador ampliado con Golpes, Puntos HCP y Puntos Scratch (`FieldTabView.roundBannerCard`):** Rediseñado el banner del campo en 3 tarjetas numéricas grandes (`24 pt` redondeado) mostrando para el hoyo actual y el acumulado hasta ese hoyo: **Golpes (`Hoyo / Total`)**, **Puntos HCP (`Hoyo / Total`)** y **Puntos Scratch (`Hoyo / Total`)**.

---

## Iteración 8 — Distancia manual personalizable y Dashboard deportivo de Estadísticas (`v8`)
- **Qué se hizo:**
  1. **Entrada manual de distancia personalizada (`FieldTabView.distanceCard`):** Eliminados los botones `-5` y `+5` en favor de un campo numérico táctil con teclado numérico (`numberPad`), botón `Listo` para cerrar el teclado y borrado rápido `✕`, manteniendo la medición GPS de salida y llegada.
  2. **Rediseño visual y analítico de `StatsTabView`:** Adoptada la estética deportiva de tarjetas oscuras y desgloses limpios de `CloseHoleSheetView`, con filtro horizontal por campo (`Todos` o por campo jugado), marcador principal (`Stableford/18h`, `% GIR`, `Penalizaciones/ronda`, `Bruto vs Par`, `Neto vs Par`, `% Recuperación`), precisión desde el tee global y desglosada por palo de salida, putts y approaches por hoyo y por tipo de Par (Par 3, Par 4 y Par 5), distribución de resultados Bruto/Neto, comparativa por campo y distancias medias/máximas por palo.


---

## Iteración 9 — Fijación GPS activa en Siri al parar medición y cálculo de desnivel («Plays Like») (`v9`)
- **Qué se hizo:**
  1. **Fix de Siri al parar medición (`GolfCaddyManager.requestFreshLocationFix` + `stopShotMeasurementAsync` + `StopGolfMeasurementIntent`):** Cuando Siri ejecuta *«Para medición en GolfCaddy»* o *«Añade golpe en GolfCaddy»* tras caminar con el iPhone bloqueado, solicita una fijación fresca al chip GNSS (`requestLocation()` con espera asíncrona de hasta 3,5 s) en lugar de fallar por muestras caducadas, e informa explícitamente si no existía ninguna medición iniciada.
  2. **Altitud de salida/llegada y distancia equivalente «Plays Like» (`GPSStartAnchor` + `ShotDTO` + `FieldTabView`):** Guarda la altitud barométrica/GNSS ponderada en salida y llegada, calcula el desnivel $\Delta h$ (con zona muerta de $\pm 1,5\text{ m}$) y la distancia equivalente en llano ($+1,10\text{ m/m}$ cuesta arriba, $-0,85\text{ m/m}$ cuesta abajo), mostrándola en vivo, en el resumen de golpes y en la respuesta hablada de Siri.


---

## Iteración 10 — Estética oscura estilo WalkTracker y cabecera con versiones desplegadas (`v10`)
- **Qué se hizo:**
  1. **Cabecera superior unificada (`AppTopBrandHeader`):** Muestra en la franja superior el logotipo e identidad `GolfCaddy` a la izquierda y una píldora de estado a la derecha con las versiones desplegadas (`PWA v24 · iOS v10`), obteniendo la versión del backend desde `GET /api/health` (`APIClient.checkHealth()`) y mostrando debajo el título centrado de la vista (`Ronda`, `Estadísticas`, `Mis Rondas`, `Ajustes`).
  2. **Look & Feel oscuro consistente (`WalkTracker` Dark Theme):** Aplicada paleta negro puro (`#000000`) y tarjetas gris carbón con acentos en verde esmeralda (`#22C55E`) en las 4 pestañas (`FieldTabView`, `StatsTabView`, `RoundsTabView`, `SettingsTabView`) y en la barra inferior de navegación.
  3. **Tarjetas de `Mis Rondas` (`walkTrackerRoundCard`):** Rediseñadas con icono verde en recuadro redondeado, fecha/hora y hándicap, métricas de golpes, puntos y hoyos con iconos y 3 botones inferiores (`Ver tarjeta`, `Cerrar / Reabrir ronda`, `Borrar`).


---

## Iteración 11 — Corrección de balanceo de vistas y compilación Release (`v11`)
- **Qué se hizo:**
  1. **Balanceo de contenedores `VStack(spacing: 0)` y `AppTopBrandHeader` en `ContentView.swift`:** Cerrado el `VStack` en `FieldTabView`, eliminadas las cabeceras duplicadas inyectadas por error en `NewRoundSheetView` y `CloseHoleSheetView`, e incorporadas en `StatsTabView` y `SettingsTabView` para que coincidan exactamente con sus llaves de cierre.
  2. **Optimización de *type-checking* en `StatsTabView`:** Extraída la fila de cada campo a `courseComparisonRow(_ c: CourseStatSummaryDTO)` con variables locales tipadas para evitar timeouts del compilador Swift 5 en modo Release (`-O`) en GitHub Actions.
  3. **Sincronización de versiones (`v11` / `PWA v25`):** Actualizado `CURRENT_PROJECT_VERSION: "11"`, `iosAppVersion = "v11"` y el fallback `pwaVersion = "v25"`.


---

## Iteración 14 — Corrección integral de bloques y llaves en `ContentView.swift` (`v14`)
- **Qué se hizo:**
  1. **`FieldTabView` (`ContentView.swift:251-257`):** Añadida la llave de cierre del `else` de `if caddy.activeRound == nil` antes de `.padding()` y eliminada la llave extra que desplazaba `.toolbar(.hidden, for: .navigationBar)`, corrigiendo `instance member 'padding' cannot be used on type 'View'`.
  2. **`NewRoundSheetView` y `SettingsTabView`:** Eliminado el `VStack` / `AppTopBrandHeader` accidental en `NewRoundSheetView` y retirada la llave sobrante en `SettingsTabView`.
  3. **Sincronización de versiones (`v14` / `PWA v28`):** Actualizado `CURRENT_PROJECT_VERSION` a `14` en `project.yml` y las versiones en `GolfCaddyManager.swift` (`iosAppVersion = "v14"`, `pwaVersion = "v28"`).
