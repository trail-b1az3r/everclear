#!/usr/bin/env bash
# Steam launch option for the Portal: Revolution benchmark (bench-portal.sh):
#   /full/path/to/everclear/linux/bench-wrap.sh %command%
# Outside a benchmark run it starts the game unchanged.
set -u
state=${EVERCLEAR_BENCH_STATE:-${XDG_STATE_HOME:-$HOME/.local/state}/everclear/bench}
[[ -f $state/current.env ]] || exec "$@"
# Written by bench-portal.sh: the profile's variables and MangoHud's config.
# shellcheck source=/dev/null
source "$state/current.env"
for arg in "$@"; do
    if [[ $arg == */proton ]]; then
        tool=${arg%/proton}
        printf '%s\n' "${tool##*/}" > "$state/current.tool"
    fi
done
# Job control gives the game its own process group, so the benchmark can
# close every process it started once MangoHud has written its log.
set -m
mangohud "$@" &
child=$!
printf '%s\n' "$child" > "$state/current.pid"
wait "$child"
