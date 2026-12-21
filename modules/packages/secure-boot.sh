#!/usr/bin/env bash
# See secure-boot.nix for what each subcommand does. Needs root except `check`.

GLOBAL=8be4df61-93ca-11d2-aa0d-00e098032b8c
DBGUID=d719b2cb-3d3a-4596-a3bc-dad00e67656f
EFIVARS=/sys/firmware/efi/efivars
ESP=${ALEXOS_ESP:-/boot}
KEYDIR=${ALEXOS_SB_KEYDIR:-/var/lib/sbctl}
BACKUPROOT=${ALEXOS_SB_BACKUP:-/var/lib/alexos-secure-boot}
MIN_FREE_MB=${ALEXOS_SB_MIN_FREE_MB:-150}

die() {
  echo "error: $*" >&2
  exit 1
}

need_root() {
  [ "$(id -u)" -eq 0 ] || die "run this subcommand with sudo"
}

# Value bytes of an EFI variable (without the 4 attribute bytes), or "absent".
efivar() {
  local file="$EFIVARS/$1-$2"
  if [ -r "$file" ]; then
    tail -c +5 "$file" | od -An -tu1 | tr -d ' \n'
  else
    echo absent
  fi
}

efivar_size() {
  local file="$EFIVARS/$1-$2"
  if [ -e "$file" ]; then stat -c %s "$file"; else echo 0; fi
}

secure_boot_on() { [ "$(efivar SecureBoot "$GLOBAL")" = 1 ]; }
setup_mode() { [ "$(efivar SetupMode "$GLOBAL")" = 1 ]; }

loader_info() {
  if [ -r "$EFIVARS/LoaderInfo-4a67b082-0a4c-41cf-b6c7-440b29bb8c4f" ]; then
    tail -c +5 "$EFIVARS/LoaderInfo-4a67b082-0a4c-41cf-b6c7-440b29bb8c4f" | tr -d '\0'
  else
    echo "none (not booted through systemd-boot)"
  fi
}

# Is $1 signed by certificate $2 (PEM)? Unsigned files report no signature.
signed_by() { sbverify --cert "$2" "$1" >/dev/null 2>&1; }
has_signature() { ! sbverify --list "$1" 2>&1 | grep -q 'No signature table present'; }

cachyos_pem() {
  local pem=${TMPDIR:-/tmp}/alexos-cachyos-ca.pem
  openssl x509 -inform der -in "$CACHYOS_CA" -out "$pem" 2>/dev/null
  echo "$pem"
}

kernel_files() {
  find "$ESP/EFI/nixos" -maxdepth 1 -name '*bzImage.efi' 2>/dev/null | sort
}

db_text() { efi-readvar -v db 2>/dev/null || true; }

cmd_check() {
  local blockers=() warnings=()
  echo "host:          $(hostname)"
  echo "Secure Boot:   $(secure_boot_on && echo enabled || echo disabled)"
  echo "Setup Mode:    $(setup_mode && echo yes || echo no)"
  printf 'keys (bytes):  PK=%s KEK=%s db=%s dbx=%s\n' \
    "$(efivar_size PK "$GLOBAL")" "$(efivar_size KEK "$GLOBAL")" \
    "$(efivar_size db "$DBGUID")" "$(efivar_size dbx "$DBGUID")"
  echo "TPM2:          $([ -e /dev/tpmrm0 ] && echo present || echo missing)"
  echo "boot loader:   $(loader_info)"

  local db
  db=$(db_text)
  if [ -n "$db" ]; then
    echo "db Microsoft:  $(grep -c -i 'Microsoft' <<<"$db" || true) mention(s)"
    echo "db CachyOS CA: $(grep -c -i 'CachyOS' <<<"$db" || true) mention(s)"
  else
    echo "db contents:   not readable here (run with sudo for the list)"
  fi

  echo "own keys:      $([ -r "$KEYDIR/keys/db/db.key" ] && echo "present in $KEYDIR" || echo "not created")"

  if [ -d "$ESP" ] && [ -r "$ESP" ]; then
    local free
    free=$(df -m --output=avail "$ESP" | tail -n 1 | tr -d ' ')
    echo "ESP free:      ${free} MB ($ESP)"
    [ "$free" -ge "$MIN_FREE_MB" ] || blockers+=("ESP has under ${MIN_FREE_MB} MB free")
    [ -e "$ESP/EFI/systemd/systemd-bootx64.efi" ] ||
      blockers+=("systemd-boot is not installed on the ESP")
  else
    warnings+=("$ESP is not readable here (run with sudo for the ESP checks)")
  fi
  case "$(loader_info)" in
    systemd-boot*) ;;
    *) blockers+=("this boot did not come from systemd-boot") ;;
  esac
  [ -e /dev/tpmrm0 ] || warnings+=("no TPM2 device, so no TPM2 unlock later")
  setup_mode || warnings+=("not in Setup Mode: enrolment needs the BIOS to clear or reset the Secure Boot keys first")

  echo
  for w in "${warnings[@]}"; do echo "warning:  $w"; done
  for b in "${blockers[@]}"; do echo "BLOCKER:  $b"; done
  if [ "${#blockers[@]}" -eq 0 ]; then
    echo "check passed (read-only; nothing was changed)"
  else
    return 1
  fi
}

