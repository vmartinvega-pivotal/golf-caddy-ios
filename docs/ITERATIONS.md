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

---

## Iteración 30 — GPS estacionario en salida y llegada, versiones reales (PWA v29 / iOS v29)
- **Objetivos:** Mejorar la fiabilidad de los metros de cada golpe, evitar fijaciones al caminar o lecturas antiguas, proteger las medias por palo y consultar versiones en Ajustes.
- **Diagnóstico:** La PWA usaba una sola lectura sin filtro de precisión. iOS v14 podía anclar una única muestra; su estabilización inicial podía finalizar por salto/tiempo sin completar tres muestras; el centroide de llegada incluía posiciones en movimiento y recreaba una marca de tiempo actual; la parada táctil podía confirmar la distancia viva y Siri podía aceptar un fallback antiguo o impreciso.
- **Qué se hizo (ambos clientes):** Política idéntica en `gps-v29.js` y `GPSStabilizer.swift`: dos capturas independientes iniciadas por el usuario, con al menos 3 muestras distintas, posteriores al comando y de antigüedad <=3 s al recibirlas, al menos 3 s entre primera/última, ventana de 6 s, hueco máximo 2,5 s, precisión horizontal <=10 m, separación entre todas las muestras <=5 m y velocidad <=0,8 m/s cuando el sensor informa una velocidad válida. Ante movimiento, salto o precisión insuficiente se reinicia la ventana. Centroide ponderado por 1/precisión² con suelo de 2 m; no se reduce artificialmente la incertidumbre por raíz de N porque las lecturas pueden estar correlacionadas. Timeout 15 s por punto; no hay fallback. Si falla llegada se conserva salida confirmada para reintentar; si falla salida se vuelve al estado inicial.
- **Distancia:** Haversine horizontal, directa entre centroides, nunca suma de posiciones recorridas. Margen orientativo = techo de raíz de (precisión salida² + precisión llegada²), usando la mayor precisión reportada en cada ventana (radio numéricamente mayor, es decir, peor error) y dispersión del centroide. No es un intervalo de confianza ni garantía de exactitud. Por debajo de ese margen o 3,5 m (el mayor), no se registra distancia GPS; se puede guardar golpe sin metros o indicar distancia manual. Un golpe malo sigue sumando sin distancia. Las coordenadas de llegada y el margen quedan como metadatos de GPS confirmado en los campos ya existentes; la edición manual los limpia.
- **PWA:** Sustituido `getCurrentPosition` por `watchPosition` limitado a la captura. Limpieza de watch/timer al completar, cancelar, ocultar app, cambiar vista, hoyo/ronda o editar manualmente. Callback tardío no puede afectar a otra captura. Guardado bloqueado mientras haya una salida o captura pendiente (Limpiar permite abandonar y registrar manualmente). Recuperada la regla vigente documentada de salida en calle con cualquier palo en Par 4/5: UI en el primer golpe y selector `tee_club` en cierre rápido, antes limitados al Driver.
- **iOS:** Un único flujo asíncrono de estabilización para pulsaciones y Siri, incluido Añadir golpe; una llegada fallida no registra golpe ni metros y se puede reintentar. Distancia en movimiento marcada con ≈ y separada de la distancia final; suavizado y zona muerta conservados como previsualización, no como dato guardado. Sonido solo al confirmar puntos. Se conserva seguimiento en segundo plano, altitud/Plays Like si hay datos verticales válidos, Cloudflare y cola offline. Ancla confirmada persistida con ronda/hoyo para evitar cruzar mediciones; las anclas antiguas v14 sin ese contexto no se restauran (volver a medir si se actualiza a mitad de golpe), sin afectar rondas o golpes guardados. Se corrigió además el plist heredado: los valores de arrays de orientación y background location eran etiquetas key en lugar de string. El contrato de permisos y firma sigue intacto.
- **Versiones:** Ambos adjuntos tienen v28 en el nombre, pero el iOS de origen internamente era v14; se toma la versión de distribución v28 como referencia y se alinea el nuevo build de iOS a 29 con el nombre del ZIP, PWA a v29 y caché a golf-caddy-shell-v29. Ajustes iOS consulta `CFBundleVersion` instalado y `/api/health` sin presuponer versión remota; si falla, Sin verificar. PWA muestra versión cliente abierta, servidor y versión iOS asociada a esta entrega (no puede comprobar el IPA instalado en otro dispositivo). Se mantiene el campo health.version y se añade el opcional ios_release, que es metadata de release, no telemetría de instalaciones.
- **Decisiones anteriores sustituidas:** Estabilización iOS v5/v9 (ancla provisional / llegada por suavizado y fallback de fijación puntual) reemplazada por ventanas confirmadas en ambos extremos. Etiquetas fijas/fallback de versión anteriores sustituidas por valores verificables. No se modifican las tarjetas, los cálculos de puntuación, esquema SQLite ni otros endpoints. Se distribuye .env.example y se excluye .env de ZIP nuevos por privacidad; el script existente de sincronización protege el .env local y datos.
- **Validaciones realizadas:** Node: sintaxis JS y Service Worker; tests deterministas del filtro y flujo PWA con GPS simulado (salida, caminata, fallo/reintento, cancelación tardía, manual, lecturas antiguas/duplicadas/ruidosas, 150 m, distancia corta). API FastAPI con SQLite temporal: health, siete campos, ambos endpoints de golpes, buen/mal golpe, sin distancia, desnivel, cierre de hoyo, estadísticas, init_db idempotente y assets. XML plist validado; shell scripts con bash -n. Verificación de prompts byte a byte, historial acumulativo, contenido ZIP y nombres de entrega.
- **Validaciones no realizadas:** Sin SDK Apple/Xcode/Swift en entorno Linux, no se compiló la app ni se ejecutaron los tests Swift aquí. Se añade suite equivalente `tests/GPSStabilizerTests.swift` ejecutada en el workflow macOS antes del archive sin firma. Docker no disponible en entorno de edición; no se ha desplegado ni firmado/instalado en dispositivo. Safari real, Siri bloqueado y GNSS real requieren prueba en iPhone.
- **Pendientes:** Validar en campo abierto y con arbolado: medir 5–10 distancias de referencia con láser/GPS, permanecer quieto en ambos puntos, repetir con pantalla bloqueada/Siri y evaluar latencia de confirmación, tasas de timeout y error de medida. Ajustar límites solo sobre esas muestras; no afirmar precisión submétrica. No iniciar con bola lejos del jugador ni pulsar llegada antes de estar junto a la bola (el GPS conoce el teléfono, no la bola).

