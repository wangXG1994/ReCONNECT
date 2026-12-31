#!/usr/bin/env bash
# =============================================================================
# VCS + Verdi runner for shashankov/ReCONNECT
#
# Usage:
#   ./vcs/run_case.sh <case> [--clean] [--no-wave]
#
# The testbench top is generic_harness_tb_sim.  A generated wrapper named
# vcs_case_top instantiates that testbench with the selected parameters and
# optionally attaches the FSDB dump tasks.
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd)"
BUILD_ROOT="${BUILD_ROOT:-$SCRIPT_DIR/build}"

usage() {
    cat <<'EOF'
Usage: ./vcs/run_case.sh <case> [--clean] [--no-wave]

Cases (from ReCONNECT test/Makefile regression list):
  router_4x4 router_8x8 ring_4 ring_8 double_ring_4
  mesh_2x2 mesh_4x4 torus_2x2 torus_4x4 dtorus_2x2
  butterfly_k2_n2 butterfly_k4_n2 fat_tree_k2_n2 fat_tree_k4_n2
  router_4x4_ser2 router_4x4_clkcross2 fully_connected_4x2

Aliases:
  router -> router_4x4
  mesh -> mesh_4x4
  torus -> torus_4x4
  ring -> ring_4
  butterfly -> butterfly_k2_n2
  fat_tree -> fat_tree_k2_n2
  fully_connected -> fully_connected_4x2

Options:
  --clean     Remove vcs/build/<case> before compiling.
  --no-wave   Compile/run without FSDB waveform dump.
  -h, --help  Show this help.

Environment overrides:
  PACKET_COUNT              Packets per input (default: 1024)
  LOAD                      Traffic load (default: case preset, normally 0.6)
  TIMEOUT_CYCLES            Simulation cycle timeout (default: PACKET_COUNT*200+100000)
  SERIALIZATION_FACTOR      Default 1
  CLKCROSS_FACTOR           Default 1
  ROUTING_TABLE_PREFIX      Override routing-table directory
  GEN_TABLE=1               Regenerate routing tables even if they already exist
  PYTHON                    Python interpreter (default: python3, then python)
  SIM_TIMEOUT               Wall-clock simulation timeout in seconds (default: 600)
  BUILD_ROOT                Build root directory (default: vcs/build)
  VCS_EXTRA_OPTS            Extra options appended to the vcs command
  VERDI_HOME / NOVAS_HOME   Verdi installation root (needed for FSDB)
  USE_LEGACY_VERDI_PLI=1    Use old "-P novas.tab pli.a" flow (old Verdi)
EOF
}

CASE=""
CLEAN=0
WAVE=1

while [[ $# -gt 0 ]]; do
    case "$1" in
        --clean)
            CLEAN=1
            shift
            ;;
        --no-wave)
            WAVE=0
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        -*)
            echo "[ERROR] Unknown option: $1" >&2
            usage >&2
            exit 2
            ;;
        *)
            if [[ -n "$CASE" ]]; then
                echo "[ERROR] Only one case can be specified at a time." >&2
                usage >&2
                exit 2
            fi
            CASE="$1"
            shift
            ;;
    esac
done

if [[ -z "$CASE" ]]; then
    usage >&2
    exit 2
fi

# Convenience aliases.
case "$CASE" in
    router)           CASE="router_4x4" ;;
    mesh)             CASE="mesh_4x4" ;;
    torus)            CASE="torus_4x4" ;;
    ring)             CASE="ring_4" ;;
    butterfly)        CASE="butterfly_k2_n2" ;;
    fat_tree)         CASE="fat_tree_k2_n2" ;;
    fully_connected)  CASE="fully_connected_4x2" ;;
esac

# Defaults for per-case geometry.  Individual cases override below.
NUM_INPUTS=4
NUM_OUTPUTS=4
NUM_ROWS=2
NUM_COLS=2
K=2
N=2
NUM_ROUTERS=4
CONCENTRATION_FACTOR=1
DEF_LOAD=0.6
DEF_SERIALIZATION_FACTOR=1
DEF_CLKCROSS_FACTOR=1

