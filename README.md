# GolfCaddy iOS (Nativo SwiftUI + Siri + GPS en Segundo Plano)

Cliente nativo de iOS en **SwiftUI** (`v36`) conectado al backend `golf-caddy-pwa` (FastAPI + SQLite en `golf.vicentemartinvega.com`), diseñado para compilarse gratis mediante **GitHub Actions** y firmarse/instalarse en el iPhone sin cuenta de desarrollador de pago mediante **SideStore**.

---

## Características principales

1. **Gestión completa de Rondas y Hoyos (En Curso y Modo Lectura):**
   - Creación de ronda desde la pantalla inicial o desde la pestaña **Rondas**, **Finalizar Ronda** (`POST /api/rounds/{id}/close`) y **Eliminar Ronda** (`DELETE /api/rounds/{id}`) en rondas en curso.
   - **Modo solo lectura en rondas finalizadas:** Al abrir una ronda terminada desde el historial, se oculta el panel de registro y los botones de finalizar/eliminar, mostrando en su lugar **Salir de la ronda** y **Ver detalle del hoyo** (con putts, approaches, salida Driver, GIR, penalizaciones, puntos Stableford y lista completa de golpes grabados con distancias).
   - **Edición inteligente de hoyos cerrados:** Si vuelves a entrar en **Cerrar Hoyo** sobre un hoyo ya cerrado previamente durante una ronda en curso, el formulario precarga los golpes, putts, approaches, penalizaciones, salida Driver y GIR guardados anteriormente.
   - **Cabecera de hoyo limpia y legible:** Muestra **Par**, **Metros**, `HCP: <índice>` y golpes extra concedidos en naranja (`+2`, `+1` o `+0`), junto con el nombre del campo y los **golpes del hoyo actual** y **golpes totales acumulados hasta ese hoyo** en naranja.
   - Selección automática de palo al empezar cada hoyo: **Driver (`Dr`)** en Par 4 y Par 5, **Hierro 8 (`8i`)** en Par 3.
2. **Control total por voz con Siri y Atajos (`AppIntents`):**
   - *«Oye Siri, inicia medición en GolfCaddy»* → Fija el punto GPS de salida de la bola.
   - *«Oye Siri, para medición en GolfCaddy»* → Detiene la medición GPS en la bola y calcula los metros.
   - *«Oye Siri, añade golpe en GolfCaddy»* → Pregunta o recibe el palo (*Driver*, *Hierro 7*, *52*, *Putter*...) y si ha ido a **Calle** o **Fuera**; si estabas midiendo GPS, detiene la medición automáticamente y guarda la distancia.
   - *«Oye Siri, cierra hoyo en GolfCaddy»* → Cierra el hoyo actual calculando golpes, putts, GIR y puntos Stableford y avanza al siguiente hoyo.
3. **Medición GPS continua entre salida y bola aunque bloquees el iPhone:**
   - Usa `CLLocationManager` con `UIBackgroundModes: location` (`allowsBackgroundLocationUpdates = true`) y persiste el punto de salida en disco para que puedas bloquear el móvil tras pegar el golpe y parar la medición al llegar a la bola.
4. **Autenticación con Cloudflare Access (Service Token) + Cola offline persistente en disco.**

---

## 1. Sincronizar el ZIP en tu repositorio y compilar el `.ipa` gratis

```bash
/ruta/a/tu/repo-ios/scripts/sync_from_zip.sh ~/Downloads/golf-caddy-ios-v36.zip /ruta/a/tu/repo-ios \
  --commit "feat(v36): improve hole header and club selector" \
  --push
```

1. En GitHub → **Actions**, descarga el artefacto **`GolfCaddy-unsigned-ipa`** (`GolfCaddy-unsigned.ipa`).
2. Instálalo en el iPhone con **SideStore** usando tu Apple ID gratuito.
3. En **Ajustes** de la app, verifica la URL `https://golf.vicentemartinvega.com` y tu `CF-Access-Client-Id` / `CF-Access-Client-Secret`.


## Novedades v5
- Icono nativo incluido en `GolfCaddy/Resources/Assets.xcassets/AppIcon.appiconset`.
- GPS con estabilización de salida por centroide ponderado y filtro anti-deriva en parado.
- Modal `Cerrar Hoyo` rediseñado con desglose de golpes de hierros/Driver, approaches (iniciando en 0), putts, penalizaciones, puntos HCP y puntos Scratch.


