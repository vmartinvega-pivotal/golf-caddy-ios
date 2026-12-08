Vamos a continuar con el desarrollo iterativo y sincronizado de dos proyectos complementarios adjuntos en esta conversación:
1. **Golf Caddy PWA** (`golf-caddy-pwa-vX.zip`): aplicación web progresiva autoalojada en Docker (FastAPI + SQLite + HTML/Tailwind/Vanilla JS) para registrar golpes con una mano desde iPhone/Safari y medir distancias por reloj o GPS.
2. **GolfCaddy iOS** (`golf-caddy-ios-vX.zip`): aplicación nativa en SwiftUI (`iOS 17+`) generada con XcodeGen (`project.yml`) y compilada mediante GitHub Actions (`GolfCaddy-unsigned.ipa`) para instalar en iPhone con SideStore.

### Contexto y reglas de trabajo obligatorias

#### A. Fuente de verdad y sincronización entre repositorios
1. **Inspección obligatoria de ambos ZIPs:** Lee toda la arquitectura, modelos, endpoints, esquema de BD, vistas e historial directamente desde ambos archivos ZIP adjuntos antes de escribir código, revisando especialmente:
   - En **PWA**: `README.md`, `docs/ITERATIONS.md`, `docs/NEXT_ITERATION_PROMPT.md`, `backend/main.py`, `backend/seed_demo.py`, `frontend/index.html`, `frontend/manifest.json`, `frontend/sw.js`, `deploy.sh`, `docker-compose.yml` y `scripts/sync_from_zip.sh`.
   - En **iOS**: `README.md`, `docs/ITERATIONS.md`, `docs/NEXT_ITERATION_PROMPT.md`, `project.yml`, `.github/workflows/build-ipa.yml`, `scripts/sync_from_zip.sh` y todos los archivos dentro de `GolfCaddy/`.
2. **Contrato API compartido:** Mantén compatibilidad estricta entre los endpoints de `golf-caddy-pwa` (`/api/health`, `/api/courses`, `/api/rounds`, `/api/rounds/{id}`, `/api/rounds/{id}/shots`, `/api/rounds/{id}/holes/{hole_number}`, `/api/stats`) y los modelos/cliente HTTP de `golf-caddy-ios`. Si un cambio modifica la API en PWA, actualiza iOS en la misma iteración (y viceversa).

#### B. Reglas funcionales vigentes en Golf Caddy PWA (no romper)
- **Tarjetas de campos:** Usar únicamente datos 100 % reales y verificados (nunca inventar metros ni índices de hándicap de hoyo).
- **Modo híbrido de juego:** Mantener el registro detallado **golpe a golpe** (con distancias por palo) y el **cierre rápido hoyo a hoyo** (golpes totales + salida en calle Driver + putts + approaches + penalizaciones + GIR automático).
- **Calidad de golpe:** Solo dos estados: **Bueno (`good`)** (guarda distancia y alimenta medias por palo) y **Malo (`miss`)** (ignora distancia para no ensuciar medias, suma el golpe en el resultado del hoyo).
- **Salida en calle (`fairway_hit` + `tee_club`):** Registrar si la salida fue a calle (`Calle`/`Fuera`) independientemente del palo de salida en hoyos Par 4/5 y guardar el palo de salida (`tee_club`) para distinguir `% Calles (Salidas)` y `% Calles con Driver (X hoyos)` sin duplicar el conteo por hoyo.
- **Penalizaciones:** Permitir sumar penalizaciones (`0`, `+1`, `+2`) en cada golpe y editarlas en el cierre de hoyo, reflejándolas automáticamente en bruto, neto, Stableford y estadísticas.
- **Migraciones SQLite:** Mantener compatibilidad hacia atrás (`ALTER TABLE` seguro en `init_db()`) para conservar rondas existentes.

#### C. Reglas técnicas vigentes en GolfCaddy iOS (no romper)
- **Sin firma en CI:** Mantener `CODE_SIGNING_ALLOWED=NO` en `project.yml` y `.github/workflows/build-ipa.yml` para que GitHub Actions empaquete `GolfCaddy-unsigned.ipa` sin certificados de pago y SideStore lo firme con Apple ID gratuito.
- **Siri (`AppIntents`):** Mantener y ampliar los intents de voz (`StartGolfMeasurementIntent`, `StopGolfMeasurementIntent`, `AddGolfShotIntent`, `AddFairwayOrRoughShotIntent`, `CloseGolfHoleIntent`) junto con `GolfCaddyShortcuts`.
- **Cloudflare Access y offline:** Mantener el soporte de Cloudflare Service Token (`CF-Access-Client-Id` / `CF-Access-Client-Secret` en Keychain) y la cola offline persistente en disco.

#### D. Entregables obligatorios en tu respuesta (para AMBOS proyectos)
1. **Dos archivos ZIP autocontenidos listos para descargar** (con enlace de descarga directo generado con Python), incrementando la versión de cada uno (`golf-caddy-pwa-vX+1.zip` y `golf-caddy-ios-vY+1.zip`).
2. **Documentación actualizada dentro de cada ZIP:** Actualizar `README.md`, `docs/ITERATIONS.md` (registrando los cambios de esta iteración) y `docs/NEXT_ITERATION_PROMPT.md` en ambos repositorios.
3. **Comandos exactos de despliegue al final de la respuesta:** Devolver los dos comandos exactos usando `./scripts/sync_from_zip.sh` con sus flags correspondientes (`--commit`, `--push`, `--deploy` o `--clean` si aplica en PWA) para aplicar cada ZIP en su repositorio local.

---

### Objetivos de esta nueva iteración:

**En Golf Caddy PWA:**
- [Añade aquí los cambios de PWA, o escribe "Sin cambios funcionales en PWA salvo sincronización si aplica"]

**En GolfCaddy iOS:**
- [Añade aquí cualquier otro cambio para iOS. Por favor al final dame los dos zips autocontenidos para poder descargarlos y ademas los comandos para sincronizar en el formato ./scripts/sync_from_zip.sh /mnt/c/Users/vegav/Downloads/<fichero zip> . --commit <message> --push]