case "$CASE" in
    router_4x4)
        TOPOLOGY="router"
        NUM_INPUTS=4; NUM_OUTPUTS=4
        ;;
    router_8x8)
        TOPOLOGY="router"
        NUM_INPUTS=8; NUM_OUTPUTS=8
        ;;
    ring_4)
        TOPOLOGY="ring"
        NUM_INPUTS=4; NUM_OUTPUTS=4
        DEF_LOAD=0.4
        ;;
    ring_8)
        TOPOLOGY="ring"
        NUM_INPUTS=8; NUM_OUTPUTS=8
        DEF_LOAD=0.1
        ;;
    double_ring_4)
        TOPOLOGY="double_ring"
        NUM_INPUTS=4; NUM_OUTPUTS=4
        ;;
    mesh_2x2)
        TOPOLOGY="mesh"
        NUM_ROWS=2; NUM_COLS=2
        NUM_INPUTS=4; NUM_OUTPUTS=4
        ;;
    mesh_4x4)
        TOPOLOGY="mesh"
        NUM_ROWS=4; NUM_COLS=4
        NUM_INPUTS=16; NUM_OUTPUTS=16
        ;;
    torus_2x2)
        TOPOLOGY="torus"
        NUM_ROWS=2; NUM_COLS=2
        NUM_INPUTS=4; NUM_OUTPUTS=4
        ;;
    torus_4x4)
        TOPOLOGY="torus"
        NUM_ROWS=4; NUM_COLS=4
        NUM_INPUTS=16; NUM_OUTPUTS=16
        ;;
    dtorus_2x2)
        TOPOLOGY="directional_torus"
        NUM_ROWS=2; NUM_COLS=2
        NUM_INPUTS=4; NUM_OUTPUTS=4
        ;;
    butterfly_k2_n2)
        TOPOLOGY="butterfly"
        K=2; N=2
        NUM_INPUTS=4; NUM_OUTPUTS=4
        ;;
    butterfly_k4_n2)
        TOPOLOGY="butterfly"
        K=4; N=2
        NUM_INPUTS=16; NUM_OUTPUTS=16
        ;;
    fat_tree_k2_n2)
        TOPOLOGY="fat_tree"
        K=2; N=2
        NUM_INPUTS=4; NUM_OUTPUTS=4
        ;;
    fat_tree_k4_n2)
        TOPOLOGY="fat_tree"
        K=4; N=2
        NUM_INPUTS=16; NUM_OUTPUTS=16
        ;;
    router_4x4_ser2)
        TOPOLOGY="router"
        NUM_INPUTS=4; NUM_OUTPUTS=4
        DEF_SERIALIZATION_FACTOR=2
        ;;
    router_4x4_clkcross2)
        TOPOLOGY="router"
        NUM_INPUTS=4; NUM_OUTPUTS=4
        DEF_CLKCROSS_FACTOR=2
        ;;
    fully_connected_4x2)
        TOPOLOGY="fully_connected"
        NUM_ROUTERS=4
        CONCENTRATION_FACTOR=2
        NUM_INPUTS=8; NUM_OUTPUTS=8
        ;;
    *)
        echo "[ERROR] Unknown case: $CASE" >&2
        usage >&2
        exit 2
        ;;
esac