## Novedades v6
- Cabecera del hoyo realineada en dos columnas centradas (`Par` / `HCP` a la izquierda y `Metros` / `+X` golpes extra a la derecha).
- Registro de salida en calle independiente del palo: el botón `Calle / Fuera` de la pantalla principal guarda la salida en calle en el primer golpe de hoyos Par 4/5 con cualquier palo, y el modal `Cerrar Hoyo` permite elegir tanto si la salida fue en calle (`Calle / Fuera`) como el **palo de salida** (`Dr`, `3W`, `5W`, `5i`–`PW`), diferenciando en `Estadísticas` entre `% Calles (Salidas)` y `% Calles con Driver (X hoyos)`.

## Novedades v8
- Entrada manual directa de metros en el cuadro de distancia del golpe (teclado numérico con botón **Listo**, sustituyendo los botones `-5` / `+5`).
- Pestaña **Estadísticas** rediseñada con estética deportiva: filtro por campo o totales, salidas a calle totales y por palo, penalizaciones por ronda, putts y approaches por hoyo y por Par (3, 4 y 5), distribución Bruto/Neto y comparativa por campo.


## Novedades v9
- **Siri GPS fiable al parar medición (`StopGolfMeasurementIntent` / `AddGolfShotIntent`):** Añadida espera activa de fijación GNSS (`requestFreshLocationFix`) al parar la medición por voz tras caminar con el teléfono bloqueado, evitando respuestas vacías o de 0 m y devolviendo aviso claro si no había medición iniciada.
- **Desnivel del golpe y distancia equivalente en llano («Plays Like»):** Captura la altitud barométrica/GNSS de salida y llegada (`elevation_delta_m`) y calcula automáticamente la distancia equivalente en llano (`plays_like_distance_m`: +1,10 m por cada metro cuesta arriba y -0,85 m por cada metro cuesta abajo), mostrándola en la pantalla principal, en la lista de golpes y en el diálogo de Siri.


## Novedades v10
- **Look & Feel oscuro estilo WalkTracker en las 4 pestañas (`Ronda`, `Estadísticas`, `Mis Rondas`, `Ajustes`):** Fondo negro puro (`#000000`), tarjetas gris carbón con borde sutil, acentos en verde esmeralda y tarjetas de rondas con icono verde, métricas con iconos y botones de acción tintados (`Ver tarjeta`, `Seguir / Reabrir ronda`, `Borrar`).
- **Cabecera superior unificada (`AppTopBrandHeader`):** Muestra el nombre de la aplicación (`GolfCaddy`) arriba a la izquierda, una píldora a la derecha con el estado de conexión y las versiones desplegadas (`PWA v28 · iOS v14`), y el título centrado de cada pantalla justo debajo.


## Novedades v11
- **Corrección de compilación Release en Xcode 16.4 (`ContentView.swift`):** Corregido el balanceo de llaves de `VStack(spacing: 0)` y `AppTopBrandHeader` en `FieldTabView`, `StatsTabView`, `SettingsTabView` y los modales `NewRoundSheetView` y `CloseHoleSheetView`, y extraída la subvista `courseComparisonRow` en `StatsTabView` para acelerar la inferencia de tipos del compilador Swift 5 (`-O`).
- **Sincronización de versiones (`PWA v28 · iOS v14`):** Actualizado `CURRENT_PROJECT_VERSION` a `11` y los indicadores de versión desplegada.


## Novedades v14
- **Corrección completa de llaves en `ContentView.swift` (`FieldTabView:252`, `NewRoundSheetView`, `SettingsTabView`):** Cerrado el bloque `if caddy.activeRound == nil ... else ...` antes de `.padding()` en `FieldTabView` (corrigiendo `error: instance member 'padding' cannot be used on type 'View'`), retirado el `VStack` y `AppTopBrandHeader` accidental de `NewRoundSheetView`, y retirada la llave sobrante de `SettingsTabView`.
- **Sincronización de versiones (`PWA v28 · iOS v14`):** Actualizado `CURRENT_PROJECT_VERSION` a `14`, `iosAppVersion` a `"v14"` y fallback `pwaVersion` a `"v28"`.

    
## Novedades v29 — Medición GPS y Ajustes
- Marca salida estando quieto junto a la bola. Espera la confirmación (mínimo 3 s de muestras estables; máximo 15 s). Camina hasta la bola y pulsa llegada una vez quieras fijarla. No se guardan distancias provisionales.
- Ambos extremos exigen precisión horizontal ≤10 m y muestras recientes, compactas, sin movimiento apreciable. Si llegada no se estabiliza, reintenta: se conserva la salida. La distancia es directa entre puntos, no distancia recorrida.
- El margen GPS es orientativo, no exactitud garantizada. Si la distancia es menor que el margen, introduce manualmente o registra sin metros para no alterar las medias.
- En iOS, Ajustes muestra la versión instalada real y la versión PWA consultada al servidor; Siri usa la misma estabilización. En PWA, Rondas → Ajustes · Versiones muestra cliente abierto, servidor y entrega iOS asociada (no la instalación remota).
- Al actualizar desde iOS anterior, completa/cancela cualquier golpe en curso: las anclas del formato anterior no se recuperan, pero las rondas guardadas se conservan.
- No uses `--clean` para una actualización normal: borra la base SQLite del servidor.
- CI ejecuta pruebas del algoritmo Swift antes de generar el IPA; comprobar resultado en Actions.


