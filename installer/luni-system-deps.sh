#!/usr/bin/env bash
# Optional non-interactive apt installs for Lazarus IDE rebuild (GTK2 dev libs).
# Sourced by luni-setup / lazarus-install-ide — do not execute directly.

luni_sudo_has_password() {
  [[ -n "${LUNI_SETUP_SUDO_PASSWORD:-}" ]] && return 0
  [[ -n "${LUNI_SETUP_SUDO_PASSWORD_FILE:-}" && -f "${LUNI_SETUP_SUDO_PASSWORD_FILE}" ]] && return 0
  return 1
}

luni_sudo_load_password() {
  LUNI_SUDO_PASS_CACHE="${LUNI_SETUP_SUDO_PASSWORD:-}"
  if [[ -z "$LUNI_SUDO_PASS_CACHE" && -n "${LUNI_SETUP_SUDO_PASSWORD_FILE:-}" && -f "${LUNI_SETUP_SUDO_PASSWORD_FILE}" ]]; then
    LUNI_SUDO_PASS_CACHE="$(<"${LUNI_SETUP_SUDO_PASSWORD_FILE}")"
  fi
  [[ -n "$LUNI_SUDO_PASS_CACHE" ]]
}

# Debian/Ubuntu renamed libgdk-pixbuf2.0-dev → libgdk-pixbuf-2.0-dev.
luni_apt_gdk_pixbuf_dev_pkg() {
  if apt-cache show libgdk-pixbuf-2.0-dev >/dev/null 2>&1; then
    echo libgdk-pixbuf-2.0-dev
  elif apt-cache show libgdk-pixbuf2.0-dev >/dev/null 2>&1; then
    echo libgdk-pixbuf2.0-dev
  fi
}

# Returns 0 when GTK2 dev packages are missing (IDE rebuild likely fails).
luni_gtk2_dev_missing() {
  [[ "$(uname -s)" == Linux ]] || return 1
  command -v dpkg >/dev/null 2>&1 || return 1
  if ! dpkg -s libgtk2.0-dev >/dev/null 2>&1; then
    return 0
  fi
  local gdk
  gdk="$(luni_apt_gdk_pixbuf_dev_pkg || true)"
  if [[ -n "$gdk" ]] && ! dpkg -s "$gdk" >/dev/null 2>&1; then
    return 0
  fi
  local lib
  for lib in /usr/lib/x86_64-linux-gnu/libgtk-x11-2.0.so /usr/lib/*/libgtk-x11-2.0.so; do
    [[ -e "$lib" ]] && return 1
  done
  return 0
}

# Run sudo: passwordless first, else LUNI_SETUP_SUDO_PASSWORD or LUNI_SETUP_SUDO_PASSWORD_FILE.
# Never log the password. Returns 0 on success.
luni_run_sudo() {
  if sudo -n true 2>/dev/null; then
    sudo "$@"
    return $?
  fi
  if ! luni_sudo_load_password; then
    return 1
  fi
  local rc=0
  printf '%s\n' "$LUNI_SUDO_PASS_CACHE" | sudo -S -p '' "$@" >/dev/null 2>&1 || rc=$?
  unset LUNI_SUDO_PASS_CACHE
  return "$rc"
}

# LUNI_SETUP_INSTALL_APT_DEPS=1 (default when LUNI_SETUP_SKIP_CONFIRM=1) tries apt if deps missing.
luni_should_install_apt_deps() {
  [[ "${LUNI_SETUP_INSTALL_APT_DEPS:-}" == 0 ]] && return 1
  if [[ "${LUNI_SETUP_INSTALL_APT_DEPS:-}" == 1 ]]; then
    return 0
  fi
  [[ "${LUNI_SETUP_SKIP_CONFIRM:-0}" == 1 ]]
}

luni_try_install_apt_deps() {
  [[ "$(uname -s)" == Linux ]] || return 1
  command -v apt-get >/dev/null 2>&1 || return 1
  luni_gtk2_dev_missing || return 0
  luni_should_install_apt_deps || return 1
  if ! luni_sudo_has_password && ! sudo -n true 2>/dev/null; then
    return 1
  fi
  local -a pkgs=()
  dpkg -s libgtk2.0-dev >/dev/null 2>&1 || pkgs+=(libgtk2.0-dev)
  local gdk
  gdk="$(luni_apt_gdk_pixbuf_dev_pkg || true)"
  if [[ -n "$gdk" ]] && ! dpkg -s "$gdk" >/dev/null 2>&1; then
    pkgs+=("$gdk")
  fi
  if [[ ${#pkgs[@]} -eq 0 ]]; then
    ! luni_gtk2_dev_missing
    return $?
  fi
  if ! luni_run_sudo apt-get update -qq; then
    return 1
  fi
  if ! luni_run_sudo apt-get install -y -qq "${pkgs[@]}"; then
    return 1
  fi
  ! luni_gtk2_dev_missing
}