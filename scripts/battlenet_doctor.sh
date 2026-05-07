#!/usr/bin/env bash

set -euo pipefail

usage() {
  cat <<'EOF'
Usage:
  battlenet_doctor.sh status [bottle-name-or-path]
  battlenet_doctor.sh launch-installer [bottle-name-or-path] [locale] [runner]
  battlenet_doctor.sh pin-agent [bottle-name-or-path] <known-good-agent-dir> [blocked-agent-name]
  battlenet_doctor.sh unpin-agent [bottle-name-or-path] [blocked-agent-name]

Defaults:
  bottle-name-or-path defaults to "Battlenet Game"
  locale defaults to "koKR"
  runner defaults to "whisky"
  blocked-agent-name defaults to the newest Agent.<number> folder in the bottle

Examples:
  bash scripts/battlenet_doctor.sh status
  bash scripts/battlenet_doctor.sh launch-installer "Battlenet Game" koKR whisky
  bash scripts/battlenet_doctor.sh pin-agent "Battlenet Game" ~/Downloads/Agent.8916
EOF
}

resolve_bottle_path() {
  local input="${1:-Battlenet Game}"
  if [[ "$input" == /* ]]; then
    printf '%s\n' "$input"
  else
    printf '%s\n' "$HOME/Library/Application Support/GameOnMac/Bottles/$input"
  fi
}

latest_agent_dir() {
  local agent_root="$1"
  find "$agent_root" -maxdepth 1 -type d -name 'Agent.*' 2>/dev/null \
    | sort -V \
    | tail -n 1
}

resolve_runner_root() {
  local runner="${1:-whisky}"
  case "$runner" in
    whisky)
      printf '%s\n' "$HOME/Library/Application Support/com.isaacmarovitz.Whisky/Libraries/Wine"
      ;;
    gptk)
      printf '%s\n' "/Applications/Game Porting Toolkit.app/Contents/Resources/wine"
      ;;
    *)
      echo "Unsupported runner: $runner" >&2
      exit 1
      ;;
  esac
}

ensure_ntlm_auth() {
  local candidate
  for candidate in \
    "/usr/local/bin/ntlm_auth" \
    "/opt/homebrew/bin/ntlm_auth" \
    "/usr/local/opt/samba/bin/ntlm_auth" \
    "/opt/homebrew/opt/samba/bin/ntlm_auth"
  do
    if [[ -x "$candidate" ]]; then
      return 0
    fi
  done

  echo "ntlm_auth is missing. Install Samba first, for example: brew install samba" >&2
  exit 1
}

configure_prefix_for_battlenet() {
  local prefix="$1"
  local runner_root="$2"

  export PATH="/usr/local/bin:$PATH"
  export WINEPREFIX="$prefix"
  export WINEARCH=win64
  export WINEESYNC=1
  export WINEMSYNC=0
  export DYLD_FALLBACK_LIBRARY_PATH="$runner_root/lib/external:${DYLD_FALLBACK_LIBRARY_PATH:-}"

  "$runner_root/bin/wine64" wineboot -u >/dev/null 2>&1 || true
  "$runner_root/bin/wine64" reg add 'HKLM\Software\Microsoft\Windows NT\CurrentVersion' /v CurrentBuild /t REG_SZ /d 19042 /f >/dev/null
  "$runner_root/bin/wine64" reg add 'HKLM\Software\Microsoft\Windows NT\CurrentVersion' /v CurrentBuildNumber /t REG_SZ /d 19042 /f >/dev/null
}

show_status() {
  local bottle_path="$1"
  local agent_root="$bottle_path/drive_c/ProgramData/Battle.net/Agent"
  local launcher="$bottle_path/drive_c/Program Files (x86)/Battle.net/Battle.net Launcher.exe"
  local setup_root="$bottle_path/drive_c/ProgramData/Battle.net/Setup"
  local latest_agent
  latest_agent="$(latest_agent_dir "$agent_root" || true)"

  printf 'Bottle: %s\n' "$bottle_path"
  printf 'Launcher: %s\n' "$( [[ -f "$launcher" ]] && echo installed || echo missing )"
  local ntlm_status="missing"
  if [[ -x /usr/local/bin/ntlm_auth || -x /opt/homebrew/bin/ntlm_auth || -x /usr/local/opt/samba/bin/ntlm_auth || -x /opt/homebrew/opt/samba/bin/ntlm_auth ]]; then
    ntlm_status="ready"
  fi
  printf 'ntlm_auth: %s\n' "$ntlm_status"

  if [[ -d "$agent_root" ]]; then
    printf 'Agent root: %s\n' "$agent_root"
    if [[ -n "$latest_agent" ]]; then
      printf 'Newest agent folder: %s\n' "$(basename "$latest_agent")"
    else
      printf 'Newest agent folder: none\n'
    fi
    find "$agent_root" -maxdepth 1 \( -type d -o -type f \) -name 'Agent*' | sort -V
  else
    printf 'Agent root: missing\n'
  fi

  if [[ -d "$setup_root" ]]; then
    local latest_log
    latest_log="$(find "$setup_root" -type f -name '*.log' | sort | tail -n 1 || true)"
    if [[ -n "$latest_log" ]]; then
      printf '\nLatest setup log: %s\n' "$latest_log"
      tail -n 40 "$latest_log"
    fi
  fi
}

launch_installer() {
  local bottle_path="$1"
  local locale="${2:-koKR}"
  local runner="${3:-whisky}"
  local runner_root
  runner_root="$(resolve_runner_root "$runner")"
  local installer="$bottle_path/Battle.net-Setup.exe"

  ensure_ntlm_auth
  mkdir -p "$bottle_path"
  configure_prefix_for_battlenet "$bottle_path" "$runner_root"

  curl -L -o "$installer" "https://downloader.battle.net/download/getInstallerForGame?os=win&locale=${locale}&version=Live&gameProgram=BATTLENET_APP"

  (
    cd "$bottle_path"
    "$runner_root/bin/wine64" "$installer" \
      "--lang=${locale}" \
      "--installpath=C:\\Program Files (x86)\\Battle.net"
  )
}

pin_agent() {
  local bottle_path="$1"
  local source_dir="$2"
  local explicit_blocked="${3:-}"
  local agent_root="$bottle_path/drive_c/ProgramData/Battle.net/Agent"

  if [[ ! -d "$source_dir" ]]; then
    echo "Known-good agent directory not found: $source_dir" >&2
    exit 1
  fi

  mkdir -p "$agent_root"

  local source_name
  source_name="$(basename "$source_dir")"
  if [[ "$source_name" != Agent.* ]]; then
    echo "Known-good agent directory must be named like Agent.8916" >&2
    exit 1
  fi

  rm -rf "$agent_root/$source_name"
  cp -R "$source_dir" "$agent_root/$source_name"

  local blocked_name="$explicit_blocked"
  if [[ -z "$blocked_name" ]]; then
    local latest_agent
    latest_agent="$(latest_agent_dir "$agent_root" || true)"
    if [[ -n "$latest_agent" ]]; then
      blocked_name="$(basename "$latest_agent")"
    fi
  fi

  if [[ -n "$blocked_name" && "$blocked_name" != "$source_name" ]]; then
    chflags -R nouchg "$agent_root/$blocked_name" 2>/dev/null || true
    rm -rf "$agent_root/$blocked_name"
    touch "$agent_root/$blocked_name"
    chflags uchg "$agent_root/$blocked_name"
    printf 'Pinned %s and blocked %s\n' "$source_name" "$blocked_name"
  else
    printf 'Pinned %s\n' "$source_name"
  fi
}

unpin_agent() {
  local bottle_path="$1"
  local blocked_name="${2:-}"
  local agent_root="$bottle_path/drive_c/ProgramData/Battle.net/Agent"

  if [[ -z "$blocked_name" ]]; then
    blocked_name="$(find "$agent_root" -maxdepth 1 -type f -name 'Agent.*' 2>/dev/null | sort -V | tail -n 1 | xargs -I{} basename "{}" || true)"
  fi

  if [[ -z "$blocked_name" ]]; then
    echo "No immutable blocked agent file found." >&2
    exit 1
  fi

  chflags nouchg "$agent_root/$blocked_name" 2>/dev/null || true
  rm -f "$agent_root/$blocked_name"
  printf 'Removed blocked placeholder: %s\n' "$blocked_name"
}

command_name="${1:-status}"
if [[ "$command_name" == "-h" || "$command_name" == "--help" ]]; then
  usage
  exit 0
fi

bottle_path="$(resolve_bottle_path "${2:-Battlenet Game}")"

case "$command_name" in
  status)
    show_status "$bottle_path"
    ;;
  launch-installer)
    launch_installer "$bottle_path" "${3:-koKR}" "${4:-whisky}"
    ;;
  pin-agent)
    if [[ $# -lt 3 ]]; then
      usage >&2
      exit 1
    fi
    pin_agent "$bottle_path" "$3" "${4:-}"
    ;;
  unpin-agent)
    unpin_agent "$bottle_path" "${3:-}"
    ;;
  *)
    usage >&2
    exit 1
    ;;
esac
