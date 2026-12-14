#!/usr/bin/env bash
# Benchmark Portal: Revolution (Steam app 601360) under Proton on the GTX 1080,
# one run per settings profile, with frame times logged by MangoHud.
# Set the game's Steam launch options once to:
#   /full/path/to/everclear/linux/bench-wrap.sh %command%
set -euo pipefail

app=601360
die() { printf 'bench: %s\n' "$*" >&2; exit 1; }

usage() {
    cat <<'USAGE'
Usage: bash linux/bench-portal.sh [options] [-- game arguments]

  --runs N          runs per profile (default 3)
  --warmup S        seconds after start before logging (default 45, covers loading)
  --duration S      seconds logged per run (default 60)
  --profile 'NAME=VAR=value VAR2=value'
                    add a profile; repeatable
  --only            run only the --profile ones, not the built-in set
  -h, --help        this help

Built-in profiles: default (GE-Proton as it ships), no-ntsync
(PROTON_NO_NTSYNC=1) and wayland (PROTON_ENABLE_WAYLAND=1).
Game arguments go to Portal: Revolution, for example a recorded demo:
  bash linux/bench-portal.sh -- +timedemo bench
Pick the Proton version in Steam (Properties > Compatibility) and rerun to
compare versions; each result names the Proton it used.
USAGE
}

runs=3 warmup=45 duration=60 only=0
profiles=() game_args=()
while (($#)); do
    case $1 in
        --runs|--warmup|--duration)
            [[ $# -ge 2 && $2 =~ ^[0-9]+$ ]] || die "$1 needs a whole number."
            printf -v "${1#--}" '%s' "$2"; shift ;;
        --profile)
            (($# >= 2)) || die '--profile needs NAME=VAR=value ...'
            profiles+=("$2"); shift ;;
        --only) only=1 ;;
        -h|--help) usage; exit 0 ;;
        --) shift; game_args=("$@"); break ;;
        *) die "Unknown option $1. Put game arguments after --." ;;
    esac
    shift
done
((runs >= 1 && duration >= 1)) || die 'Use at least one run of at least one second.'
if ((!only)); then
    profiles=('default=' 'no-ntsync=PROTON_NO_NTSYNC=1' 'wayland=PROTON_ENABLE_WAYLAND=1' "${profiles[@]}")