---

## Iteración 31 — Verificación de versión de extremo a extremo (PWA v30 / iOS v30)
- **Objetivo:** El usuario informa que genera ZIP v29 en ambos repositorios pero Ajustes muestra PWA servidor v28 tras desplegar. Corregir la gestión de releases antes de continuar con funcionalidad nueva.
- **Diagnóstico verificable:** El ZIP v29 entregado contenía `PWA_VERSION = "v29"`. Los empaquetadores deducían la versión del número más alto del historial y permitían etiquetas arbitrarias; deploy.sh solo comprobaba HTTP 200. No se verificó el servidor del usuario, por lo que no se atribuye el incidente a una causa concreta (posibles: imagen anterior, despliegue no ejecutado, origen Cloudflare distinto o caché).
- **Cambios:** Los scripts de empaquetado derivan su nombre del código: backend PWA_VERSION y validación de PWA_CLIENT_VERSION/CACHE_NAME; iOS CURRENT_PROJECT_VERSION y comprobación de Info.plist. Se rechazan argumentos de otra versión, se usa nombre de distribución canónico y se valida el ZIP antes de sustituirlo. El despliegue PWA se ejecuta desde la raíz del propio script, reconstruye/recrea los contenedores y exige coincidencia de versión del código, endpoint interno del contenedor y puerto local. Si no coincide no informa éxito; muestra las tres versiones y termina con error. No se elimina ninguna base de datos en una actualización normal. Se permite reintentar sincronización aunque Git no tenga cambios que confirmar. No se poda la imagen previa antes de la verificación.
- **Caché y UI:** health conserva status/version/ios_release, añade cabeceras no-store (incluidas las de CDN); ambos clientes solicitan health con parámetro único y sin caché. PWA advierte si la versión web abierta y la versión servidor difieren. iOS sigue leyendo CFBundleVersion de la instalación real. CI comprueba que la versión del plist del archivo compilado coincide con project.yml antes del empaquetado IPA. Caché Service Worker v30; se conserva gps-v29.js porque su implementación no cambia.
- **Decisión sustituida:** La versión documental ya no es fuente de verdad para empaquetar. El éxito del despliegue requiere coincidencia real, no solo servicio accesible. Las versiones del servidor remoto nunca se sustituyen por una versión esperada en la interfaz.
- **Compatibilidad:** Sin cambios GPS, estadísticas, esquema SQLite, autentificación ni endpoints de juego. iOS v29 sigue compatible con el nuevo backend. Prompts permanentes intactos.
- **Validaciones:** Pruebas reales de creación ZIP con historial v999 ignorado; rechazo de etiqueta solicitada errónea y de versiones de código inconsistentes. Deploy simulado con Docker/curl: éxito v30/v30 y rechazo de v28 en contenedor, puerto local o ambos. Prueba API real en SQLite temporal, incluyendo no-store, versiones y endpoints previos; tests JS de GPS y UI previos OK. No se ha ejecutado Docker real ni Xcode ni comprobado el túnel remoto del usuario.
- **Pendientes:** Desplegar PWA v30, verificar las tres versiones emitidas por deploy.sh, y consultar /api/health en la URL pública con sesión de Cloudflare Access si aplica. Si puerto local y contenedor v30 pero URL pública v28, revisar origen del túnel y reglas de caché. Instalar IPA v30 cuando CI complete la compilación, confirmar ambos números en Ajustes.


