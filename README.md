# Golf Caddy PWA

Aplicación web progresiva (PWA) autoalojada en Docker (FastAPI + SQLite + HTML/Tailwind/Vanilla JS) con contenedor dedicado **`cloudflared`** para exponerla de forma aislada y segura mediante Cloudflare Tunnel y usarla desde el iPhone con una sola mano.

---

## Arquitectura Docker y Red (`docker-compose.yml` + `.env`)

Sigue exactamente el mismo patrón aislado que otros proyectos del servidor:
- **Servicio `golf-caddy` (`golf-caddy-app`):** API FastAPI + frontend estático + base de datos SQLite persistente en `./data/golf.db` (sin necesidad de contenedor MariaDB/Postgres aparte ni credenciales de BD). Enlazado por defecto a `127.0.0.1:8095` para no exponer puertos directamente a Internet.
- **Servicio `cloudflared` (`golf-caddy-tunnel`):** Contenedor exclusivo del túnel de Golf Caddy bajo el perfil `public`, conectado únicamente a la red privada `frontend` del proyecto.
- **Archivo `.env`:** Excluido de Git (`.gitignore`), donde configuras `BIND_IP`, `APP_PORT` y `CLOUDFLARE_TUNNEL_TOKEN`.

---

## Campos precargados (Amarillas)

1. **El Encín Golf (Amarillas)** — Par 72 · 6.453 m · Slope 131 · CR 71.7
2. **Golf Santander (Amarillas)** — Par 72 · 5.807 m · Slope 138 · CR 71.3
3. **Centro Nacional de Golf (Amarillas)** — Par 72 · 5.632 m · Slope 127 · CR 69.2
4. **El Robledal Golf (Amarillas)** — Par 71 · 5.645 m · Slope 129 · CR 68.8
5. **Olivar de la Hinojosa (Amarillas)** — Par 72 · 5.963 m · Slope 130 · CR 71.5
6. **Negralejo Golf - Campo Largo (Amarillas)** — Par 58 (18h) · 2.630 m · Slope 71 · CR 54.6
7. **Navarrevisca - Las Eras (Amarillas, 9h x2)** — Par 56 (18h, doble vuelta) · 2.942 m · Slope 98 · CR 59.6

---

## 1. Configuración paso a paso (`.env` + Cloudflare Zero Trust)

### Paso 1: Sincronizar el ZIP en tu repositorio
```bash
/ruta/a/tu/repo/scripts/sync_from_zip.sh ~/Downloads/golf-caddy-pwa-v15.zip /ruta/a/tu/repo \
  --commit "feat(v15): add isolated cloudflared tunnel service and .env configuration" \
  --push
```

### Paso 2: Crear el túnel exclusivo en Cloudflare Zero Trust
1. Entra en **Cloudflare Zero Trust → Networks → Tunnels → Create a tunnel** (`Cloudflared`).
2. Nómbralo por ejemplo `golf-caddy` y copia el **Token** (`eyJhIjoi...`).
3. En la pestaña **Public Hostname** del túnel, añade tu subdominio (ej. `golf.vicentemartinvega.com`):
   - **Service Type:** `HTTP`
   - **URL:** `golf-caddy:8000` *(importante: como `cloudflared` corre dentro de la red interna `frontend` del mismo `docker-compose.yml`, apunta al nombre del servicio `golf-caddy` y puerto interno `8000`, NO a `localhost`)*.
4. *(Opcional recomendado)* Protege `golf.vicentemartinvega.com` con una aplicación en **Cloudflare Access** (con regla *Bypass* opcional para `/manifest.json` y `/sw.js` para que iOS siempre lea el manifest sin redirección 302).

### Paso 3: Configurar `.env` y levantar los contenedores
```bash
cd /ruta/a/tu/repo
cp .env.example .env
nano .env   # Pega tu CLOUDFLARE_TUNNEL_TOKEN=...
./deploy.sh
```
`./deploy.sh` detecta automáticamente que `CLOUDFLARE_TUNNEL_TOKEN` tiene valor en `.env` y levanta tanto `golf-caddy-app` como `golf-caddy-tunnel` (`docker compose --profile public up -d --build`).

---

## 2. Cómo instalar y desplegar la PWA en el iPhone

En iOS las PWA se instalan desde **Safari**:

1. Abre **Safari** en tu iPhone y entra en tu URL HTTPS (`https://golf.vicentemartinvega.com`).
2. Si tienes Cloudflare Access activo, autentícate en Safari hasta ver la pantalla principal de **Golf Caddy**.
3. Pulsa el icono **Compartir** (barra inferior de Safari) → **«Añadir a pantalla de inicio»** → **Añadir**.
4. Abre la app desde el icono **GolfCaddy** de tu pantalla de inicio (funcionará a pantalla completa sin barras de Safari).
5. La primera vez que pulses `1. Marcar salida GPS`, concede permiso de ubicación **«Permitir al usar la app»** con **Ubicación exacta** activada (requiere HTTPS, que ya proporciona el túnel).

---

## Continuar con nuevas iteraciones

El prompt maestro autocontenido para abrir futuras iteraciones con el ZIP está guardado en `docs/NEXT_ITERATION_PROMPT.md`.
