#!/usr/bin/env bash
# Uji end-to-end API KasirKu Cloud memakai SQLite + server PHP bawaan.
# Jalankan dari root repo: bash server/tests/api_test.sh
set -u

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WORK="$(mktemp -d /tmp/kasirku-api-test.XXXXXX)"
PORT="${KASIRKU_TEST_PORT:-8137}"
BASE="http://127.0.0.1:$PORT"
SETUP_KEY="kunci-setup-uji-panjang-123"

cp -r "$REPO_DIR/server/api/." "$WORK/"
cat > "$WORK/config.php" <<EOF
<?php
return [
    'db' => ['dsn' => 'sqlite:$WORK/test.sqlite', 'user' => '', 'pass' => ''],
    'setup_key' => '$SETUP_KEY',
    'token_days' => 90,
    'trial_days' => 14,
    'grace_days' => 7,
    'device_limit' => 2,
    'data_retention_days' => 180,
];
EOF

php -S "127.0.0.1:$PORT" -t "$WORK" >"$WORK/server.log" 2>&1 &
SERVER_PID=$!
cleanup() {
    kill "$SERVER_PID" 2>/dev/null
    wait "$SERVER_PID" 2>/dev/null
    rm -rf "$WORK"
}
trap cleanup EXIT

for _ in $(seq 1 30); do
    curl -s -o /dev/null "$BASE/status.php" && break
    sleep 0.1
done

PASS=0
FAIL=0
BODY_FILE="$WORK/body.txt"
STATUS_FILE="$WORK/status.txt"

# request METHOD PATH [TOKEN] [JSON_BODY]
request() {
    local method="$1" path="$2" token="${3:-}" body="${4:-}"
    local args=(-s -o "$BODY_FILE" -w '%{http_code}' -X "$method")
    if [ -n "$token" ]; then
        args+=(-H "Authorization: Bearer $token")
    fi
    if [ -n "$body" ]; then
        case "$body" in
            \{*) args+=(-H "Content-Type: application/json" -d "$body") ;;
            *) args+=(-d "$body") ;;
        esac
    fi
    curl "${args[@]}" "$BASE$path" > "$STATUS_FILE"
    STATUS="$(cat "$STATUS_FILE")"
    BODY="$(cat "$BODY_FILE")"
}

# jq_get JSON_PATH -> nilai field (dot notation sederhana, tanpa jq)
jq_get() {
    BODY="$BODY" php -r '
        $data = json_decode(getenv("BODY"), true);
        $path = $argv[1];
        foreach (explode(".", $path) as $key) {
            if (is_array($data) && array_key_exists($key, $data)) {
                $data = $data[$key];
            } else {
                $data = null;
                break;
            }
        }
        if (is_array($data)) { echo json_encode($data); }
        elseif (is_bool($data)) { echo $data ? "true" : "false"; }
        elseif ($data === null) { echo ""; }
        else { echo $data; }
    ' "$1"
}

pass() { PASS=$((PASS + 1)); echo "  ok   $1"; }
fail_test() { FAIL=$((FAIL + 1)); echo "  FAIL $1 (status=$STATUS body=$BODY)"; }

assert_status() {
    local label="$1" expected="$2"
    if [ "$STATUS" = "$expected" ]; then pass "$label"; else fail_test "$label: mau $expected"; fi
}

assert_eq() {
    local label="$1" expected="$2" actual="$3"
    if [ "$actual" = "$expected" ]; then pass "$label"; else fail_test "$label: mau '$expected', dapat '$actual'"; fi
}

echo "== Install"
request POST /install.php "" ""
request POST /install.php "" "key=salah"
if echo "$BODY" | grep -q "Kunci setup salah"; then pass "install menolak kunci salah"; else fail_test "install menolak kunci salah"; fi
request POST /install.php "" "key=$SETUP_KEY"
if echo "$BODY" | grep -q "Selesai"; then pass "install membuat tabel"; else fail_test "install membuat tabel"; fi