---

## Iteración 32 — Arranque sin falsas rondas activas y pendiente fiable (PWA v31 / iOS v31)
- **Objetivos:** No crear ni mostrar como activa una ronda cerrada al iniciar; mantener recuperación de una ronda realmente abierta. Revisar la corrección por desnivel, preservar metros GPS horizontales y sincronizar clientes y versiones.
- **Diagnóstico:** La PWA seleccionaba ID local o primera ronda de la lista sin verificar estado; podía ejecutar POST de creación/reapertura desde la cola offline al iniciar. iOS sí buscaba rondas activas, pero interpretaba estado ausente como activo, podía usar datos anteriores tras fallo al consultar y restauraba el ancla GPS antes de verificar la ronda. El cálculo iOS de altitud aceptaba muestras verticales individuales e incertidumbre excesiva; la PWA no calculaba Plays Like.
- **Inicio y recuperación:** PWA selecciona exclusivamente estado active confirmado por lista y detalle sin caché, prioriza ID guardado solo si sigue activo, no muestra panel de juego antes de verificar, y distingue sin ronda de sin conexión. Historial cerrado accesible en lectura; reabrir requiere acción explícita. Si hay cierre pendiente offline, no se reanuda la ronda. Las solicitudes antiguas de creación/reapertura se archivan en localStorage (golf_deferred_round_creations) y nunca se envían automáticamente; las restantes operaciones mantienen la cola. Nuevas creaciones/reaperturas fallidas no se encolan. No se cierra ni elimina automáticamente ninguna ronda realmente activa. iOS exige estado explícito, consulta fresca exitosa, verifica detalle antes de recuperar, restaura ancla GPS solo en ronda activa y muestra comprobación/error si no puede verificar. Siri recupera solo una ronda activa. API añade no-store a lista y detalle sin cambiar formatos.
- **Pendiente:** GPS horizontal Haversine y reglas de confirmación v29 intactos. Ambos clientes requieren al menos 3 muestras verticales válidas en cada ventana estacionaria, separadas por al menos 3 s, precisión vertical positiva <=10 m y diferencia máxima de altitudes <=5 m. Altitud ponderada por 1/precisión² con suelo de 1,5 m; margen conservador por punto (máximo de precisión reportada y dispersión). Solo se calcula desnivel si supera max(2 m, techo de raíz de suma de cuadrados de márgenes verticales). Sin datos fiables, no se guarda desnivel/equivalente y se conserva la horizontal. Umbral orientativo, no intervalo estadístico ni garantía de altitud exacta. Las anclas antiguas iOS siguen válidas en horizontal, pero no se presume validación vertical hasta nueva captura.
- **Modelo y datos:** Se conserva el modelo heurístico previo de iOS en ambos: distancia equivalente = horizontal + 1,10 × desnivel positivo o + 0,85 × desnivel negativo, redondeo en metros; se identifica como estimación. No es longitud de la hipotenusa, ni un modelo balístico; viento, palo, trayectoria y rodadura no se incluyen. 150 m horizontal y +10 m fiables -> 161 m equivalente; -10 m -> 142 m. UI y payload PWA incluyen elevation_delta_m y plays_like_distance_m ya existentes; la edición manual limpia metadatos GPS. Las medias y registros existentes conservan distancia horizontal; sin migración DB. Cache shell v31 y nuevo gps-v31.js; se conserva gps-v29.js por compatibilidad. Versiones del código, paquete y health alineadas.
- **Validación:** Node: filtro horizontal y vertical (subida, bajada, altitud ausente/ruidosa, margen combinado), UI simulada y arranque (vacío, solo cerradas, estado desconocido, detalle obsoleto, activa real, conexión fallida, cola antigua y cierre pendiente). FastAPI y SQLite temporal: mismas operaciones previas, lectura no-cache y cierre/reapertura explícitos. Pruebas de versión y empaquetado. Suite equivalente de pendiente Swift incluida en CI macOS; no compilada ni ejecutada aquí por ausencia de Xcode/Swift. Docker y servidor real no comprobados. Prompts permanentes intactos.
- **Pendientes:** Probar arranque real con y sin una ronda abierta (en ambos clientes), instalar IPA v31 tras CI y comprobar versiones en Ajustes. En campo comparar distancias con referencia láser que permita desactivar/activar Slope y registrar diferencia de altura, distancias, precisión y casos omitidos. Validar primero fiabilidad vertical y después ajustar coeficientes con datos de campo por palo si procede. La corrección no recupera la distancia de vuelo real ni la rodadura con GPS de dos puntos.
