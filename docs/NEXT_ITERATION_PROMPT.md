# Prompt Maestro para Continuar Iteraciones (GolfCaddy iOS)

Copia y pega el siguiente prompt en una nueva conversación adjuntando el último archivo ZIP del proyecto (`golf-caddy-ios-vX.zip`):

---

```markdown
Vamos a continuar con el desarrollo iterativo de **GolfCaddy iOS**, una aplicación nativa en SwiftUI (`iOS 17+`) generada mediante XcodeGen (`project.yml`) y compilada gratuitamente mediante GitHub Actions (`GolfCaddy-unsigned.ipa`) para instalar en iPhone con SideStore.

### Contexto y reglas obligatorias
1. **Fuente de verdad:** Lee toda la arquitectura, modelos, intents de Siri, cliente HTTP y vistas desde el archivo ZIP adjunto (`golf-caddy-ios-vX.zip`), revisando `README.md`, `docs/ITERATIONS.md`, `project.yml`, `.github/workflows/build-ipa.yml` y los archivos dentro de `GolfCaddy/`.
2. **Reglas técnicas vigentes (no romper):**
   - **Sin firma en CI:** Mantener `CODE_SIGNING_ALLOWED=NO` en `project.yml` y `.github/workflows/build-ipa.yml` para que GitHub Actions empaquete `GolfCaddy-unsigned.ipa` sin certificados de pago y SideStore lo firme con el Apple ID gratuito.
   - **Siri (`AppIntents`):** Mantener y ampliar los intents de voz (`StartGolfMeasurementIntent`, `StopGolfMeasurementIntent`, `AddGolfShotIntent`, `AddFairwayOrRoughShotIntent`, `CloseGolfHoleIntent`) con `GolfCaddyShortcuts`.
   - **Cloudflare Access:** Mantener tanto el soporte de Service Token (`CF-Access-Client-Id` / `CF-Access-Client-Secret` en Keychain) como el login web OTP (`CloudflareLoginSheet` capturando `CF_Authorization`) y la cola offline persistente en disco.
   - **Compatibilidad API:** Mantener compatibilidad exacta con los endpoints del backend `golf-caddy-pwa` (`/api/health`, `/api/courses`, `/api/rounds`, `/api/rounds/{id}`, `/api/rounds/{id}/shots`, `/api/rounds/{id}/holes/{hole_number}`, `/api/stats`).
3. **Entregables obligatorios:**
   - Entregar siempre el **ZIP autocontenido** incrementando versión (`golf-caddy-ios-v2.zip`, etc.) con `README.md`, `docs/ITERATIONS.md` y `docs/NEXT_ITERATION_PROMPT.md` actualizados, junto con el comando `./scripts/sync_from_zip.sh`.

### Objetivo de esta nueva iteración:
[ESCRIBE AQUÍ LO QUE QUIERES AÑADIR O MODIFICAR EN ESTA ITERACIÓN]
```
