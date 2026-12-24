#!/usr/bin/env bash
# Great War V2 — Steam Deck / Linux Desktop Mode helper
# Wraps the native Linux build of tgwv2-setup (same C++ source as TGWV2-Setup.exe)
# and prints the Proton version.dll launch option after a successful install.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN="${TGWV2_INSTALLER_BIN:-}"
if [[ -z "${BIN}" ]]; then
    if [[ -x "${SCRIPT_DIR}/tgwv2-setup-linux" ]]; then
        BIN="${SCRIPT_DIR}/tgwv2-setup-linux"
    elif [[ -x "${SCRIPT_DIR}/build/tgwv2-setup-linux" ]]; then
        BIN="${SCRIPT_DIR}/build/tgwv2-setup-linux"
    fi
fi

if [[ -z "${BIN}" || ! -x "${BIN}" ]]; then
    echo "ERROR: tgwv2-setup-linux binary not found (set TGWV2_INSTALLER_BIN or build next to install-linux.sh)" >&2
    exit 1
fi

CMD="${1:-}"
if [[ -z "${CMD}" ]]; then
    "${BIN}"
    exit $?
fi

"${BIN}" "$@"
RC=$?

if [[ "${CMD}" == "install" && "${RC}" -eq 0 ]]; then
    cat <<'EOF'

------------------------------------------------------------
Steam Deck / Linux (Proton) Final Step:
  In Steam: Right-click "The Great War: Western Front"
            -> Properties -> General -> Launch Options
  Paste this exact line:
    WINEDLLOVERRIDES="version=n,b" %command%

  (Harmless if you later uninstall V2: Proton falls back to
   its built-in version.dll automatically.)
------------------------------------------------------------
EOF
fi

exit "${RC}"