PACKET_COUNT="${PACKET_COUNT:-1024}"
LOAD="${LOAD:-$DEF_LOAD}"
SERIALIZATION_FACTOR="${SERIALIZATION_FACTOR:-$DEF_SERIALIZATION_FACTOR}"
CLKCROSS_FACTOR="${CLKCROSS_FACTOR:-$DEF_CLKCROSS_FACTOR}"
SINGLE_CLOCK="${SINGLE_CLOCK:-$([[ "$CLKCROSS_FACTOR" == "1" ]] && echo 1 || echo 0)}"
SERDES_IN_BUFFER_DEPTH="${SERDES_IN_BUFFER_DEPTH:-4}"
SERDES_OUT_BUFFER_DEPTH="${SERDES_OUT_BUFFER_DEPTH:-32}"
SERDES_EXTRA_SYNC_STAGES="${SERDES_EXTRA_SYNC_STAGES:-0}"
SERDES_FORCE_MLAB="${SERDES_FORCE_MLAB:-0}"
RESET_SYNC_EXTEND_CYCLES="${RESET_SYNC_EXTEND_CYCLES:-2}"
RESET_NUM_OUTPUT_REGISTERS="${RESET_NUM_OUTPUT_REGISTERS:-1}"
PIPELINE_LINKS="${PIPELINE_LINKS:-0}"
EXTRA_PIPELINE_LONG_LINKS="${EXTRA_PIPELINE_LONG_LINKS:-0}"
TIMEOUT_CYCLES="${TIMEOUT_CYCLES:-$((PACKET_COUNT * 200 + 100000))}"

# Default routing table directory follows test/Makefile conventions.
case "$TOPOLOGY" in
    router)
        DEF_PREFIX="$ROOT/routing_tables/router_${NUM_INPUTS}x${NUM_OUTPUTS}/" ;;
    ring)
        DEF_PREFIX="$ROOT/routing_tables/ring_${NUM_INPUTS}/" ;;
    double_ring)
        DEF_PREFIX="$ROOT/routing_tables/double_ring_${NUM_INPUTS}/" ;;
    mesh)
        DEF_PREFIX="$ROOT/routing_tables/mesh_${NUM_ROWS}x${NUM_COLS}/" ;;
    torus)
        DEF_PREFIX="$ROOT/routing_tables/torus_${NUM_ROWS}x${NUM_COLS}/" ;;
    directional_torus)
        DEF_PREFIX="$ROOT/routing_tables/dtorus_${NUM_ROWS}x${NUM_COLS}/" ;;
    butterfly)
        DEF_PREFIX="$ROOT/routing_tables/butterfly_${K}_${N}/" ;;
    fat_tree)
        DEF_PREFIX="$ROOT/routing_tables/fat_tree_${K}_${N}/" ;;
    fully_connected)
        DEF_PREFIX="$ROOT/routing_tables/fully_connected_${NUM_ROUTERS}x${CONCENTRATION_FACTOR}/" ;;
    *)
        echo "[ERROR] Unsupported TOPOLOGY: $TOPOLOGY" >&2
        exit 2
        ;;
esac

ROUTING_TABLE_PREFIX="${ROUTING_TABLE_PREFIX:-$DEF_PREFIX}"
if [[ "$ROUTING_TABLE_PREFIX" != /* ]]; then
    ROUTING_TABLE_PREFIX="$ROOT/$ROUTING_TABLE_PREFIX"
fi
[[ "$ROUTING_TABLE_PREFIX" == */ ]] || ROUTING_TABLE_PREFIX="${ROUTING_TABLE_PREFIX}/"

# -----------------------------------------------------------------------------
# Routing table generation
# -----------------------------------------------------------------------------
table_needed=0
if [[ "${GEN_TABLE:-0}" == "1" || ! -d "$ROUTING_TABLE_PREFIX" ]]; then
    table_needed=1
elif [[ -z "$(find "$ROUTING_TABLE_PREFIX" -maxdepth 1 -type f -name '*.hex' -print -quit)" ]]; then
    table_needed=1
fi

