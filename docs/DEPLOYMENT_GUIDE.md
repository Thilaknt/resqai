# ResQ AI — Deployment & Build Guide

## 1. Architecture Overview & Network Requirements

ResQ AI is designed for mission-critical disaster management and emergency dispatch. In real-world operational scenarios:
- **Citizens** report emergencies using cellular mobile data (e.g., Jio, Airtel, Vi).
- **Incident Administrators** coordinate from command centers using enterprise Wi-Fi or broadband.
- **Fire & Rescue and Medical Emergency Services** receive automated dispatches while in transit via 4G/5G mobile connections.
- **Ordinary Responders** (strictly one authorized responder: `+917760589665`) receive situational alerts on their mobile devices over cellular networks.

Because all operational actors operate on independent networks, **a production deployment requires a publicly reachable HTTPS endpoint**. Connecting via private RFC 1918 LAN addresses (e.g., `10.x.x.x`, `192.168.x.x`) is only appropriate for local bench-testing where all devices are physically joined to the same Wi-Fi subnet.

---

## 2. Backend Production Deployment

The primary ResQ AI backend is packaged with a production-grade multi-stage Docker container and Caddy reverse proxy providing automated TLS certificates via Let's Encrypt.

### 2.1 Deployment Stack Components
- **Primary Backend Container (`backend/Dockerfile`)**: Node.js 20 Alpine, running with non-root security privileges, persistent storage mounted at `/app/data`, and integrated container health checks probing `/health`.
- **Caddy Reverse Proxy (`backend/Caddyfile`)**: Automatically negotiates and renews Let's Encrypt SSL/TLS certificates, applies modern HTTP security headers (HSTS, nosniff, frame protection), and proxies `/api/*` and `/health` to the Express backend.
- **Docker Compose (`backend/docker-compose.yml`)**: Coordinates the backend service, persistent volume bindings, and Caddy proxy.

### 2.2 Server Requirements
- **OS**: Ubuntu 22.04 LTS / Debian 12 / Any standard Linux distribution with Docker installed.
- **Ports**: Inbound `80` (HTTP challenge) and `443` (HTTPS traffic) open on cloud firewall / security group.
- **DNS**: A public domain or subdomain (e.g., `api.resq-ai.org`) pointing via `A` record to your server's public IP address.

### 2.3 Quick Cloud VPS Deployment (Docker Compose)

1. **Clone repository onto the target server**:
   ```bash
   git clone <REPO_URL> /opt/rapid-response-system
   cd /opt/rapid-response-system/backend
   ```

2. **Configure production environment variables** (`backend/.env`):
   ```env
   NODE_ENV=production
   PORT=3000
   PUBLIC_DOMAIN=api.resq-ai.org
   GEMINI_API_KEY=your_gemini_api_key
   FAST2SMS_API_KEY=your_fast2sms_api_key
   AUTHORIZED_TEST_RESPONDER_PHONE=7760589665
   EMERGENCY_SMS_GATEWAY=+917760589665
   # Optional: Raw JSON string of Firebase Service Account for container environments
   FIREBASE_SERVICE_ACCOUNT_JSON={"type":"service_account",...}
   ```

3. **Start the production stack**:
   ```bash
   docker compose up -d --build
   ```

4. **Verify deployment & health check**:
   ```bash
   curl -I https://api.resq-ai.org/health
   # Expected: HTTP/2 200 OK
   ```

### 2.4 Cloud PaaS Deployment (Render / Railway / Fly.io)
If deploying directly to container PaaS providers:
1. Connect the `backend/` directory as the deployment root.
2. Select Docker build (`Dockerfile`).
3. Set environment variables:
   - `PORT=3000`
   - `GEMINI_API_KEY=...`
   - `FAST2SMS_API_KEY=...`
   - `AUTHORIZED_TEST_RESPONDER_PHONE=7760589665`
   - `EMERGENCY_SMS_GATEWAY=+917760589665`
   - `FIREBASE_SERVICE_ACCOUNT_JSON={"type":"service_account",...}`
