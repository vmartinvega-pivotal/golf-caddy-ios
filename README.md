# GolfCaddy iOS (Nativo SwiftUI + Siri + GPS en Segundo Plano)

Cliente nativo de iOS en **SwiftUI** conectado al backend `golf-caddy-pwa` (FastAPI + SQLite en `golf.vicentemartinvega.com`), diseñado para compilarse gratis mediante **GitHub Actions** y firmarse/instalarse en el iPhone sin cuenta de desarrollador de pago mediante **SideStore**.

---

## Características principales

1. **Control total por voz con Siri y Atajos (`AppIntents`):**
   - *«Oye Siri, inicia medición en GolfCaddy»* → Fija el punto GPS de salida de la bola.
   - *«Oye Siri, para medición en GolfCaddy»* → Detiene la medición GPS en la bola y calcula los metros.
   - *«Oye Siri, añade golpe en GolfCaddy»* → Pregunta o recibe el palo (*Driver*, *Hierro 7*, *52*, *Putter*...) y si ha ido a **Calle** o **Fuera**; si estabas midiendo GPS, detiene la medición automáticamente y guarda la distancia.
   - *«Oye Siri, cierra hoyo en GolfCaddy»* → Cierra el hoyo actual calculando golpes, putts, GIR y puntos Stableford y avanza al siguiente hoyo.
2. **Medición GPS continua entre salida y bola aunque bloquees el iPhone:**
   - Usa `CLLocationManager` con `UIBackgroundModes: location` (`allowsBackgroundLocationUpdates = true`) y persiste el punto de salida en disco para que puedas bloquear el móvil tras pegar el golpe y parar la medición al llegar a la bola.
3. **Autenticación con Cloudflare Access (Service Token + OTP Gmail):**
   - En **Ajustes**, puedes pegar tu `CF-Access-Client-Id` y `CF-Access-Client-Secret` (Service Token de Zero Trust) para que Siri y las peticiones en el campo nunca se interrumpan, o usar el portal web integrado para introducir tu Gmail y el código de 6 dígitos.
4. **Cola offline persistente en disco:** Todos los golpes y cierres de hoyo se guardan primero localmente en el iPhone antes de sincronizarse contra el servidor.

---

## 1. Compilar el `.ipa` gratis con GitHub Actions e instalar con SideStore

1. Crea un repositorio **público** en GitHub (`golf-caddy-ios`) para aprovechar los runners macOS gratuitos de GitHub Actions y sube este proyecto (`git push`).
2. En la pestaña **Actions**, descarga el artefacto **`GolfCaddy-unsigned-ipa`** (`GolfCaddy-unsigned.ipa`).
3. Instálalo en el iPhone con **SideStore** usando tu Apple ID gratuito (refrescando la firma antes de cada 7 días; recuerda el límite de 3 apps activas en cuenta gratuita).
4. En **Cloudflare Zero Trust → Access → Applications**, añade tu regla `Service Auth` (con el Service Token creado) a `golf.vicentemartinvega.com` y pega el **Client ID** y **Client Secret** en la pestaña **Ajustes** de la app.