if [[ "$table_needed" == "1" ]]; then
    PYTHON_BIN="${PYTHON:-}"
    if [[ -z "$PYTHON_BIN" ]]; then
        if command -v python3 >/dev/null 2>&1; then
            PYTHON_BIN="python3"
        elif command -v python >/dev/null 2>&1; then
            PYTHON_BIN="python"
        else
            echo "[ERROR] Routing tables are missing and python3/python was not found." >&2
            exit 1
        fi
    fi
    if [[ ! -f "$ROOT/routing_tables/gen_router_table.py" ]]; then
        echo "[ERROR] routing_tables scripts not found under $ROOT/routing_tables" >&2
        exit 1
    fi

    echo "[INFO] Generating routing tables for $TOPOLOGY -> $ROUTING_TABLE_PREFIX"
    case "$TOPOLOGY" in
        router)
            "$PYTHON_BIN" "$ROOT/routing_tables/gen_router_table.py" \
                "$NUM_INPUTS" "$NUM_OUTPUTS" "$ROUTING_TABLE_PREFIX" ;;
        ring)
            "$PYTHON_BIN" "$ROOT/routing_tables/gen_ring_table.py" \
                "$NUM_INPUTS" "$ROUTING_TABLE_PREFIX" ;;
        double_ring)
            "$PYTHON_BIN" "$ROOT/routing_tables/gen_double_ring_table.py" \
                "$NUM_INPUTS" "$ROUTING_TABLE_PREFIX" ;;
        mesh)
            "$PYTHON_BIN" "$ROOT/routing_tables/gen_mesh_table.py" \
                "$NUM_ROWS" "$NUM_COLS" "$ROUTING_TABLE_PREFIX" ;;
        torus)
            "$PYTHON_BIN" "$ROOT/routing_tables/gen_torus_table.py" \
                "$NUM_ROWS" "$NUM_COLS" "$ROUTING_TABLE_PREFIX" ;;
        directional_torus)
            "$PYTHON_BIN" "$ROOT/routing_tables/gen_dtorus_table.py" \
                "$NUM_ROWS" "$NUM_COLS" "$ROUTING_TABLE_PREFIX" ;;
        butterfly)
            "$PYTHON_BIN" "$ROOT/routing_tables/gen_butterfly_table.py" \
                "$K" "$N" "$ROUTING_TABLE_PREFIX" ;;
        fat_tree)
            "$PYTHON_BIN" "$ROOT/routing_tables/gen_fattree_table.py" \
                "$K" "$N" "$ROUTING_TABLE_PREFIX" ;;
        fully_connected)
            "$PYTHON_BIN" "$ROOT/routing_tables/gen_fully_connected_table.py" \
                "$NUM_ROUTERS" "$CONCENTRATION_FACTOR" "$ROUTING_TABLE_PREFIX" ;;
    esac
fi

if ! command -v vcs >/dev/null 2>&1; then
    echo "[ERROR] 'vcs' was not found in PATH. Run this script on a Linux machine with VCS available." >&2
    exit 127
fi

BUILD="$BUILD_ROOT/$CASE"
if [[ "$CLEAN" == "1" ]]; then
    rm -rf -- "$BUILD"
fi
mkdir -p "$BUILD"

# -----------------------------------------------------------------------------
# Verdi / FSDB options
# -----------------------------------------------------------------------------
VCS_OPTS=(
    -full64
    -sverilog
    -mfcu
    -timescale=1ns/1ps
    -debug_access+all
    -kdb
    -lca
)

if [[ "$WAVE" == "1" ]]; then
    VERDI_HOME="${VERDI_HOME:-${NOVAS_HOME:-}}"
    if [[ -z "$VERDI_HOME" ]]; then
        if VERDI_BIN="$(command -v verdi 2>/dev/null)"; then
            VERDI_REAL="$(readlink -f "$VERDI_BIN" 2>/dev/null || printf '%s' "$VERDI_BIN")"
            VERDI_HOME="$(cd -- "$(dirname -- "$VERDI_REAL")/.." && pwd)"
        fi
    fi
    if [[ -z "$VERDI_HOME" || ! -d "$VERDI_HOME" ]]; then
        echo "[ERROR] VERDI_HOME is not set or does not exist." >&2
        echo "        Set VERDI_HOME to the Verdi installation directory, or rerun with --no-wave." >&2
        exit 1
    fi
    export VERDI_HOME

    if [[ "${USE_LEGACY_VERDI_PLI:-0}" == "1" ]]; then
        NOVAS_TAB="${NOVAS_TAB:-}"
        NOVAS_PLI="${NOVAS_PLI:-}"
        if [[ -z "$NOVAS_TAB" || -z "$NOVAS_PLI" ]]; then
            for pli_dir in \
                "$VERDI_HOME/share/PLI/VCS/LINUX64" \
                "$VERDI_HOME/share/PLI/VCS/LINUX" \
                "$VERDI_HOME/share/PLI/VCS/WIN64"; do
                if [[ -f "$pli_dir/novas.tab" && -f "$pli_dir/pli.a" ]]; then
                    NOVAS_TAB="$pli_dir/novas.tab"
                    NOVAS_PLI="$pli_dir/pli.a"
                    break
                fi
            done
        fi
        if [[ -z "$NOVAS_TAB" || -z "$NOVAS_PLI" || ! -f "$NOVAS_TAB" || ! -f "$NOVAS_PLI" ]]; then
            echo "[ERROR] Invalid Verdi PLI files for legacy -P flow." >&2
            exit 1
        fi
        VCS_OPTS+=(-P "$NOVAS_TAB" "$NOVAS_PLI")
    fi