## Novedades v30 — Versiones verificadas
- `./scripts/pack_zip.sh` usa la versión del código ejecutable, no la del historial. Si se pasa un número de versión incorrecto, aborta.
- `python3 scripts/release_version.py` valida e informa la versión de este repositorio.
- `python3 tests/release_test.py` comprueba empaquetado y rechazo de inconsistencias.
- CI verifica el CFBundleVersion del archivo compilado antes de publicar el IPA. Ajustes consulta la versión instalada y la real del servidor, sin caché.


## Novedades v31 — Rondas activas y desnivel fiable
- El arranque solo recupera rondas con estado activo explícito y verificado en el servidor; una ronda cerrada permanece en el historial.
- La PWA no reintenta automáticamente crear/reabrir rondas y conserva las solicitudes antiguas apartadas de la cola de envío.
- Distancia GPS horizontal sin cambios; el desnivel y equivalente estimado se guardan por separado únicamente si la altitud de ambos puntos se estabiliza y supera su margen combinado de error.
- Equivalente orientativo: +1,10 m por metro de subida / -0,85 m por metro de bajada; pendiente no verificable no invalida una distancia horizontal fiable. No incluye viento, palo ni trayectoria.


## Novedades v32 — Estética sobria y estadísticas comparables
- Verde bosque como acento, superficies neutras, tipografía menos pesada, estados de selección legibles por texto y rojo/ámbar reservados para incidencias. PWA clara e iOS oscuro, manteniendo su modo de color anterior.
- Estadísticas: filtros de ronda e histórico por campo, Stableford total y normalizado /18 hoyos, Bruto/Neto vs par, calles globales y con Driver, GIR, recuperación, juego corto por par, distribución mediante barras y distancias horizontales por palo (media, rango y tamaño de muestra).
- Comparativa por campo: golpes medios y mejor vuelta solo sobre tarjetas con 18 hoyos registrados; parcial no equivale a vuelta completa. Se conservan campos antiguos de API para clientes previos.
- Penalizaciones: tarjeta cerrada prevalece sobre golpes del mismo hoyo; en hoyos sin tarjeta se suman las penalizaciones de golpes detallados. Se excluye Par 3 de estadísticas de calle.
- Sin cambios en la medición GPS, desnivel, flujo de ronda, Siri, SQLite ni credenciales.


## Novedades v33 — Cabecera Online/Offline y Ajustes
- iOS: cabecera común GolfCaddy con píldora Online/Offline (punto verde/rojo, como WalkTracker v11), título centrado en las cuatro pestañas, incluido Ajustes.
- Versiones iOS instalada y PWA desplegada permanecen en la primera sección de Ajustes, consultadas al servidor con las etiquetas vigentes.
- Estado real del backend mediante /api/health sin caché; comprobación al abrir/volver a primer plano, al seleccionar pestaña en iOS, al recuperar conexión en PWA, cada 30 segundos aproximadamente mientras se usa la app y al tocar el indicador. Cola offline separada, sin modificar los mecanismos de registro.


