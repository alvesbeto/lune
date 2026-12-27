#!/usr/bin/env bash
# List likely Lazarus installation roots (one per line).
set -euo pipefail

emit() {
  local d="$1"
  [[ -d "$d" ]] || return 0
  if [[ -x "$d/lazarus" || -f "$d/lazarus.cfg" || -d "$d/components/lazcontrols" ]]; then
    echo "$d"
  fi
}

[[ -n "${LAZARUS_DIR:-}" ]] && emit "$LAZARUS_DIR"

case "$(uname -s)" in
  Linux)
    emit "$HOME/.lazarus"
    emit /usr/share/lazarus
    emit /usr/local/share/lazarus
    for d in /usr/lib/lazarus/*; do
      [[ -d "$d" ]] && emit "$d"
    done
    ;;
  Darwin)
    emit "/Applications/Lazarus.app/Contents/MacOS"
    emit "$HOME/Applications/Lazarus.app/Contents/MacOS"
    ;;
esac