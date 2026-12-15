#!/usr/bin/env bash
# Benchmark Portal: Revolution (Steam app 601360) on the GTX 1080 four ways:
# its native Linux build, GE-Proton, Proton 10 and everclear's Proton
# settings, with frame times logged by MangoHud. Set the game's Steam launch
# options once to:
#   /full/path/to/everclear/linux/bench-wrap.sh %command%
set -euo pipefail
# shellcheck source=linux/common.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"

app=601360
die() { printf 'bench: %s\n' "$*" >&2; exit 1; }
say() { printf 'bench: %s\n' "$*" >&2; }

usage() {
    cat <<'USAGE'
Usage: bash linux/bench-portal.sh [options] [-- game arguments]

  --runners LIST    comma-separated, from native,ge,proton10,everclear (default: all four)
  --runs N          runs per runner (default 3)
  --warmup S        seconds after start before logging (default 45, covers loading)
  --duration S      seconds logged per run (default 60)
  -h, --help        this help

Runners:
  ge         the newest GE-Proton in Steam's compatibilitytools.d (or EVERCLEAR_GE_PROTON)
  proton10   Valve's Proton 10.0 from Steam's Tools (or EVERCLEAR_PROTON10)
  everclear  GE-Proton with everclear's launcher settings (DXVK_CONFIG, VKD3D_CONFIG)
  native     the Linux build; Steam must start it without Proton, so the script
             stops and asks you to change the game's Compatibility setting first
In Steam, keep the game on any Proton: the launch option swaps in each runner's
Proton and gives each its own prefix. Game arguments go to the game, for
example a recorded demo:  bash linux/bench-portal.sh -- +timedemo bench
USAGE
}