4. Add a persistent disk mounted at `/app/data` to ensure incident ledgers and device tokens survive container reboots.
5. PaaS provides a public HTTPS domain (e.g., `https://resq-backend.onrender.com`).

---

## 3. Mobile Build Pipeline (`build_android.ps1`)

ResQ AI includes a strict, automated Android build pipeline located at:
`mobile/mobile_app/scripts/build_android.ps1`

### 3.1 Build Parameters

| Parameter | Type | Allowed Values | Default | Purpose |
| :--- | :--- | :--- | :--- | :--- |
| `-BuildMode` | String | `release`, `debug` | `release` | Flutter build mode |
| `-TargetEnvironment` | String | `production`, `lan` | `production` | Strict environment guard |
| `-ExpressApiUrl` | String | URL | From `.env` | Express API endpoint |
| `-SihApiUrl` | String | URL | From `.env` | Auxiliary/FastAPI endpoint |
| `-AllowLanHttp` | Switch/String | `true`, `false` | `false` | Permits private LAN HTTP |
| `-SkipTests` | Switch | Flag | Off | Skip automated test suite |
| `-SkipAnalyze` | Switch | Flag | Off | Skip static analysis |

### 3.2 Strict Production Build Guard
When building with `-TargetEnvironment production` (or `-BuildMode release` by default):
- The pipeline **strictly enforces genuine public HTTPS URLs** (`https://...`).
- RFC 1918 private subnets (`10.x.x.x`, `192.168.x.x`, `172.16-31.x.x`), loopback addresses (`127.0.0.1`, `localhost`), and plaintext HTTP are **rejected at compile-time**.
- If private addresses are detected, the build **aborts immediately** to prevent distributing broken release APKs.
- Target artifact: `mobile/mobile_app/build_artifacts/resq_ai_release.apk`.

### 3.3 Explicit Local LAN Testing Builds
For isolated bench-testing on a local Wi-Fi router where all test devices and the development laptop share the same subnet:
- Execute with `-TargetEnvironment lan` and `-AllowLanHttp true`.
- Target artifact is explicitly labeled: `resq_ai_lan_testing.apk`.
- This ensures local test builds are never confused with production releases.

---

## 4. Build Commands

### 4.1 Production Release Build (Public HTTPS Cloud Backend)
Run this command once the backend is running on your public HTTPS domain:
```powershell
powershell -ExecutionPolicy Bypass -File mobile/mobile_app/scripts/build_android.ps1 `
  -BuildMode release `
  -TargetEnvironment production `
  -ExpressApiUrl "https://api.resq-ai.org/api" `
  -SihApiUrl "https://api.resq-ai.org/api" `
  -AllowLanHttp "false"
```
Output:
- APK: `mobile/mobile_app/build_artifacts/resq_ai_release.apk`
- AAB: `mobile/mobile_app/build_artifacts/resq_ai_release.aab`
- Manifest: `mobile/mobile_app/build_artifacts/build_manifest.json`

### 4.2 Local LAN Testing Build (Development Wi-Fi Subnet)
Run this command to build an APK for local Wi-Fi bench-testing:
```powershell
powershell -ExecutionPolicy Bypass -File mobile/mobile_app/scripts/build_android.ps1 `
  -BuildMode release `
  -TargetEnvironment lan `
  -ExpressApiUrl "http://10.162.170.239:3000/api" `
  -SihApiUrl "http://10.162.170.239:8000/api" `
  -AllowLanHttp "true"
```
Output:
- APK: `mobile/mobile_app/build_artifacts/resq_ai_lan_testing.apk`
- Manifest: `mobile/mobile_app/build_artifacts/build_manifest.json`

---

## 5. Verification & Acceptance Testing

Before distributing any build, run the automated verification suite:

1. **Static Analysis**:
   ```powershell
   cd mobile/mobile_app
   flutter analyze
   ```
2. **Acceptance Test Suites**:
   ```powershell
   flutter test test/sms_permission_and_play_protect_regression_test.dart test/phase8_complete_emergency_pipeline_test.dart test/gis_operational_map_test.dart
   ```
3. **Backend Pipeline Verification**:
   ```powershell
   cd backend
   node test_phase8_incident_pipeline.js
   ```