fi

if [[ -n "${VCS_EXTRA_OPTS:-}" ]]; then
    read -r -a __extra_vcs_opts <<< "$VCS_EXTRA_OPTS"
    VCS_OPTS+=("${__extra_vcs_opts[@]}")
fi

# -----------------------------------------------------------------------------
# Generated parameter wrapper and optional FSDB dump
# -----------------------------------------------------------------------------
WRAPPER="$BUILD/vcs_case_top.sv"
{
    echo '`timescale 1ns/1ps'
    echo 'module vcs_case_top;'
    echo '    generic_harness_tb_sim #('
    printf '        .TOPOLOGY("%s"),\n' "$TOPOLOGY"
    printf '        .NUM_INPUTS(%s),\n' "$NUM_INPUTS"
    printf '        .NUM_OUTPUTS(%s),\n' "$NUM_OUTPUTS"
    printf '        .NUM_ROWS(%s),\n' "$NUM_ROWS"
    printf '        .NUM_COLS(%s),\n' "$NUM_COLS"
    printf '        .K(%s),\n' "$K"
    printf '        .N(%s),\n' "$N"
    printf '        .NUM_ROUTERS(%s),\n' "$NUM_ROUTERS"
    printf '        .CONCENTRATION_FACTOR(%s),\n' "$CONCENTRATION_FACTOR"
    printf '        .PACKET_COUNT(%s),\n' "$PACKET_COUNT"
    printf '        .LOAD(%s),\n' "$LOAD"
    printf '        .TIMEOUT_CYCLES(%s),\n' "$TIMEOUT_CYCLES"
    printf '        .ROUTING_TABLE_PREFIX("%s"),\n' "$ROUTING_TABLE_PREFIX"
    printf '        .SERIALIZATION_FACTOR(%s),\n' "$SERIALIZATION_FACTOR"
    printf '        .CLKCROSS_FACTOR(%s),\n' "$CLKCROSS_FACTOR"
    printf '        .SINGLE_CLOCK(%s),\n' "$SINGLE_CLOCK"
    printf '        .SERDES_IN_BUFFER_DEPTH(%s),\n' "$SERDES_IN_BUFFER_DEPTH"
    printf '        .SERDES_OUT_BUFFER_DEPTH(%s),\n' "$SERDES_OUT_BUFFER_DEPTH"
    printf '        .SERDES_EXTRA_SYNC_STAGES(%s),\n' "$SERDES_EXTRA_SYNC_STAGES"
    printf '        .SERDES_FORCE_MLAB(%s),\n' "$SERDES_FORCE_MLAB"
    printf '        .RESET_SYNC_EXTEND_CYCLES(%s),\n' "$RESET_SYNC_EXTEND_CYCLES"
    printf '        .RESET_NUM_OUTPUT_REGISTERS(%s),\n' "$RESET_NUM_OUTPUT_REGISTERS"
    printf '        .PIPELINE_LINKS(%s),\n' "$PIPELINE_LINKS"
    printf '        .EXTRA_PIPELINE_LONG_LINKS(%s)\n' "$EXTRA_PIPELINE_LONG_LINKS"
    echo '    ) tb();'
    if [[ "$WAVE" == "1" ]]; then
        cat <<'EOF'
    initial begin
        $fsdbDumpfile("wave.fsdb");
        $fsdbDumpvars(0, vcs_case_top, "+mda");
    end
EOF
    fi
    echo 'endmodule'
} > "$WRAPPER"

