#!/usr/bin/env bash
# =============================================================================
# Run multiple ReCONNECT VCS + Verdi cases.
#
# Usage:
#   ./vcs/run_all.sh [--clean] [--no-wave] [case ...|all]
#
# Default smoke set: router_4x4 mesh_2x2 mesh_4x4 torus_4x4 ring_4
# "all" expands to the 17 configurations from ReCONNECT test/Makefile.
# =============================================================================
set -uo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

usage() {
    cat <<'EOF'
Usage: ./vcs/run_all.sh [--clean] [--no-wave] [case ...|all]

Cases:
  router_4x4 router_8x8 ring_4 ring_8 double_ring_4
  mesh_2x2 mesh_4x4 torus_2x2 torus_4x4 dtorus_2x2
  butterfly_k2_n2 butterfly_k4_n2 fat_tree_k2_n2 fat_tree_k4_n2
  router_4x4_ser2 router_4x4_clkcross2 fully_connected_4x2

Options:
  --clean     Pass --clean to run_case.sh for every case.
  --no-wave   Run without FSDB waveform dumping.
  -h, --help  Show this help.

With no case arguments, runs:
  router_4x4 mesh_2x2 mesh_4x4 torus_4x4 ring_4
With "all", runs all 17 regression configurations.
EOF
}

ALL_CASES=(
    router_4x4 router_8x8 ring_4 ring_8 double_ring_4
    mesh_2x2 mesh_4x4 torus_2x2 torus_4x4 dtorus_2x2
    butterfly_k2_n2 butterfly_k4_n2 fat_tree_k2_n2 fat_tree_k4_n2
    router_4x4_ser2 router_4x4_clkcross2 fully_connected_4x2
)

OPTS=()
CASES=()

while [[ $# -gt 0 ]]; do
    case "$1" in
        --clean)
            OPTS+=("--clean")
            shift
            ;;
        --no-wave)
            OPTS+=("--no-wave")
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        all)
            CASES+=("${ALL_CASES[@]}")
            shift
            ;;
        -*)
            echo "[ERROR] Unknown option: $1" >&2
            usage >&2
            exit 2
            ;;
        *)
            CASES+=("$1")
            shift
            ;;
    esac
done

if [[ ${#CASES[@]} -eq 0 ]]; then
    CASES=(router_4x4 mesh_2x2 mesh_4x4 torus_4x4 ring_4)
fi

PASS=0
FAIL=0
FAILED=()

for c in "${CASES[@]}"; do
    echo ""
    echo "============================================================"
    echo "[CASE] $c"
    echo "============================================================"

    if "$SCRIPT_DIR/run_case.sh" ${OPTS[@]+"${OPTS[@]}"} "$c"; then
        PASS=$((PASS + 1))
    else
        rc=$?
        FAIL=$((FAIL + 1))
        FAILED+=("$c")
        echo "[FAIL] $c (exit code $rc)"
    fi
done

echo ""
echo "============================================================"
echo "Summary: $PASS PASS, $FAIL FAIL"
if [[ ${#FAILED[@]} -gt 0 ]]; then
    echo "Failed : ${FAILED[*]}"
fi
echo "============================================================"

if [[ "$FAIL" -gt 0 ]]; then
    exit 1
fi
exit 0
