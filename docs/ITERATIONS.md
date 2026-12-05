# Registro de Iteraciones y Decisiones de Diseño

---

## Iteración 11 — Tarjetas reales verificadas de los 7 campos desde Amarillas (`v8`)
- **Qué se hizo:** Se cargaron en `DEFAULT_COURSES` las tarjetas reales verificadas de los 7 campos desde Amarillas.

---

## Iteración 12 — Salida en calle (Driver), solo tiros Buenos/Malos y Penalizaciones (`v9`)
- **Qué se hizo:**
  1. **Salida en calle (`fairway_hit`):** Aparece exclusivamente cuando se selecciona `Dr`.
  2. **Solo tiros Buenos vs Malos:** Los **Buenos** guardan distancia y alimentan medias; los **Malos** ignoran distancia y suman golpe.
  3. **Penalizaciones:** Selector `0`, `+1`, `+2` en cada golpe y en el cierre de hoyo.

---

## Iteración 13 — Modo Híbrido: Registro Golpe a Golpe o Tarjeta Rápida Hoyo a Hoyo (`v10`)
- **Qué se hizo:**
  1. **Selector directo de Golpes Totales en el cierre de hoyo** y **salida en calle (Driver)** en Par 4/5.
  2. **GIR automático** recalculado en modo rápido.

---

## Iteración 14 — Modo Híbrido + Service Worker PWA (`v12`)
- **Qué se hizo:** Se conservó el modo híbrido y el Service Worker PWA sin capas extra de autenticación interna.

---

## Iteración 15 — Servicio `cloudflared` aislado en `docker-compose.yml` + `.env.example` (`v13`)
- **Qué se hizo:**
  1. Se añadió el servicio `cloudflared` (`cloudflare/cloudflared:latest`, perfil `public`, `no-new-privileges:true`, red privada `frontend`) en `docker-compose.yml` siguiendo el mismo patrón aislado de `storia-journal`.
  2. Se añadió `.env.example` con `BIND_IP`, `APP_PORT`, `TZ`, `DB_PATH` y `CLOUDFLARE_TUNNEL_TOKEN`.
  3. Se actualizó `deploy.sh` para crear `.env` si no existe, cargarlo y habilitar automáticamente `--profile public` cuando `CLOUDFLARE_TUNNEL_TOKEN` está definido.

---

## Iteración 16 — Limpieza automática de contenedores heredados en `deploy.sh` (`v14`)
- **Qué se hizo:**
  1. Se incorporó en `deploy.sh` la comprobación de los contenedores `golf-caddy-app` y `golf-caddy-tunnel` antes de `docker compose up`: si existen y pertenecen a un `com.docker.compose.project` distinto de `golf-caddy`, se eliminan automáticamente (`docker rm -f`) preservando `./data/golf.db`.

---

## Iteración 17 — Healthcheck y llamadas API contra `BIND_IP` real en `deploy.sh` (`v15`)
- **Qué se hizo:**
  1. Se actualizó `deploy.sh` para comprobar `/api/health` y ejecutar `--remove` / `--list` contra `${BIND_IP}` (con fallback a `127.0.0.1` si `BIND_IP=0.0.0.0`) y `--noproxy '*'`, evitando falsos negativos cuando el contenedor se enlaza a una IP LAN específica (ej. `192.168.1.195`).

---

## Iteración 18 — Sincronización de versión con GolfCaddy iOS v2 (`v16`)
- **Qué se hizo:**
  1. Sincronización de versión y documentación con `golf-caddy-ios-v2.zip` manteniendo intactos el contrato API (`/api/health`, `/api/courses`, `/api/rounds`, `/api/rounds/{id}`, `/api/rounds/{id}/shots`, `/api/rounds/{id}/holes/{hole_number}`, `/api/stats`), las tarjetas reales de campos y el despliegue Docker + `cloudflared`.

---

## Iteración 19 — Sincronización de versión con GolfCaddy iOS v3 (`v17`)
- **Qué se hizo:**
  1. Sincronización de versión y documentación con `golf-caddy-ios-v3.zip` manteniendo sin cambios funcionales el backend FastAPI, SQLite, frontend PWA y despliegue Docker + `cloudflared` (ya compatibilizados con los endpoints `/api/rounds/{id}/shots`, `/api/rounds/{id}/holes/{hole_number}`, `/api/rounds/{id}/close`, `/api/rounds/{id}/reopen`, `/api/rounds/{id}` y `/api/stats`).