# -----------------------------------------------------------------------------
# Source list (same set as ReCONNECT test/Makefile)
# -----------------------------------------------------------------------------
shopt -s nullglob
SRCS=(
    "$ROOT/test/generic_harness_tb_sim.sv"
    "$ROOT/test/axis_topology_wrapper.sv"
    "$ROOT"/src/*.sv
    "$ROOT"/src/topologies/*.sv
    "$ROOT"/src/fifos/*.sv
    "$ROOT"/test/harness/*.sv
    "$WRAPPER"
)
shopt -u nullglob

echo "[INFO] Case       : $CASE"
echo "[INFO] Topology   : $TOPOLOGY"
echo "[INFO] Inputs/Out : $NUM_INPUTS / $NUM_OUTPUTS"
echo "[INFO] Build dir  : $BUILD"
echo "[INFO] Table      : $ROUTING_TABLE_PREFIX"
echo "[INFO] Packets    : $PACKET_COUNT  Load: $LOAD"
echo "[INFO] Waveform   : $([[ "$WAVE" == "1" ]] && echo 'FSDB (Verdi)' || echo 'disabled')"
echo "[INFO] Compiling..."

cd "$ROOT/test"
if ! vcs \
    "${VCS_OPTS[@]}" \
    +incdir+"$ROOT/src" \
    +incdir+"$ROOT/test" \
    +incdir+"$ROOT/test/harness" \
    -top vcs_case_top \
    "${SRCS[@]}" \
    -o "$BUILD/simv" \
    -Mdir="$BUILD/csrc" \
    -l "$BUILD/compile.log"; then
    echo "[ERROR] VCS compile failed for '$CASE'. See $BUILD/compile.log" >&2
    exit 1
fi

# -----------------------------------------------------------------------------
# Run
# -----------------------------------------------------------------------------
cd "$BUILD"
rm -f "$BUILD/wave.fsdb" "$BUILD/sim.log"

SIM_TIMEOUT="${SIM_TIMEOUT:-600}"
echo "[INFO] Running..."
set +e
if command -v timeout >/dev/null 2>&1; then
    timeout "$SIM_TIMEOUT" ./simv 2>&1 | tee "$BUILD/sim.log"
    RC=${PIPESTATUS[0]}
else
    ./simv 2>&1 | tee "$BUILD/sim.log"
    RC=${PIPESTATUS[0]}
fi
set -e

if [[ "$RC" -eq 124 ]]; then
    echo "[ERROR] Simulation wall-clock timeout (${SIM_TIMEOUT}s). See $BUILD/sim.log" >&2
    exit 124
fi
if [[ "$RC" -ne 0 ]]; then
    echo "[ERROR] Simulation exited with code $RC. See $BUILD/sim.log" >&2
    exit "$RC"
fi

if grep -q "FAILURES DETECTED" "$BUILD/sim.log" || grep -q "^Timeout!" "$BUILD/sim.log" || ! grep -q "TEST PASSED" "$BUILD/sim.log"; then
    echo "[ERROR] Testbench did not report TEST PASSED. See $BUILD/sim.log" >&2
    exit 1
fi

echo "[INFO] PASS."
echo "[INFO] Log    : $BUILD/sim.log"
if [[ "$WAVE" == "1" ]]; then
    if [[ -f "$BUILD/wave.fsdb" ]]; then
        echo "[INFO] FSDB   : $BUILD/wave.fsdb"
        echo "[INFO] Verdi  : ./vcs/open_verdi.sh $CASE"
    else
        echo "[WARN] wave.fsdb was not generated. Check VERDI_HOME/FSDB PLI setup." >&2
    fi
fi
