#!/bin/bash
# ============================================================
# Setup Cloudflare Tunnel via Docker
# Bash Script (Linux / macOS / WSL)
# ============================================================

set -e

CYAN='\033[0;36m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

echo -e "${CYAN}========================================${NC}"
echo -e "${CYAN}  Cloudflare Tunnel Setup - DOCKER MODE${NC}"
echo -e "${CYAN}========================================${NC}"
echo -e "${CYAN}  Semua proses via Docker${NC}"
echo -e "${CYAN}========================================${NC}"
echo ""

# Cek Docker
if ! command -v docker &> /dev/null; then
    echo -e "${RED}[ERROR] Docker tidak ditemukan.${NC}"
    exit 1
fi
echo -e "${GREEN}[OK] Docker tersedia${NC}"

# Setup directory
CF_DIR="$(pwd)/cloudflared"
mkdir -p "$CF_DIR"
CF_DIR_CONT="/home/nonroot/.cloudflared"
TUNNEL_NAME="jastip-tunnel"

echo ""

# Step 1: Login
echo -e "${YELLOW}========================================${NC}"
echo -e "${YELLOW}STEP 1/3: Login ke Cloudflare${NC}"
echo -e "${YELLOW}========================================${NC}"
echo ""
echo -e "Browser akan terbuka. Login dengan akun Cloudflare Anda."
echo -e "Setelah login sukses, balik ke sini dan tekan ENTER."
echo ""

docker run --rm -it -v "${CF_DIR}:${CF_DIR_CONT}" cloudflare/cloudflared tunnel login

if [ ! -f "$CF_DIR/cert.pem" ]; then
    echo -e "${RED}[ERROR] cert.pem tidak ditemukan. Login gagal.${NC}"
    echo "Coba manual: docker run --rm -it -v ${CF_DIR}:${CF_DIR_CONT} cloudflare/cloudflared tunnel login"
    exit 1
fi
echo -e "${GREEN}[OK] Login berhasil!${NC}"
echo ""

# Step 2: Create tunnel
echo -e "${YELLOW}========================================${NC}"
echo -e "${YELLOW}STEP 2/3: Membuat tunnel '$TUNNEL_NAME'${NC}"
echo -e "${YELLOW}========================================${NC}"
echo ""

if docker run --rm -v "${CF_DIR}:${CF_DIR_CONT}" cloudflare/cloudflared tunnel list 2>/dev/null | grep -q "$TUNNEL_NAME"; then
    echo -e "${YELLOW}[INFO] Tunnel '$TUNNEL_NAME' sudah ada${NC}"
else
    docker run --rm -it -v "${CF_DIR}:${CF_DIR_CONT}" cloudflare/cloudflared tunnel create "$TUNNEL_NAME"
fi

# Copy credential file: <uuid>.json -> <tunnel-name>.json
UUID_JSON=$(ls "$CF_DIR"/*.json 2>/dev/null | grep -v cert.json | head -1)
if [ -n "$UUID_JSON" ] && [ "$(basename "$UUID_JSON")" != "$TUNNEL_NAME.json" ]; then
    cp "$UUID_JSON" "$CF_DIR/$TUNNEL_NAME.json"
    echo -e "${YELLOW}[INFO] Credential disalin: $(basename "$UUID_JSON") -> $TUNNEL_NAME.json${NC}"
fi

echo -e "${GREEN}[OK] Tunnel '$TUNNEL_NAME' siap!${NC}"
echo ""

# Step 3: Verify
echo -e "${YELLOW}========================================${NC}"
echo -e "${YELLOW}STEP 3/3: Verifikasi${NC}"
echo -e "${YELLOW}========================================${NC}"
echo ""

CRED_FILE="$CF_DIR/$TUNNEL_NAME.json"
if [ -f "$CRED_FILE" ]; then
    echo -e "${GREEN}[OK] Credential: $TUNNEL_NAME.json${NC}"
else
    echo -e "${RED}[ERROR] File credential tidak ditemukan${NC}"
    exit 1
fi

echo ""
echo -e "Isi folder cloudflared/:"
ls -la "$CF_DIR"
echo ""

echo -e "${CYAN}========================================${NC}"
echo -e "${CYAN}  SETUP SELESAI!${NC}"
echo -e "${CYAN}========================================${NC}"
echo ""
echo -e "${YELLOW}Langkah selanjutnya:${NC}"
echo ""
echo -e "  1. Buka https://one.dash.cloudflare.com"
echo -e "     Networks > Tunnels > klik '$TUNNEL_NAME'"
echo ""
echo -e "  2. Tambah Public Hostname:"
echo -e "     Subdomain: db-jastip"
echo -e "     Domain:   pilih domain kamu"
echo -e "     Type:     HTTP"
echo -e "     URL:      http://pgadmin:80"
echo ""
echo -e "  3. Jalankan: ${GREEN}docker compose up -d${NC}"
echo ""
echo -e "  Tim akses di: https://db-jastip.[domain].com"
echo -e "  Login pgAdmin: admin@jastip.app / admin123"
