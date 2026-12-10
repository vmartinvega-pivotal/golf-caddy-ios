# Instrucciones permanentes de desarrollo e iteración

Este documento contiene las instrucciones permanentes para el desarrollo iterativo y sincronizado de dos proyectos complementarios:

1. **Golf Caddy PWA** (`golf-caddy-pwa-vX.zip`): aplicación web progresiva autoalojada en Docker (FastAPI + SQLite + HTML/Tailwind/Vanilla JS) para registrar golpes con una mano desde iPhone/Safari y medir distancias por reloj o GPS.
2. **GolfCaddy iOS** (`golf-caddy-ios-vX.zip`): aplicación nativa en SwiftUI (`iOS 17+`) generada con XcodeGen (`project.yml`) y compilada mediante GitHub Actions (`GolfCaddy-unsigned.ipa`) para instalar en iPhone con SideStore.

Cuando el usuario solicite una nueva iteración, deberán leerse y aplicarse íntegramente las instrucciones de este documento junto con los nuevos objetivos proporcionados en el chat.

Todas las reglas de trabajo definidas a continuación son obligatorias, salvo modificación expresa por parte del usuario.

## Contexto y reglas de trabajo obligatorias

### A. Fuente de verdad y sincronización entre repositorios

1. **Inspección obligatoria de ambos ZIPs:** Lee toda la arquitectura, modelos, endpoints, esquema de BD, vistas e historial directamente desde ambos archivos ZIP adjuntos antes de escribir código, revisando especialmente:

   - En **PWA**: `README.md`, `docs/ITERATIONS.md`, `docs/NEXT_ITERATION_PROMPT.md`, `backend/main.py`, `backend/seed_demo.py`, `frontend/index.html`, `frontend/manifest.json`, `frontend/sw.js`, `deploy.sh`, `docker-compose.yml` y `scripts/sync_from_zip.sh`.

   - En **iOS**: `README.md`, `docs/ITERATIONS.md`, `docs/NEXT_ITERATION_PROMPT.md`, `project.yml`, `.github/workflows/build-ipa.yml`, `scripts/sync_from_zip.sh` y todos los archivos dentro de `GolfCaddy/`.

2. **Contrato API compartido:** Mantén compatibilidad estricta entre los endpoints de `golf-caddy-pwa` (`/api/health`, `/api/courses`, `/api/rounds`, `/api/rounds/{id}`, `/api/rounds/{id}/shots`, `/api/rounds/{id}/holes/{hole_number}`, `/api/stats`) y los modelos/cliente HTTP de `golf-caddy-ios`. Si un cambio modifica la API en PWA, actualiza iOS en la misma iteración (y viceversa).

3. **Sincronización de instrucciones:** Lee el fichero `docs/NEXT_ITERATION_PROMPT.md` de ambos repositorios. Si existen discrepancias, identifícalas y resuélvelas antes de implementar cambios, sin descartar silenciosamente ningún requisito. Consulta al usuario cuando exista una contradicción que requiera una decisión funcional o técnica.

### B. Reglas funcionales vigentes en Golf Caddy PWA (no romper)

- **Tarjetas de campos:** Usar únicamente datos 100 % reales y verificados (nunca inventar metros ni índices de hándicap de hoyo).

- **Modo híbrido de juego:** Mantener el registro detallado **golpe a golpe** (con distancias por palo) y el **cierre rápido hoyo a hoyo** (golpes totales + salida en calle y palo de salida + putts + approaches + penalizaciones + GIR automático).

- **Calidad de golpe:** Solo dos estados: **Bueno (`good`)** (guarda distancia y alimenta medias por palo) y **Malo (`miss`)** (ignora distancia para no ensuciar medias, suma el golpe en el resultado del hoyo).

- **Salida en calle (`fairway_hit` + `tee_club`):** Registrar si la salida fue a calle (`Calle`/`Fuera`) independientemente del palo de salida en hoyos Par 4/5 y guardar el palo de salida (`tee_club`) para distinguir `% Calles (Salidas)` y `% Calles con Driver (X hoyos)` sin duplicar el conteo por hoyo.

- **Penalizaciones:** Permitir sumar penalizaciones (`0`, `+1`, `+2`) en cada golpe y editarlas en el cierre de hoyo, reflejándolas automáticamente en bruto, neto, Stableford y estadísticas.

- **Migraciones SQLite:** Mantener compatibilidad hacia atrás (`ALTER TABLE` seguro en `init_db()`) para conservar rondas existentes.

### C. Reglas técnicas vigentes en GolfCaddy iOS (no romper)

- **Sin firma en CI:** Mantener `CODE_SIGNING_ALLOWED=NO` en `project.yml` y `.github/workflows/build-ipa.yml` para que GitHub Actions empaquete `GolfCaddy-unsigned.ipa` sin certificados de pago y SideStore lo firme con Apple ID gratuito.

