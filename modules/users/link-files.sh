#!/usr/bin/env bash
# Make an account's links (alexos.users.<name>.files), and set aside those that
# are no longer configured. Usage: alexos-link-files MANIFEST
#
# MANIFEST has a line per link: path below $HOME, tab, target. The one used last
# is kept in the state directory, so a link that leaves the configuration is
# recognised. Only links are touched, and only ones that point into the store or
# that this script made; real files are left alone. Nothing is deleted: links
# that are in the way or no longer configured move to $state/alexos/old-links.
manifest=$1
: "${HOME:?}"
state=${XDG_STATE_HOME:-$HOME/.local/state}
last=$state/alexos/home-files
aside=$state/alexos/old-links

set_aside() {
  mkdir -p "$aside/$(dirname "$1")"
  mv -fT "$HOME/$1" "$aside/$1"
}

# Home Manager managed these accounts until December 2026. Its links would hide
# the system's configuration, frozen at an old version. It records what it made.
hm=$state/home-manager/gcroots/current-home/home-files
if [ -d "$hm" ]; then
  moved=0
  while IFS= read -r -d '' path; do
    if [ -L "$HOME/$path" ] && [[ $(readlink "$HOME/$path") == /nix/store/*-home-manager-files/* ]]; then
      set_aside "$path"
      moved=$((moved + 1))
    fi
  done < <(find "$hm/" ! -type d -printf '%P\0')
  if [ "$moved" -gt 0 ]; then
    echo "home files: moved $moved links left by Home Manager to $aside"
    systemctl --user daemon-reload || true
  fi
fi

while IFS=$'\t' read -r path target; do
  file=$HOME/$path
  if [ -L "$file" ]; then
    old=$(readlink "$file")
    [ "$old" != "$target" ] || continue
    if [[ $old != /nix/store/* ]] && ! grep -qsxF "$path"$'\t'"$old" "$last"; then
      echo "home files: ~/$path is a link to $old, left as it is" >&2
      continue
    fi
  elif [ -e "$file" ]; then
    echo "home files: ~/$path is a real file, left as it is; move it away to get the configured one" >&2
    continue
  fi
  mkdir -p "$(dirname "$file")"
  ln -sfT "$target" "$file"
done <"$manifest"

if [ -e "$last" ]; then
  while IFS=$'\t' read -r path target; do
    if ! cut -f1 "$manifest" | grep -qxF "$path" &&
      [ -L "$HOME/$path" ] && [ "$(readlink "$HOME/$path")" = "$target" ]; then
      set_aside "$path"
    fi
  done <"$last"
fi
mkdir -p "$(dirname "$last")"
install -m 644 "$manifest" "$last"
