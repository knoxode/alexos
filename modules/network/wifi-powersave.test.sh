#!/usr/bin/env bash
#
# Self-test for the Wi-Fi powersave policy. Uses a fake power-supply tree, a
# fake net tree, and an `iw` stub that records the requested power_save value,
# so it never touches the real interface.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

mkdir -p "$tmp/bin" "$tmp/power/AC0" "$tmp/power/BAT0" "$tmp/net/wlo1/wireless" "$tmp/net/lo"
printf 'Mains\n' > "$tmp/power/AC0/type"
printf '1\n' > "$tmp/power/AC0/online"
printf 'Battery\n' > "$tmp/power/BAT0/type"

cat > "$tmp/bin/iw" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$IW_LOG"
EOF
chmod +x "$tmp/bin/iw"

run() {
  PATH="$tmp/bin:$PATH" \
    WIFI_POWERSAVE_POWER_SUPPLY_DIR="$tmp/power" \
    WIFI_POWERSAVE_NET_DIR="$tmp/net" \
    IW_LOG="$tmp/iw.log" \
    bash "$here/wifi-powersave.sh"
}

expect() {
  local name=$1 expected=$2
  if ! grep -qx "dev wlo1 set power_save $expected" "$tmp/iw.log"; then
    printf 'FAIL: %s: expected %s, got:\n' "$name" "$expected" >&2
    cat "$tmp/iw.log" >&2
    exit 1
  fi
  printf 'PASS: %s\n' "$name"
}

: > "$tmp/iw.log"
run
expect "AC online" off

printf '0\n' > "$tmp/power/AC0/online"
: > "$tmp/iw.log"
run
expect "battery" on

# A Mains supply without an online attribute is ignored; desktops default to AC.
rm "$tmp/power/AC0/online"
: > "$tmp/iw.log"
run
expect "Mains without online" off

# A non-Mains supply with online=0 is not an AC adapter.
rm -rf "$tmp/power/AC0"
mkdir -p "$tmp/power/AC0"
printf 'Battery\n' > "$tmp/power/AC0/type"
printf '0\n' > "$tmp/power/AC0/online"
: > "$tmp/iw.log"
run
expect "non-Mains online=0" off

# No Mains supply at all is the desktop case.
rm -rf "$tmp/power/AC0"
: > "$tmp/iw.log"
run
expect "no Mains supply" off

# No wireless interfaces: succeed without calling iw.
rm -rf "$tmp/net/wlo1"
: > "$tmp/iw.log"
run
if [ -s "$tmp/iw.log" ]; then
  printf 'FAIL: no wireless interfaces: unexpected iw call:\n' >&2
  cat "$tmp/iw.log" >&2
  exit 1
fi
printf 'PASS: no wireless interfaces\n'

printf 'all wifi-powersave policy tests passed\n'