## Novedades v34 — Siri y GPS en parado
- En ambos clientes: objetivo de precisión horizontal <=5 m, máximo aceptado <=10 m; tres muestras distintas durante al menos tres segundos, sin movimiento ni deriva excesiva. Se busca la mejor ventana y, después de 8 s en salida o 5 s en llegada, se puede confirmar una ventana válida <=10 m. No se baja la exigencia ni se usan muestras anteriores a la orden.
- Espera máxima de captura: salida 30 s / llegada 20 s. Si la señal no permite estabilizar, se explica el motivo. Una salida fallida no deja una medición abierta; una llegada fallida conserva la salida para reintentar. Prueba al aire libre: estar quieto dentro de casa no asegura cobertura GPS.
- No cambia la distancia horizontal Haversine ni el criterio de desnivel/Plays Like. El margen sigue siendo una estimación, no una garantía.
- Tras instalar la nueva IPA, abre GolfCaddy **desbloqueado una vez**. Verifica la versión instalada y la conexión en Ajustes. El llavero migra las credenciales actuales sin borrarlas; pasan a estar disponibles después del primer desbloqueo tras reinicio, solo en ese dispositivo. Si hay error, revisa el Service Token y vuelve a guardarlo.
- Antes de jugar: Ajustes del iPhone → permite Siri con pantalla bloqueada y localización Siempre + Ubicación exacta para GolfCaddy. En una ronda abierta pulsa **Preparar Siri para la ronda** en Distancia. Mantiene GPS activo entre golpes hasta que desactives la preparación o salgas de la ronda; aumenta consumo de batería. No inicia una medición ni guarda ruta. Repite preparación si reinicias la app. Si quieres medir puntualmente por pantalla sin mantener GPS encendido, no actives preparación.
- Atajos de Apple debe mostrar los seis accesos directos nativos; en Ajustes de GolfCaddy puedes pulsar Actualizar comandos de Siri, ver permisos y ejemplos. Si también usas la PWA, el acceso web nuevo se llama GolfCaddy Web. Intenta el alias Caddy de golf si Siri confunde los nombres. Si las acciones aparecen en Atajos pero Siri continúa fallando al reconocer la frase, crea un atajo personal que ejecute Iniciar Medición GPS con nombre exclusivo (por ejemplo, Salida de golf) y pide a Siri ese nombre. No borres instalaciones con cola pendiente.

| Acción | Ejemplo después de «Oye Siri» |
|---|---|
| Iniciar | Marca salida en GolfCaddy / Empieza una medición con GolfCaddy |
| Parar | Marca llegada con GolfCaddy / Para medición en GolfCaddy |
| Cancelar medición sin guardar | Cancela medición en GolfCaddy |
| Consultar | Estado de medición en GolfCaddy |
| Registrar | Añade golpe en GolfCaddy |
| Cerrar hoyo | Cierra hoyo en GolfCaddy |

Espera el sonido y «Salida fijada» antes de caminar. Marca llegada quieto junto a la bola y espera resultado. Parar no registra el golpe; di Añade golpe o usa el botón para guardarlo. También se conserva la opción de añadir golpe con parada GPS automática. Registro pendiente de una distancia concluida sigue en memoria; no fuerces el cierre de la app antes de registrar. iOS/SideStore pueden limitar ejecución en bloqueo o cancelar órdenes largas: comprueba en un iPhone real. La política de Siri y la metadata se validan en el workflow; no se garantiza que Siri interprete cualquier frase equivalente.
- Pruebas: python3 tests/siri_contract_test.py, python3 tests/release_test.py y suite GPS Swift en macOS CI. CI exige Metadata.appintents y build exactamente igual a la versión configurada. Si el IPA v34 no sale en Actions, revisa el log antes de instalar. Prueba de Siri/Keychain reales aún pendiente.


## Novedades v35 — Corrección de compilación
- Se corrige un paréntesis sobrante en SettingsTabView: el estado de ubicación se calcula en una propiedad String separada, con los mismos valores visibles.
- Se conservan las mejoras de GPS, Siri y Keychain de v34. No hay cambios de datos ni de API.
- CI comprueba delimitadores Swift y ejecuta el parser de Swift sobre todos los archivos de la aplicación antes del archive. Si falla la compilación, descarga el artefacto **GolfCaddy-build-diagnostics** de la ejecución de GitHub Actions y comparte las líneas `error:` o el log completo. El archive sigue sin firma y requiere metadata de App Intents.


## Novedades v36 — Legibilidad en el campo
- Cabecera de hoyo con Par y metros de tarjeta más grandes; conserva HCP y golpes extra. Si faltan los metros de tarjeta, muestra — m en vez de estimarlos.
- Selector de distancia sin Putt; los putts se indican en Cerrar hoyo. Se mantienen histórico, estadísticas y registro explícito de putts por Siri en iOS.
- Se conserva sin cambios la estabilización GPS de v34/v35, los comandos Siri y el contrato de datos. Primera versión funcional cerrada para prueba de campo; validación en iPhone pendiente.