echo "== Trial & batas perangkat"
request POST /trial.php "" '{"store_name":"Toko A","phone":"081111111111","email":"a@toko.id","password":"rahasia","device_id":"device-a-1","device_name":"HP A1","platform":"android"}'
assert_status "trial toko A" 201
TOKEN_A="$(jq_get token)"
CODE_A="$(jq_get store.code)"
assert_eq "status awal trial" "trial" "$(jq_get plan.state)"
assert_eq "device limit default" "2" "$(jq_get plan.device_limit)"
assert_eq "perangkat terpakai 1" "1" "$(jq_get plan.devices_used)"
if [ -n "$TOKEN_A" ] && [ ${#CODE_A} -eq 6 ]; then pass "token & kode toko terisi"; else fail_test "token & kode toko terisi"; fi

request POST /trial.php "" '{"store_name":"Toko A lagi","phone":"081111111111","password":"rahasia","device_id":"device-a-9","device_name":"HP Lain"}'
assert_status "trial nomor sama ditolak" 409
assert_eq "kode error trial_used" "trial_used" "$(jq_get code)"

request POST /trial.php "" '{"store_name":"Toko A lagi","phone":"082222222222","password":"rahasia","device_id":"device-a-1","device_name":"HP A1"}'
assert_status "trial perangkat sama ditolak" 409

request POST /login.php "" '{"phone":"081111111111","password":"rahasia","device_id":"device-a-2","device_name":"HP A2","platform":"android"}'
assert_status "login owner di perangkat ke-2" 200
TOKEN_A2="$(jq_get token)"
assert_eq "perangkat terpakai 2" "2" "$(jq_get plan.devices_used)"

request POST /login.php "" '{"phone":"081111111111","password":"rahasia","device_id":"device-a-3","device_name":"HP A3","platform":"android"}'
assert_status "login perangkat ke-3 ditolak" 403
assert_eq "kode error device_limit" "device_limit" "$(jq_get code)"

request GET /status.php "$TOKEN_A" ""
assert_status "status toko A" 200
assert_eq "role owner" "owner" "$(jq_get role)"
assert_eq "jumlah perangkat di status" "2" "$(jq_get plan.devices_used)"

echo "== Barang & isolasi antar toko"
UUID_A1="11111111-1111-4111-8111-111111111111"
request POST /products.php "$TOKEN_A" "{\"uuid\":\"$UUID_A1\",\"name\":\"Indomie\",\"barcode\":\"8991\",\"price\":3500,\"stock\":10}"
assert_status "tambah barang A" 201
assert_eq "uuid barang tetap" "$UUID_A1" "$(jq_get uuid)"
ID_A1="$(jq_get id)"

request POST /products.php "$TOKEN_A" '{"name":"Lain","barcode":"8991","price":1000,"stock":1}'
assert_status "barcode ganda di toko sama ditolak" 409
assert_eq "kode error barcode_used" "barcode_used" "$(jq_get code)"

request PUT /products.php "$TOKEN_A" "{\"uuid\":\"$UUID_A1\",\"name\":\"Indomie Goreng\",\"barcode\":\"8991\",\"price\":3500,\"stock\":10}"
assert_status "ubah barang A" 200
assert_eq "nama barang berubah" "Indomie Goreng" "$(jq_get name)"

request POST /trial.php "" '{"store_name":"Toko B","phone":"082222222222","email":"b@toko.id","password":"rahasia","device_id":"device-b-1","device_name":"HP B1"}'
assert_status "trial toko B" 201
TOKEN_B="$(jq_get token)"

request GET /products.php "$TOKEN_B" ""
assert_status "daftar barang B" 200
assert_eq "barang A tidak terlihat oleh B" "[]" "$BODY"

request POST /products.php "$TOKEN_B" '{"name":"Kopi B","barcode":"8991","price":5000,"stock":4}'
assert_status "barcode sama boleh di toko lain" 201
UUID_B1="$(jq_get uuid)"

request PUT /products.php "$TOKEN_B" "{\"uuid\":\"$UUID_A1\",\"name\":\"Bajak\",\"barcode\":null,\"price\":1,\"stock\":1}"
assert_status "B tidak bisa ubah barang A" 404

request POST /checkout.php "$TOKEN_B" "{\"items\":[{\"product_uuid\":\"$UUID_A1\",\"qty\":1}],\"paid\":5000}"
assert_status "B tidak bisa jual barang A" 400

echo "== Checkout, stok & idempotensi"
request POST /checkout.php "$TOKEN_A" "{\"items\":[{\"product_uuid\":\"$UUID_A1\",\"qty\":0.0001}],\"paid\":1}"
assert_status "qty super kecil ditolak" 400

request POST /checkout.php "$TOKEN_A" "{\"items\":[{\"product_uuid\":\"$UUID_A1\",\"qty\":1}],\"paid\":5000,\"created_at\":\"2099-01-01T00:00:00Z\"}"
assert_status "created_at masa depan ditolak" 400

CREATED_AT="$(date -u -d '1 hour ago' +%Y-%m-%dT%H:%M:%SZ)"
request POST /checkout.php "$TOKEN_A" "{\"items\":[{\"product_uuid\":\"$UUID_A1\",\"qty\":3}],\"paid\":20000,\"uuid\":\"sale-a-0001\",\"created_at\":\"$CREATED_AT\"}"
assert_status "checkout A" 200
SALE_A1="$(jq_get id)"
assert_eq "total checkout" "10500" "$(jq_get total)"
assert_eq "kembalian" "9500" "$(jq_get change)"
assert_eq "created_at dari klien dipakai" "$(date -u -d "$CREATED_AT" +%Y-%m-%dT%H:%M:%S+00:00)" "$(jq_get created_at)"
ITEM_COUNT="$(php -r '$d=json_decode(file_get_contents($argv[1]),true); echo count($d["items"]);' "$BODY_FILE")"
assert_eq "item penjualan" "1" "$ITEM_COUNT"

request POST /checkout.php "$TOKEN_A" "{\"items\":[{\"product_uuid\":\"$UUID_A1\",\"qty\":3}],\"paid\":20000,\"uuid\":\"sale-a-0001\"}"
assert_status "checkout uuid sama idempoten" 200
assert_eq "id penjualan sama" "$SALE_A1" "$(jq_get id)"

request GET /products.php "$TOKEN_A" ""
STOCK_AFTER="$(BODY="$BODY" php -r '$d=json_decode(getenv("BODY"),true); foreach($d as $p){ if($p["uuid"]==="11111111-1111-4111-8111-111111111111") echo $p["stock"]; }')"
assert_eq "stok berkurang sekali saja" "7" "$STOCK_AFTER"

request POST /checkout.php "$TOKEN_A" "{\"items\":[{\"product_uuid\":\"$UUID_A1\",\"qty\":8}],\"paid\":50000,\"uuid\":\"sale-a-0002\"}"
assert_status "stok kurang ditolak" 400

request POST /checkout.php "$TOKEN_A" "{\"items\":[{\"product_uuid\":\"$UUID_A1\",\"qty\":1}],\"paid\":1000,\"uuid\":\"sale-a-0003\"}"
assert_status "bayar kurang ditolak" 400

request GET "/sales.php?from=2026-12-01T00:00:00Z&to=2027-01-31T00:00:00Z" "$TOKEN_A" ""
assert_status "laporan penjualan A" 200
assert_eq "satu transaksi tersimpan" "1" "$(BODY="$BODY" php -r 'echo count(json_decode(getenv("BODY"),true));')"

request GET "/sales.php?from=2026-12-01T00:00:00Z&to=2027-01-31T00:00:00Z" "$TOKEN_B" ""
assert_status "laporan penjualan B" 200
assert_eq "penjualan A tidak terlihat B" "[]" "$BODY"

SINCE_1H="$(date -u -d '1 hour ago' +%Y-%m-%dT%H:%M:%SZ)"
request GET "/sales.php?since=$SINCE_1H" "$TOKEN_A" ""
assert_status "sinkron penjualan since" 200
assert_eq "sale baru muncul di since" "1" "$(BODY="$BODY" php -r 'echo count(json_decode(getenv("BODY"),true));')"
assert_eq "sale since punya updated_at" "1" "$(BODY="$BODY" php -r '$d=json_decode(getenv("BODY"),true); echo empty($d[0]["updated_at"]) ? 0 : 1;')"

request GET "/sales.php?since=2099-01-01T00:00:00Z" "$TOKEN_A" ""
assert_status "sinkron penjualan since masa depan" 200
assert_eq "tidak ada sale setelah since masa depan" "[]" "$BODY"

request GET "/sales.php" "$TOKEN_A" ""
assert_status "sales tanpa parameter ditolak" 400

echo "== Kasir & cabut perangkat"
request POST /cashiers.php "$TOKEN_A" '{"name":"Kasir Satu","username":"kasir1","pin":"1234"}'
assert_status "tambah kasir" 201
CASHIER_ID="$(jq_get id)"

request POST /login.php "" "{\"store_code\":\"$CODE_A\",\"username\":\"kasir1\",\"pin\":\"1234\",\"device_id\":\"device-a-3\",\"device_name\":\"HP A3\"}"
assert_status "login kasir di perangkat ke-3 ditolak" 403

# Cari id perangkat device-a-2 lalu cabut
request GET /devices.php "$TOKEN_A" ""
DEV_A2_ID="$(BODY="$BODY" php -r '$d=json_decode(getenv("BODY"),true); foreach($d["devices"] as $x){ if($x["device_id"]==="device-a-2") echo $x["id"]; }')"
if [ -n "$DEV_A2_ID" ]; then pass "id perangkat ada di daftar"; else fail_test "id perangkat ada di daftar"; fi

request DELETE "/devices.php?id=$DEV_A2_ID" "$TOKEN_A" ""
assert_status "cabut perangkat A2" 200

request GET /products.php "$TOKEN_A2" ""
assert_status "token perangkat dicabut jadi 401" 401

request POST /login.php "" "{\"store_code\":\"$CODE_A\",\"username\":\"kasir1\",\"pin\":\"1234\",\"device_id\":\"device-a-3\",\"device_name\":\"HP A3\"}"
assert_status "login kasir setelah slot dibebaskan" 200
TOKEN_CASHIER="$(jq_get token)"
assert_eq "role kasir" "cashier" "$(jq_get role)"

request GET /products.php "$TOKEN_CASHIER" ""
assert_status "kasir bisa lihat barang" 200

request POST /cashiers.php "$TOKEN_CASHIER" '{"name":"X","username":"kasir2","pin":"1234"}'
assert_status "kasir tidak boleh tambah kasir" 403
assert_eq "kode error forbidden" "forbidden" "$(jq_get code)"

echo "== Expiry, trial habis, aktivasi & grace"
php -r '$pdo=new PDO("sqlite:'"$WORK"'/test.sqlite"); $pdo->exec("UPDATE stores SET trial_ends_at = datetime(\"now\",\"-1 day\") WHERE id = 1");'

request GET /products.php "$TOKEN_A" ""
assert_status "cloud trial habis ditolak" 403
assert_eq "kode error cloud_expired" "cloud_expired" "$(jq_get code)"

request GET /status.php "$TOKEN_A" ""
assert_status "status tetap bisa dibaca saat expired" 200
assert_eq "state expired" "expired" "$(jq_get plan.state)"
assert_eq "cloud false" "false" "$(jq_get plan.cloud)"

# Buat kode lisensi lewat CLI
CODE_LICENSE="$(cd "$WORK" && php admin_codes.php 12m 365 1 2>&1 | head -1)"
if echo "$CODE_LICENSE" | grep -qE '^KSK-[A-Z2-9]{4}-[A-Z2-9]{4}-[A-Z2-9]{4}$'; then pass "kode lisensi dibuat ($CODE_LICENSE)"; else fail_test "kode lisensi dibuat: $CODE_LICENSE"; fi

request POST /activate.php "$TOKEN_A" "{\"code\":\"$CODE_LICENSE\"}"
assert_status "aktivasi kode lisensi" 200
assert_eq "state jadi pro" "pro" "$(jq_get plan.state)"
assert_eq "cloud aktif" "true" "$(jq_get plan.cloud)"

request POST /activate.php "$TOKEN_A" "{\"code\":\"$CODE_LICENSE\"}"
assert_status "kode sama tidak bisa dipakai dua kali" 404
assert_eq "kode error code_invalid" "code_invalid" "$(jq_get code)"

request GET /products.php "$TOKEN_A" ""
assert_status "cloud jalan lagi setelah aktivasi" 200

# Masa tenggang: paid_until 3 hari lalu -> grace (masih aktif)
php -r '$pdo=new PDO("sqlite:'"$WORK"'/test.sqlite"); $pdo->exec("UPDATE stores SET paid_until = datetime(\"now\",\"-3 day\") WHERE id = 1");'
request GET /status.php "$TOKEN_A" ""
assert_eq "state grace" "grace" "$(jq_get plan.state)"
request GET /products.php "$TOKEN_A" ""
assert_status "cloud masih aktif saat grace" 200

# Lewat masa tenggang: paid_until 8 hari lalu -> expired
php -r '$pdo=new PDO("sqlite:'"$WORK"'/test.sqlite"); $pdo->exec("UPDATE stores SET paid_until = datetime(\"now\",\"-8 day\") WHERE id = 1");'
request GET /status.php "$TOKEN_A" ""
assert_eq "state expired setelah grace" "expired" "$(jq_get plan.state)"
request GET /products.php "$TOKEN_A" ""
assert_status "cloud mati setelah grace" 403

echo "== Logout & validasi dasar"
request POST /logout.php "$TOKEN_CASHIER" ""
assert_status "logout kasir" 200
request GET /products.php "$TOKEN_CASHIER" ""
assert_status "token setelah logout tidak berlaku" 401

request GET /products.php "" ""
assert_status "tanpa token 401" 401
request POST /login.php "" '{"phone":"081111111111","password":"salah","device_id":"device-a-1","device_name":"HP A1"}'
assert_status "password salah 401" 401

echo
echo "Hasil: $PASS lulus, $FAIL gagal"
if [ "$FAIL" -ne 0 ]; then
    echo "--- server log ---"
    grep -iE "error|warning|fatal|exception" "$WORK/server.log" | head -20 || true
    exit 1
fi
