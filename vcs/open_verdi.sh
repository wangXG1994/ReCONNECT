#!/usr/bin/env bash
# =============================================================================
# Open a ReCONNECT VCS-generated FSDB waveform in Verdi.
#
# Usage:
#   ./vcs/open_verdi.sh <case> [extra verdi args...]
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
BUILD_ROOT="${BUILD_ROOT:-$SCRIPT_DIR/build}"

if [[ $# -lt 1 ]]; then
    echo "Usage: ./vcs/open_verdi.sh <case> [extra verdi args...]" >&2
    exit 2
fi

CASE="$1"
shift
BUILD="$BUILD_ROOT/$CASE"
FSDB="$BUILD/wave.fsdb"

if ! command -v verdi >/dev/null 2>&1; then
    echo "[ERROR] 'verdi' was not found in PATH." >&2
    exit 127
fi

if [[ ! -f "$FSDB" ]]; then
    echo "[ERROR] FSDB not found: $FSDB" >&2
    echo "        Run ./vcs/run_case.sh $CASE first (without --no-wave)." >&2
    exit 1
fi

DBDIR=""
if [[ -d "$BUILD/simv.daidir" ]]; then
    DBDIR="$BUILD/simv.daidir"
elif [[ -d "$BUILD/csrc" ]]; then
    DBDIR="$BUILD/csrc"
fi

if [[ -n "$DBDIR" ]]; then
    echo "[INFO] Opening Verdi: dbdir=$DBDIR fsdb=$FSDB"
    verdi -dbdir "$DBDIR" -ssf "$FSDB" "$@" &
else
    echo "[WARN] VCS design database not found; opening waveform only." >&2
    verdi -ssf "$FSDB" "$@" &
fi

echo "[INFO] Verdi launched in background (PID $!)."