fi
((${#profiles[@]})) || die 'No profiles to run.'
for spec in "${profiles[@]}"; do
    [[ ${spec%%=*} =~ ^[A-Za-z0-9_-]+$ && $spec == *=* ]] || die "Bad profile name in: $spec"
    read -ra vars <<< "${spec#*=}"
    for assignment in "${vars[@]}"; do
        [[ $assignment =~ ^[A-Z_][A-Z0-9_]*=[^[:space:]]*$ ]] || die "Bad variable in profile: $assignment"
    done
done

command -v steam > /dev/null || die 'Steam is not installed or not on PATH.'
command -v mangohud > /dev/null || die 'Install MangoHud (on Arch: sudo pacman -S mangohud).'

state=${EVERCLEAR_BENCH_STATE:-${XDG_STATE_HOME:-$HOME/.local/state}/everclear/bench}
results=${EVERCLEAR_BENCH_RESULTS:-${XDG_DATA_HOME:-$HOME/.local/share}/everclear/bench}/$(date +%Y%m%d-%H%M%S)
launch_timeout=${EVERCLEAR_BENCH_LAUNCH_TIMEOUT:-180}
cooldown=${EVERCLEAR_BENCH_COOLDOWN:-15}
mkdir -p -- "$state" "$results"
chmod 700 -- "$state"
[[ ! -f $state/current.env ]] || die "Another benchmark seems to be running. If not, delete $state/current.env."

game_pid=
stop_game() {
    local tries
    [[ -n $game_pid ]] || return 0
    kill -TERM -- "-$game_pid" 2> /dev/null || true
    for ((tries = 0; tries < 20; tries++)); do
        kill -0 -- "-$game_pid" 2> /dev/null || { game_pid=; return 0; }
        sleep 1
    done
    kill -KILL -- "-$game_pid" 2> /dev/null || true
    game_pid=
}
cleanup() { stop_game; rm -f -- "$state/current.env" "$state/current.pid" "$state/current.tool"; }
trap cleanup EXIT
trap 'exit 130' INT TERM

# Prints: frames, average fps, 1% low and 0.1% low (the 99th and 99.9th
# percentile frame times as fps). MangoHud logs frame times in milliseconds.
stats() {
    awk -F, '
        !col { for (i = 1; i <= NF; i++) if ($i == "frametime") col = i; next }
        $col ~ /^[0-9.]+$/ && $col > 0 { print $col }' "$1" | sort -g | awk '
        { ft[NR] = $1; sum += $1 }
        END {
            if (NR < 10) exit 1
            p1 = int(NR * 0.99) + 1; if (p1 > NR) p1 = NR
            p01 = int(NR * 0.999) + 1; if (p01 > NR) p01 = NR
            printf "%d %.1f %.1f %.1f\n", NR, 1000 * NR / sum, 1000 / ft[p1], 1000 / ft[p01]
        }'
}

driver=$(sed -n 's/.*Kernel Module[^0-9]*\([0-9][0-9.]*\).*/\1/p' /proc/driver/nvidia/version 2> /dev/null | head -n1) || true
printf 'Results: %s\nNVIDIA driver: %s\n\n' "$results" "${driver:-unknown}"
printf 'profile\trun\tproton\tframes\tavg_fps\tlow1_fps\tlow01_fps\n' > "$results/results.tsv"
printf '%-12s %-4s %-22s %8s %8s %8s %8s\n' profile run proton frames avg 1%low 0.1%low

first=1
for spec in "${profiles[@]}"; do
    name=${spec%%=*}
    for ((run = 1; run <= runs; run++)); do
        ((first)) || sleep "$cooldown"   # let Steam see the last run end
        first=0
        out=$results/$name-$run
        mkdir -p -- "$out"
        printf 'output_folder=%s\nautostart_log=%s\nlog_duration=%s\nno_display\n' \
            "$out" "$warmup" "$duration" > "$out/mangohud.conf"
        {
            printf 'export MANGOHUD_CONFIGFILE=%q\n' "$out/mangohud.conf"
            read -ra vars <<< "${spec#*=}"
            for assignment in "${vars[@]}"; do
                printf 'export %s=%q\n' "${assignment%%=*}" "${assignment#*=}"
            done
        } > "$state/current.env"
        rm -f -- "$state/current.pid" "$state/current.tool"
        steam -applaunch "$app" "${game_args[@]}" > /dev/null 2>&1 &
        disown
        for ((waited = 0; waited < launch_timeout; waited++)); do
            [[ -s $state/current.pid ]] && break
            sleep 1
        done
        [[ -s $state/current.pid ]] ||
            die "The game did not start through bench-wrap.sh within ${launch_timeout}s. Set its Steam launch options to: $(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)/bench-wrap.sh %command%"
        read -r game_pid < "$state/current.pid"
        log=
        for ((waited = 0; waited < warmup + duration + 240; waited++)); do
            for file in "$out"/*.csv; do
                [[ -f $file && $file != *_summary.csv ]] && log=$file
            done
            [[ -z $log ]] || break
            kill -0 -- "-$game_pid" 2> /dev/null || break
            sleep 1
        done
        sleep 3   # let MangoHud finish writing
        stop_game
        proton=unknown
        [[ ! -s $state/current.tool ]] || read -r proton < "$state/current.tool"
        if [[ -n $log ]] && result=$(stats "$log"); then
            read -r frames avg low1 low01 <<< "$result"
        else
            frames=0 avg=- low1=- low01=-
            printf 'bench: %s run %d logged no frames (closed early, or MangoHud did not load).\n' "$name" "$run" >&2
        fi
        printf '%s\t%d\t%s\t%s\t%s\t%s\t%s\n' "$name" "$run" "$proton" "$frames" "$avg" "$low1" "$low01" >> "$results/results.tsv"
        printf '%-12s %-4d %-22s %8s %8s %8s %8s\n' "$name" "$run" "$proton" "$frames" "$avg" "$low1" "$low01"
    done
done

# The median run of each profile, by average fps.
printf '\nMedian per profile:\n'
for spec in "${profiles[@]}"; do
    name=${spec%%=*}
    awk -F'\t' -v n="$name" 'NR > 1 && $1 == n && $5 != "-" { print $5 "\t" $6 "\t" $7 }' "$results/results.tsv" |
        sort -g | awk -F'\t' -v n="$name" '
            { a[NR] = $0 }
            END {
                if (!NR) { printf "%-12s no frames logged\n", n; exit }
                split(a[int((NR + 1) / 2)], m, "\t")
                printf "%-12s avg %s fps, 1%% low %s, 0.1%% low %s (%d runs)\n", n, m[1], m[2], m[3], NR
            }'
done