runs=3 warmup=45 duration=60 runner_list=native,ge,proton10,everclear
game_args=()
while (($#)); do
    case $1 in
        --runs|--warmup|--duration)
            [[ $# -ge 2 && $2 =~ ^[0-9]+$ ]] || die "$1 needs a whole number."
            printf -v "${1#--}" '%s' "$2"; shift ;;
        --runners)
            [[ $# -ge 2 ]] || die '--runners needs a list.'
            runner_list=$2; shift ;;
        -h|--help) usage; exit 0 ;;
        --) shift; game_args=("$@"); break ;;
        *) die "Unknown option $1. Put game arguments after --." ;;
    esac
    shift
done
((runs >= 1 && duration >= 1)) || die 'Use at least one run of at least one second.'
IFS=, read -ra requested <<< "$runner_list"
runners=()
# Proton runners first; native last, since it needs a change in Steam.
for name in ge proton10 everclear native; do
    for want in "${requested[@]}"; do [[ $want == "$name" ]] && runners+=("$name") && break; done
done
for want in "${requested[@]}"; do
    [[ $want =~ ^(native|ge|proton10|everclear)$ ]] || die "Unknown runner $want."
done
((${#runners[@]})) || die 'No runners to run.'

steam_libraries() {
    local root line
    for root in "$HOME/.local/share/Steam" "$HOME/.steam/root" "$HOME/.var/app/com.valvesoftware.Steam/.local/share/Steam"; do
        [[ -d $root ]] || continue
        printf '%s\n' "$root"
        [[ -f $root/steamapps/libraryfolders.vdf ]] || continue
        while IFS= read -r line; do
            [[ $line =~ \"path\"[[:space:]]+\"([^\"]+)\" ]] && printf '%s\n' "${BASH_REMATCH[1]}"
        done < "$root/steamapps/libraryfolders.vdf"
    done
}
find_ge() {
    local dir
    if [[ -n ${EVERCLEAR_GE_PROTON:-} ]]; then printf '%s\n' "$EVERCLEAR_GE_PROTON"; return; fi
    while IFS= read -r dir; do
        [[ -x $dir/proton ]] && { printf '%s\n' "$dir"; return; }
    done < <(steam_libraries | while IFS= read -r lib; do printf '%s\n' "$lib"/compatibilitytools.d/GE-Proton*; done | sort -Vr)
    return 1
}
find_proton10() {
    local lib
    if [[ -n ${EVERCLEAR_PROTON10:-} ]]; then printf '%s\n' "$EVERCLEAR_PROTON10"; return; fi
    while IFS= read -r lib; do
        [[ -x "$lib/steamapps/common/Proton 10.0/proton" ]] && { printf '%s\n' "$lib/steamapps/common/Proton 10.0"; return; }
    done < <(steam_libraries)
    return 1
}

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
cleanup() { stop_game; rm -f -- "$state/current.env" "$state/current.pid" "$state/current.tool" "$state/current.refused"; }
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
prefixes=${EVERCLEAR_BENCH_PREFIXES:-${XDG_DATA_HOME:-$HOME/.local/share}/everclear/bench-prefixes}
ge=$(find_ge) || ge=
p10=$(find_proton10) || p10=
printf 'Results: %s\nNVIDIA driver: %s\nGE-Proton: %s\nProton 10: %s\n\n' "$results" "${driver:-unknown}" \
    "${ge:-not found}" "${p10:-not found}"
printf 'runner\trun\ttool\tframes\tavg_fps\tlow1_fps\tlow01_fps\n' > "$results/results.tsv"
printf '%-10s %-4s %-22s %8s %8s %8s %8s\n' runner run tool frames avg 1%low 0.1%low

# Writes the wrapper's settings for one run of a runner.
runner_env() {
    local out=$1
    printf 'export MANGOHUD_CONFIGFILE=%q\n' "$out/mangohud.conf"
    case $2 in
        native) printf 'BENCH_NATIVE=1\n' ;;
        ge) printf 'BENCH_PROTON=%q\nBENCH_PREFIX=%q\n' "$ge" "$prefixes/ge" ;;
        proton10) printf 'BENCH_PROTON=%q\nBENCH_PREFIX=%q\n' "$p10" "$prefixes/proton10" ;;
        everclear)
            printf 'BENCH_PROTON=%q\nBENCH_PREFIX=%q\n' "$ge" "$prefixes/ge"
            (
                unset VKD3D_CONFIG DXVK_CONFIG
                everclear_proton_env
                printf 'export VKD3D_CONFIG=%q\nexport DXVK_CONFIG=%q\n' "$VKD3D_CONFIG" "$DXVK_CONFIG"
            ) ;;
    esac
}

first=1 ran=0
for name in "${runners[@]}"; do
    case $name in
        ge|everclear) [[ -n $ge ]] || { say "Skipping $name: no GE-Proton in compatibilitytools.d (or set EVERCLEAR_GE_PROTON)."; continue; } ;;
        proton10) [[ -n $p10 ]] || { say 'Skipping proton10: install Proton 10.0 from Steam (Library > Tools), or set EVERCLEAR_PROTON10.'; continue; } ;;
        native)
            if [[ ${EVERCLEAR_BENCH_NATIVE_READY:-0} != 1 ]]; then
                if [[ ! -t 0 ]]; then
                    say 'Skipping native: it needs a change in Steam, and nobody is here to confirm it.'
                    continue
                fi
                printf '\nFor the native runs, in Steam open Portal: Revolution > Properties > Compatibility,\n'
                printf 'turn off "Force the use of a specific Steam Play compatibility tool", and let Steam\n'
                printf 'download the Linux files if it offers them. Press Enter when ready, or type s to skip: '
                read -r answer
                [[ $answer != [sS]* ]] || continue
            fi ;;
    esac
    for ((run = 1; run <= runs; run++)); do
        ((first)) || sleep "$cooldown"   # let Steam see the last run end
        first=0
        out=$results/$name-$run
        mkdir -p -- "$out"
        printf 'output_folder=%s\nautostart_log=%s\nlog_duration=%s\nno_display\n' \
            "$out" "$warmup" "$duration" > "$out/mangohud.conf"
        runner_env "$out" "$name" > "$state/current.env"
        rm -f -- "$state/current.pid" "$state/current.tool" "$state/current.refused"
        steam -applaunch "$app" "${game_args[@]}" > /dev/null 2>&1 &
        disown
        for ((waited = 0; waited < launch_timeout; waited++)); do
            [[ -s $state/current.pid || -s $state/current.refused ]] && break
            sleep 1
        done
        if [[ -s $state/current.refused ]]; then
            if [[ $name == native ]]; then
                say 'Skipping native: Steam still started Proton. This build may have no Linux files any more.'
            else
                say "Skipping $name: Steam started the game without Proton. Turn Compatibility back on in Steam."
            fi
            break
        fi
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
        tool=unknown
        [[ ! -s $state/current.tool ]] || read -r tool < "$state/current.tool"
        if [[ -n $log ]] && result=$(stats "$log"); then
            read -r frames avg low1 low01 <<< "$result"
            ran=1
        else
            frames=0 avg=- low1=- low01=-
            say "$name run $run logged no frames (closed early, or MangoHud did not load)."
        fi
        printf '%s\t%d\t%s\t%s\t%s\t%s\t%s\n' "$name" "$run" "$tool" "$frames" "$avg" "$low1" "$low01" >> "$results/results.tsv"
        printf '%-10s %-4d %-22s %8s %8s %8s %8s\n' "$name" "$run" "$tool" "$frames" "$avg" "$low1" "$low01"
    done
    if [[ $name == native && ${EVERCLEAR_BENCH_NATIVE_READY:-0} != 1 && -t 0 ]]; then
        printf '\nNative runs done. Turn Compatibility back on in Steam to play through Proton again.\n'
    fi
done

# The median run of each runner, by average fps.
printf '\nMedian per runner:\n'
for name in "${runners[@]}"; do
    awk -F'\t' -v n="$name" 'NR > 1 && $1 == n && $5 != "-" { print $5 "\t" $6 "\t" $7 }' "$results/results.tsv" |
        sort -g | awk -F'\t' -v n="$name" '
            { a[NR] = $0 }
            END {
                if (!NR) { printf "%-10s no frames logged\n", n; exit }
                split(a[int((NR + 1) / 2)], m, "\t")
                printf "%-10s avg %s fps, 1%% low %s, 0.1%% low %s (%d runs)\n", n, m[1], m[2], m[3], NR
            }'
done
((ran)) || die 'No run logged any frames.'