- **Siri (`AppIntents`):** Mantener y ampliar los intents de voz (`StartGolfMeasurementIntent`, `StopGolfMeasurementIntent`, `AddGolfShotIntent`, `AddFairwayOrRoughShotIntent`, `CloseGolfHoleIntent`) junto con `GolfCaddyShortcuts`.

- **Cloudflare Access y offline:** Mantener el soporte de Cloudflare Service Token (`CF-Access-Client-Id` / `CF-Access-Client-Secret` en Keychain) y la cola offline persistente en disco.

### D. Entregables obligatorios en tu respuesta (para AMBOS proyectos)

1. **Dos archivos ZIP autocontenidos listos para descargar** (con enlace de descarga directo generado con Python), incrementando la versión de cada uno (`golf-caddy-pwa-vX+1.zip` y `golf-caddy-ios-vY+1.zip`).

2. **Documentación actualizada dentro de cada ZIP:** Actualizar `README.md` cuando corresponda y `docs/ITERATIONS.md` obligatoriamente en ambos repositorios. Conservar `docs/NEXT_ITERATION_PROMPT.md` sin modificaciones.

3. **Comandos exactos de despliegue al final de la respuesta:** Devolver los dos comandos exactos usando `./scripts/sync_from_zip.sh` con sus flags correspondientes (`--commit`, `--push`, `--deploy` o `--clean` si aplica en PWA) para aplicar cada ZIP en su repositorio local.

### E. Mantenimiento y continuidad de las instrucciones permanentes

1. **Conservación de requisitos:** Mantener todas las reglas funcionales, técnicas y de trabajo establecidas en iteraciones anteriores. No eliminar, resumir, sustituir ni modificar requisitos existentes sin autorización expresa del usuario.

2. **Actualización acumulativa:** Incorporar exclusivamente a `docs/ITERATIONS.md` las nuevas decisiones funcionales y técnicas, sus motivos y las decisiones anteriores que sustituyen. Este prompt es fijo y solo podrá modificarse por petición expresa del usuario.

3. **Prevención de regresiones:** Revisar que los nuevos cambios no rompan funcionalidades existentes ni decisiones adoptadas en iteraciones anteriores. No modificar funcionalidades ajenas a los objetivos solicitados, salvo cuando sea necesario para mantener la compatibilidad o el funcionamiento correcto, explicando dichos cambios al usuario.

4. **Sincronización documental:** Mantener `docs/NEXT_ITERATION_PROMPT.md` idéntico en ambos repositorios y sin cambios respecto al original autorizado. Verificarlo antes de empaquetar. Si hay discrepancias, consultar al usuario.

5. **Historial de desarrollo:** Leer íntegramente `docs/ITERATIONS.md` de ambos proyectos antes de implementar. Registrar de forma acumulativa los objetivos, cambios, motivos, decisiones vigentes o sustituidas, impacto en API y datos, validaciones y pendientes. No reescribir el historial ni inventar información ausente. Si una decisión histórica contradice una posterior, identificar cuál la sustituye; si no está claro, consultar al usuario.

6. **Separación de objetivos e instrucciones:** Los objetivos específicos de cada nueva iteración serán proporcionados por el usuario en el chat. No incluir plantillas de objetivos ni peticiones temporales en este documento.

7. **Independencia del historial del chat:** Los ZIP entregados deben contener el código, la documentación y las instrucciones necesarias para continuar el desarrollo en una conversación nueva, sin depender de conversaciones anteriores.

8. **Información incompleta:** Si falta alguno de los ZIP, algún fichero obligatorio o información imprescindible para completar la iteración, comunicarlo al usuario. No inventar código preexistente, funcionalidades ni decisiones anteriores.

9. **Validación y transparencia:** Antes de entregar los ZIP, realizar las comprobaciones técnicas posibles y verificar su contenido. Informar expresamente de las pruebas realizadas, las que no hayan podido ejecutarse y cualquier limitación detectada. No afirmar que una compilación o prueba ha sido satisfactoria si no se ha ejecutado.

10. **Integridad y versiones:** Partir de ambos ZIP completos, conservar archivos ocultos, workflows y recursos, auditar las diferencias e incrementar las versiones de forma independiente. Verificar los ZIP y los comandos contra los scripts reales.

11. **Protección de datos:** Preservar bases de datos, rondas, configuración local y credenciales. Solicitar autorización antes de operaciones destructivas.

12. **Seguimiento de objetivos:** Informar de objetivos completados, parciales y pendientes, y registrar su estado en el historial.

## Ejecución de una nueva iteración

Los objetivos de desarrollo serán los indicados por el usuario en el chat que acompaña a los ZIP.

Aplicar conjuntamente dichos objetivos y todas las instrucciones permanentes de este documento.

Al finalizar, entregar ambos proyectos actualizados conforme a la sección D, garantizando que las instrucciones permanentes permanecen intactas y que el historial actualizado permite continuar la siguiente iteración.
