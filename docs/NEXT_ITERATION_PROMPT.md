# Prompt Maestro para Continuar Iteraciones (Golf Caddy PWA)

Copia y pega el siguiente prompt en una nueva conversación adjuntando el último archivo ZIP del proyecto (`golf-caddy-pwa-vX.zip`) para continuar el desarrollo de forma 100 % autocontenida:

---

```markdown
Vamos a continuar con el desarrollo iterativo de **Golf Caddy PWA**, una aplicación web progresiva (PWA) autoalojada en Docker (FastAPI + SQLite + HTML/Tailwind/Vanilla JS) diseñada para registrar golpes de golf en el campo con una sola mano desde iPhone/Safari y medir distancias por reloj o GPS.

### Contexto y reglas de trabajo obligatorias
1. **Fuente de verdad del proyecto:** Lee toda la arquitectura, esquema de base de datos, tarjetas de campos verificadas e historial de decisiones directamente desde el archivo ZIP adjunto (`golf-caddy-pwa-vX.zip`), revisando especialmente:
   - `README.md`, `docs/ITERATIONS.md` y `docs/NEXT_ITERATION_PROMPT.md` (estado actual y reglas acumuladas).
   - `backend/main.py` y `backend/seed_demo.py` (API, cálculo WHS de Hándicap de Juego, Stableford, tarjetas reales desde Amarillas).
   - `frontend/index.html`, `frontend/manifest.json` y `frontend/sw.js` (interfaz móvil one-handed, modo híbrido golpe a golpe / tarjeta rápida, cola offline en `localStorage`, GPS Haversine, estadísticas).
   - `deploy.sh`, `docker-compose.yml` y `scripts/sync_from_zip.sh` (automatización de despliegue y sincronización con Git).
2. **Reglas funcionales vigentes (no romper):**
   - **Tarjetas de campos:** Solo usar datos 100 % reales y verificados (nunca inventar metros ni índices de hándicap de hoyo).
   - **Modo híbrido de juego:** Permitir tanto el registro detallado **golpe a golpe** (con distancias por palo) como el **cierre rápido hoyo a hoyo** (selector de golpes totales + salida en calle Driver + putts + approaches + penalizaciones + GIR automático).
   - **Calidad de golpe:** Solo existen dos estados: **Bueno (`good`)** (guarda distancia y alimenta las medias por palo) y **Malo (`miss`)** (ignora la distancia para no ensuciar medias, pero suma el golpe en el resultado del hoyo).
   - **Driver (`Dr`):** Mostrar el selector de salida en calle (`fairway_hit`: SÍ/NO) exclusivamente cuando el palo seleccionado es `Dr` en pantalla principal, o en el modal de cierre rápido en hoyos Par 4 / Par 5, sin duplicar el conteo por hoyo en `% Calles (Driver)`.
   - **Penalizaciones:** Permitir sumar penalizaciones (`0`, `+1`, `+2`) en cada golpe y editarlas en el cierre de hoyo, reflejándolas automáticamente en el resultado bruto, neto, Stableford y estadísticas.
   - **Migraciones SQLite:** Mantener compatibilidad hacia atrás (`ALTER TABLE` seguro en `init_db()`) para no perder rondas existentes al actualizar.
3. **Entregables obligatorios en tu respuesta:**
   - Generar y entregar siempre el **archivo ZIP autocontenido** con el proyecto completo actualizado incrementando la versión (`golf-caddy-pwa-v13.zip`, etc.), actualizando `README.md`, `docs/ITERATIONS.md` y manteniendo `docs/NEXT_ITERATION_PROMPT.md`.
   - Devolver al final el **comando exacto** usando `./scripts/sync_from_zip.sh` con su `--commit` descriptivo, `--push` y `--deploy` (o `--clean` si hay cambios estructurales que requieran reiniciar BD).

### Objetivo de esta nueva iteración:
[ESCRIBE AQUÍ LO QUE QUIERES AÑADIR O MODIFICAR EN ESTA ITERACIÓN]
```
