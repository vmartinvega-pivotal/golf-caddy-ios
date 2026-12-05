# GolfCaddy iOS (Nativo SwiftUI + Siri + GPS en Segundo Plano)

Cliente nativo de iOS en **SwiftUI** (`v3`) conectado al backend `golf-caddy-pwa` (FastAPI + SQLite en `golf.vicentemartinvega.com`), diseñado para compilarse gratis mediante **GitHub Actions** y firmarse/instalarse en el iPhone sin cuenta de desarrollador de pago mediante **SideStore**.

---

## Características principales

1. **Gestión completa de Rondas y Hoyos:**
   - Creación de ronda con botón **Cancelar** en el modal, **Finalizar Ronda** (`POST /api/rounds/{id}/close`) y **Eliminar Ronda** (`DELETE /api/rounds/{id}`) desde *En el Campo* o *Rondas*.
   - Historial separado entre **Ronda en Curso** y **Rondas Terminadas** (con opción de reabrir o eliminar).
   - Cabecera de hoyo con **Par**, **Metros**, **HCP del hoyo** y **golpes extra por hándicap de juego** (`+X golpes · Par personal`).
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
/ruta/a/tu/repo-ios/scripts/sync_from_zip.sh ~/Downloads/golf-caddy-ios-v3.zip /ruta/a/tu/repo-ios \
  --commit "feat(v3): fix API DTO mapping, round close/delete, hole strokes info and default club" \
  --push
```

1. En GitHub → **Actions**, descarga el artefacto **`GolfCaddy-unsigned-ipa`** (`GolfCaddy-unsigned.ipa`).
2. Instálalo en el iPhone con **SideStore** usando tu Apple ID gratuito.
3. En **Ajustes** de la app, verifica la URL `https://golf.vicentemartinvega.com` y tu `CF-Access-Client-Id` / `CF-Access-Client-Secret`.
