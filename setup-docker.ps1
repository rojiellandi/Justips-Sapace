# ============================================================
# Setup Cloudflare Tunnel via Docker
# PowerShell Script (Windows)
# ============================================================

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "  Cloudflare Tunnel Setup - DOCKER MODE " -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "  Semua proses via Docker, tanpa install cloudflared lokal"
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

# Cek Docker
if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    Write-Host "[ERROR] Docker tidak ditemukan. Install Docker Desktop dulu." -ForegroundColor Red
    exit 1
}

Write-Host "[OK] Docker tersedia" -ForegroundColor Green

# Setup directory untuk credentials
$cfDir = "$PWD\cloudflared"
if (-not (Test-Path $cfDir)) {
    New-Item -ItemType Directory -Path $cfDir -Force | Out-Null
}
$cfDirContainer = "/home/nonroot/.cloudflared"

Write-Host ""

# Step 1: Login
Write-Host "========================================" -ForegroundColor Yellow
Write-Host "STEP 1/3: Login ke Cloudflare" -ForegroundColor Yellow
Write-Host "========================================" -ForegroundColor Yellow
Write-Host ""
Write-Host "Browser akan terbuka. Login dengan akun Cloudflare Anda."
Write-Host "Setelah login sukses, balik ke sini dan tekan ENTER."
Write-Host ""

docker run --rm -it -v "${cfDir}:${cfDirContainer}" cloudflare/cloudflared tunnel login
if ($LASTEXITCODE -ne 0) {
    Write-Host "[ERROR] Login gagal. Coba ulang." -ForegroundColor Red
    exit 1
}
if (-not (Test-Path "$cfDir\cert.pem")) {
    Write-Host "[ERROR] File cert.pem tidak ditemukan. Login mungkin gagal." -ForegroundColor Red
    Write-Host "Coba manual: docker run --rm -it -v ${cfDir}:${cfDirContainer} cloudflare/cloudflared tunnel login"
    exit 1
}
Write-Host "[OK] Login berhasil!" -ForegroundColor Green

Write-Host ""

# Step 2: Create tunnel
$tunnelName = "jastip-tunnel"
Write-Host "========================================" -ForegroundColor Yellow
Write-Host "STEP 2/3: Membuat tunnel '$tunnelName'" -ForegroundColor Yellow
Write-Host "========================================" -ForegroundColor Yellow
Write-Host ""

# Cek apakah tunnel sudah ada
$existingTunnel = docker run --rm -v "${cfDir}:${cfDirContainer}" cloudflare/cloudflared tunnel list 2>$null
$tunnelExists = $LASTEXITCODE -eq 0 -and ($existingTunnel -match $tunnelName)

if ($tunnelExists) {
    Write-Host "[INFO] Tunnel '$tunnelName' sudah ada, melewati..." -ForegroundColor Yellow
} else {
    docker run --rm -it -v "${cfDir}:${cfDirContainer}" cloudflare/cloudflared tunnel create $tunnelName
    if ($LASTEXITCODE -ne 0) {
        Write-Host "[ERROR] Gagal membuat tunnel." -ForegroundColor Red
        exit 1
    }
}

# Rename credential file: <uuid>.json -> <tunnel-name>.json
$uuidJson = Get-ChildItem "$cfDir\*.json" | Where-Object { $_.Name -ne "cert.json" } | Select-Object -First 1
if ($uuidJson -and $uuidJson.Name -ne "$tunnelName.json") {
    Copy-Item $uuidJson.FullName "$cfDir\$tunnelName.json" -Force
    Write-Host "[INFO] Credential file disalin: $($uuidJson.Name) -> $tunnelName.json" -ForegroundColor Yellow
}

Write-Host "[OK] Tunnel '$tunnelName' siap!" -ForegroundColor Green

Write-Host ""

# Step 3: Verifikasi
Write-Host "========================================" -ForegroundColor Yellow
Write-Host "STEP 3/3: Verifikasi" -ForegroundColor Yellow
Write-Host "========================================" -ForegroundColor Yellow
Write-Host ""

$credFile = Get-ChildItem "$cfDir\*.json" | Where-Object { $_.Name -ne "cert.json" } | Select-Object -First 1
if ($credFile) {
    Write-Host "[OK] File credential ditemukan: $($credFile.Name)" -ForegroundColor Green
} else {
    Write-Host "[ERROR] File credential tidak ditemukan di $cfDir" -ForegroundColor Red
    exit 1
}

# Konfirmasi isi directory
Write-Host ""
Write-Host "Isi folder cloudflared/:"
Get-ChildItem $cfDir | ForEach-Object { Write-Host "  - $($_.Name)" }

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "  SETUP SELESAI!" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Langkah selanjutnya:" -ForegroundColor Yellow
Write-Host ""
Write-Host "  1. Buka https://one.dash.cloudflare.com" -ForegroundColor White
Write-Host "     Masuk ke Networks > Tunnels > klik '$tunnelName'" -ForegroundColor White
Write-Host ""
Write-Host "  2. Tambah Public Hostname:" -ForegroundColor White
Write-Host "     - Subdomain: db-jastip (atau terserah)" -ForegroundColor White
Write-Host "     - Domain: pilih domain kamu" -ForegroundColor White
Write-Host "     - Type: HTTP" -ForegroundColor White
Write-Host "     - URL: http://pgadmin:80" -ForegroundColor White
Write-Host ""
Write-Host "  3. Jalankan aplikasi:" -ForegroundColor White
Write-Host "     docker compose up -d" -ForegroundColor Green
Write-Host ""
Write-Host "  Tim bisa akses di: https://db-jastip.[domain].com" -ForegroundColor Green
Write-Host "  Login pgAdmin: admin@jastip.app / admin123" -ForegroundColor Green
