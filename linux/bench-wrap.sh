#!/usr/bin/env bash
# Steam launch option for the Portal: Revolution benchmark (bench-portal.sh):
#   /full/path/to/everclear/linux/bench-wrap.sh %command%
# Outside a benchmark run it starts the game unchanged.
set -u
state=${EVERCLEAR_BENCH_STATE:-${XDG_STATE_HOME:-$HOME/.local/state}/everclear/bench}
[[ -f $state/current.env ]] || exec "$@"
BENCH_PROTON='' BENCH_PREFIX='' BENCH_NATIVE=0
# Written by bench-portal.sh: the runner, its variables and MangoHud's config.
# shellcheck source=/dev/null
source "$state/current.env"

cmd=() proton=''
for arg in "$@"; do
    if [[ $arg == */proton ]]; then
        # Swap Steam's chosen Proton for this runner's.
        [[ -z $BENCH_PROTON ]] || arg=$BENCH_PROTON/proton
        proton=${arg%/proton}
    fi
    cmd+=("$arg")
done
if ((BENCH_NATIVE)); then
    if [[ -n $proton ]]; then
        echo proton > "$state/current.refused"   # Steam started Proton, not the Linux build
        exit 1
    fi
    echo native > "$state/current.tool"
else
    if [[ -z $proton ]]; then
        echo native > "$state/current.refused"   # no Proton to swap
        exit 1
    fi
    printf '%s\n' "${proton##*/}" > "$state/current.tool"
    if [[ -n $BENCH_PREFIX ]]; then
        # Each Proton gets its own prefix, so none is upgraded or downgraded by another.
        mkdir -p -- "$BENCH_PREFIX"
        export STEAM_COMPAT_DATA_PATH=$BENCH_PREFIX
    fi
fi
# Job control gives the game its own process group, so the benchmark can
# close every process it started once MangoHud has written its log.
set -m
mangohud "${cmd[@]}" &
child=$!
printf '%s\n' "$child" > "$state/current.pid"
wait "$child"
