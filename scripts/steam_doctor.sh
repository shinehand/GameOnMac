#!/usr/bin/env bash

set -euo pipefail

usage() {
  cat <<'EOF'
Usage:
  steam_doctor.sh status [bottle-name-or-path]
  steam_doctor.sh repair [bottle-name-or-path]
  steam_doctor.sh launch [bottle-name-or-path]

Defaults:
  bottle-name-or-path defaults to "Steam Game"

Examples:
  bash scripts/steam_doctor.sh status
  bash scripts/steam_doctor.sh repair "Steam Game"
  bash scripts/steam_doctor.sh launch "$HOME/Library/Application Support/GameOnMac/Bottles/Steam Game"
EOF
}

resolve_bottle_path() {
  local input="${1:-Steam Game}"
  if [[ "$input" == /* ]]; then
    printf '%s\n' "$input"
  else
    printf '%s\n' "$HOME/Library/Application Support/GameOnMac/Bottles/$input"
  fi
}

find_executable() {
  local candidate
  for candidate in "$@"; do
    if [[ -x "$candidate" ]]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  return 1
}

detect_wine_root() {
  local candidate
  local candidates=(
    "/Applications/Game Porting Toolkit.app/Contents/Resources/wine"
    "/usr/local/opt/game-porting-toolkit"
    "/opt/homebrew/opt/game-porting-toolkit"
  )

  for candidate in "${candidates[@]}"; do
    if [[ -x "$candidate/bin/wine64" ]]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done

  return 1
}

print_header() {
  printf '\n== %s ==\n' "$1"
}

command_name="${1:-status}"
if [[ "$command_name" == "-h" || "$command_name" == "--help" ]]; then
  usage
  exit 0
fi

bottle_path="$(resolve_bottle_path "${2:-Steam Game}")"
steam_dir="$bottle_path/drive_c/Program Files (x86)/Steam"
steam_exe="$steam_dir/Steam.exe"
config_path="$steam_dir/steam.cfg"
logs_dir="$steam_dir/logs"
crash_marker="$steam_dir/.crash"

if [[ ! -d "$bottle_path" ]]; then
  echo "Bottle not found: $bottle_path" >&2
  exit 1
fi

if [[ ! -d "$steam_dir" ]]; then
  echo "Steam directory not found: $steam_dir" >&2
  exit 1
fi

wine_root="$(detect_wine_root || true)"
wine64_path="$(find_executable \
  "${wine_root:+$wine_root/bin/wine64}" \
  "/usr/local/bin/wine64" \
  "/opt/homebrew/bin/wine64" \
  "$(command -v wine64 2>/dev/null || true)" || true)"
wineserver_path="$(find_executable \
  "${wine_root:+$wine_root/bin/wineserver}" \
  "$(command -v wineserver 2>/dev/null || true)" || true)"
ntlm_auth_path="$(find_executable \
  "/usr/local/bin/ntlm_auth" \
  "/opt/homebrew/bin/ntlm_auth" \
  "/opt/local/bin/ntlm_auth" \
  "$(command -v ntlm_auth 2>/dev/null || true)" || true)"

export WINEPREFIX="$bottle_path"
if [[ -n "$wine_root" && -d "$wine_root/lib/external" ]]; then
  export DYLD_FALLBACK_LIBRARY_PATH="$wine_root/lib/external:${DYLD_FALLBACK_LIBRARY_PATH:-}"
fi

show_status() {
  print_header "Steam Doctor Status"
  printf 'Bottle: %s\n' "$bottle_path"
  printf 'Steam.exe: %s\n' "$steam_exe"
  printf 'wine64: %s\n' "${wine64_path:-missing}"
  printf 'wineserver: %s\n' "${wineserver_path:-missing}"
  printf 'ntlm_auth: %s\n' "${ntlm_auth_path:-missing}"
  printf 'steam.cfg: %s\n' "$config_path"

  if [[ -f "$config_path" ]]; then
    print_header "steam.cfg"
    cat "$config_path"
  else
    echo "steam.cfg is missing"
  fi

  if [[ -f "$crash_marker" ]]; then
    print_header "Crash Marker"
    echo "Steam crash marker exists: $crash_marker"
  fi

  if [[ -f "$logs_dir/console_log.txt" ]]; then
    print_header "console_log.txt"
    grep -n "Failed creating offscreen shared JS context" "$logs_dir/console_log.txt" || true
  fi

  if [[ -f "$logs_dir/webhelper.txt" ]]; then
    print_header "webhelper.txt"
    grep -n "startcount=" "$logs_dir/webhelper.txt" | tail -n 10 || true
  fi

  if [[ -z "$ntlm_auth_path" ]]; then
    print_header "Runtime Warning"
    echo "ntlm_auth is missing. Steam login and embedded web views may fail."
    echo "Install it with: brew install samba"
  fi
}

repair_steam() {
  print_header "Repairing Steam"

  if [[ -n "$wineserver_path" ]]; then
    "$wineserver_path" -k >/dev/null 2>&1 || true
  fi

  rm -f "$crash_marker"
  mkdir -p "$logs_dir"
  mkdir -p "$steam_dir/appcache" "$steam_dir/depotcache"
  rm -rf "$steam_dir/appcache"/* "$steam_dir/depotcache"/*

  cat >"$config_path" <<'EOF'
BootStrapperInhibitAll=enable
BootStrapperForceSelfUpdate=disable
EOF

  echo "Steam caches cleared and compatibility config rewritten."

  if [[ -z "$ntlm_auth_path" ]]; then
    echo "Warning: ntlm_auth is still missing."
    echo "Install it with: brew install samba"
  fi
}

launch_steam() {
  if [[ -z "$wine64_path" ]]; then
    echo "wine64 not found. Install GPTK or make wine64 available in PATH." >&2
    exit 1
  fi

  repair_steam

  print_header "Launching Steam"
  (
    cd "$bottle_path"
    "$wine64_path" \
      "C:\\Program Files (x86)\\Steam\\steam.exe" \
      -noverifyfiles \
      -nobootstrapupdate \
      -skipinitialbootstrap \
      -norepairfiles \
      -overridepackageurl \
      "http://web.archive.org/web/20250306194830if_/media.steampowered.com/client"
  )
}

case "$command_name" in
  status)
    show_status
    ;;
  repair)
    repair_steam
    show_status
    ;;
  launch)
    launch_steam
    ;;
  *)
    usage >&2
    exit 1
    ;;
esac