cmd_backup() {
  need_root
  local dir=${1:-$BACKUPROOT/$(hostname)-$(date +%Y%m%d-%H%M%S)}
  mkdir -p "$dir"
  chmod 700 "$dir"
  local var
  for var in PK KEK db dbx; do
    if [ "$(efivar_size "$var" "$GLOBAL")" -gt 0 ] || [ "$(efivar_size "$var" "$DBGUID")" -gt 0 ]; then
      efi-readvar -v "$var" -o "$dir/$var.esl"
    else
      echo "skipping $var: not set"
    fi
  done
  if find "$dir" -maxdepth 1 -name '*.esl' | grep -q .; then
    (cd "$dir" && sha256sum ./*.esl >SHA256SUMS)
  else
    echo "nothing to back up: every key variable is empty"
  fi
  echo "backup written to $dir"
  echo "add it to ~/BACKUPS-TO-CLEAR.md"
}

cmd_sign() {
  need_root
  [ -r "$KEYDIR/keys/db/db.key" ] || {
    echo "sign: no own keys in $KEYDIR, nothing to do"
    return 0
  }
  local cachy file n=0
  cachy=$(cachyos_pem)
  while IFS= read -r file; do
    [ -n "$file" ] || continue
    if signed_by "$file" "$KEYDIR/keys/db/db.pem" || signed_by "$file" "$cachy"; then
      continue
    fi
    if has_signature "$file"; then
      echo "sign: leaving $(basename "$file"), signed by an unknown key"
      continue
    fi
    sbsign --key "$KEYDIR/keys/db/db.key" --cert "$KEYDIR/keys/db/db.pem" \
      --output "$file.signed" "$file"
    mv "$file.signed" "$file"
    n=$((n + 1))
    echo "sign: signed $(basename "$file")"
  done < <(kernel_files)
  echo "sign: $n kernel(s) signed"
}

cmd_verify() {
  local cachy own="" file state
  cachy=$(cachyos_pem)
  [ -r "$KEYDIR/keys/db/db.pem" ] && own="$KEYDIR/keys/db/db.pem"
  echo "Secure Boot: $(secure_boot_on && echo enabled || echo disabled)"
  for file in "$ESP"/EFI/systemd/systemd-bootx64.efi "$ESP"/EFI/BOOT/BOOTX64.EFI $(kernel_files); do
    [ -e "$file" ] || continue
    if signed_by "$file" "$cachy"; then
      state="CachyOS"
    elif [ -n "$own" ] && signed_by "$file" "$own"; then
      state="own key"
    elif has_signature "$file"; then
      state="other signer"
    else
      state="UNSIGNED"
    fi
    printf '%-9s %s\n' "$state" "${file#"$ESP"/}"
  done
}

cmd_enroll() {
  need_root
  local yes=0
  [ "${1:-}" = "--yes" ] && yes=1
  cmd_check || die "fix the blockers above first"
  setup_mode || die "firmware is not in Setup Mode; clear the Secure Boot keys in the BIOS first"

  echo
  echo "Plan (run again with --yes to do it):"
  echo "  1. back up PK, KEK, db and dbx to $BACKUPROOT"
  echo "  2. create own keys in $KEYDIR"
  echo "  3. enrol own keys with Microsoft, firmware-vendor and CachyOS CA keys"
  echo "  4. sign unsigned kernels on the ESP with the own db key"
  echo "  The CachyOS loader and EAC kernel are never re-signed."
  [ "$yes" -eq 1 ] || return 0

  cmd_backup
  [ -r "$KEYDIR/keys/db/db.key" ] || sbctl create-keys
  # sbctl --custom appends every file in keys/custom/db as a raw (DER) certificate.
  mkdir -p "$KEYDIR/keys/custom/db"
  cp "$CACHYOS_CA" "$KEYDIR/keys/custom/db/cachyos-eac-ca.der"
  # Firmware-vendor keys exist only where the firmware publishes dbDefault.
  local vendor=()
  if [ -e "$EFIVARS/dbDefault-$GLOBAL" ]; then
    vendor=(--firmware-builtin)
  else
    echo "note: firmware publishes no default db, so vendor keys are not carried over"
  fi
  sbctl enroll-keys --microsoft "${vendor[@]}" --custom
  cmd_sign
  echo
  echo "Enrolled. Secure Boot turns on after the next boot; check with: alexos-secure-boot verify"
  echo "To undo: turn Secure Boot off in the BIOS (keys stay, boot works as before)."
}

case "${1:-}" in
  check) cmd_check ;;
  backup) shift && cmd_backup "$@" ;;
  enroll) shift && cmd_enroll "$@" ;;
  sign) cmd_sign ;;
  verify) cmd_verify ;;
  *)
    echo "usage: alexos-secure-boot {check|backup|enroll [--yes]|sign|verify}" >&2
    exit 2
    ;;
esac
