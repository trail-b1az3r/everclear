#!/usr/bin/env bash
# Offline checks of the Portal: Revolution benchmark with fake Steam,
# MangoHud, Proton and game. Never starts a real game.
set -euo pipefail
scripts=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
export HOME="$scratch/home" PATH="$scratch/bin:/usr/bin:/bin" SCRATCH=$scratch
steam=$HOME/.local/share/Steam
library="$scratch/Games Library"
mkdir -p "$scratch/bin" "$steam/steamapps" "$steam/compatibilitytools.d"/{GE-Proton11-9,GE-Proton11-12,SteamChoice} \
    "$library/steamapps/common/Proton 10.0" "$scratch/game"
printf '"libraryfolders"\n{\n\t"0"\n\t{\n\t\t"path"\t\t"%s"\n\t}\n\t"1"\n\t{\n\t\t"path"\t\t"%s"\n\t}\n}\n' \
    "$steam" "$library" > "$steam/steamapps/libraryfolders.vdf"
export EVERCLEAR_BENCH_STATE="$scratch/state" EVERCLEAR_BENCH_RESULTS="$scratch/results"
export EVERCLEAR_BENCH_PREFIXES="$scratch/prefixes" EVERCLEAR_BENCH_COOLDOWN=0
export EVERCLEAR_BENCH_LAUNCH_TIMEOUT=5 WRAP="$scripts/bench-wrap.sh" RECORD="$scratch/record"

# Steam runs the launch option with %command%: Proton and the Windows game,
# or the Linux build when Compatibility is off.
cat > "$scratch/bin/steam" <<'STUB'
#!/usr/bin/env bash
[[ $1 == -applaunch && $2 == 601360 ]] || exit 2
shift 2
[[ ${NO_WRAP:-0} == 1 ]] && exit 0
if [[ -f $SCRATCH/native-mode ]]; then
    exec "$WRAP" "$SCRATCH/game/revolution_linux" "$@"
fi
exec "$WRAP" "$HOME/.local/share/Steam/compatibilitytools.d/SteamChoice/proton" waitforexitandrun revolution.exe "$@"
STUB
printf '#!/usr/bin/env bash\nexec "$@"\n' > "$scratch/bin/mangohud"
# The fake game writes a MangoHud-style log and keeps running until closed.
cat > "$scratch/fake-game" <<'STUB'
#!/usr/bin/env bash
folder=$(sed -n 's/^output_folder=//p' "$MANGOHUD_CONFIGFILE")
printf '%s|%s|%s|%s\n' "$0" "${STEAM_COMPAT_DATA_PATH:-}" "${DXVK_CONFIG:-}" "$*" >> "$RECORD"
{
    printf 'os,cpu,gpu,ram,kernel,driver,cpuscheduler\n'
    printf 'Linux,cpu,GTX 1080,16,6.18,580,none\n'
    printf 'fps,frametime,cpu_load,gpu_load\n'
    for ((i = 0; i < 990; i++)); do printf '100,10,1,1\n'; done
    for ((i = 0; i < 10; i++)); do printf '20,50,1,1\n'; done
} > "$folder/revolution_2026-12-14_00-00-00.csv"
printf 'summary\n' > "$folder/revolution_2026-12-14_00-00-00_summary.csv"
exec sleep 301
STUB
for target in "$steam"/compatibilitytools.d/{GE-Proton11-9,GE-Proton11-12,SteamChoice}/proton "$library/steamapps/common/Proton 10.0/proton" \
    "$scratch/game/revolution_linux"; do
    cp "$scratch/fake-game" "$target"
done
chmod +x "$scratch/bin/"* "$steam"/compatibilitytools.d/*/proton "$library/steamapps/common/Proton 10.0/proton" \
    "$scratch/game/revolution_linux"
bench() { bash "$scripts/bench-portal.sh" --warmup 0 --duration 1 "$@"; }

# Without a terminal, native is skipped and the three Proton runners run.
out=$(bench --runs 2 -- +timedemo bench < /dev/null 2> "$scratch/error")
printf '%s\n' "$out"
grep -q 'Skipping native' "$scratch/error"
[[ $(wc -l < "$RECORD") == 6 ]] || { echo 'Expected 6 runs'; exit 1; }
ge="$steam/compatibilitytools.d/GE-Proton11-12/proton"
p10="$library/steamapps/common/Proton 10.0/proton"
grep -Fxq "$ge|$scratch/prefixes/ge||waitforexitandrun revolution.exe +timedemo bench" "$RECORD"
grep -Fxq "$p10|$scratch/prefixes/proton10||waitforexitandrun revolution.exe +timedemo bench" "$RECORD"
grep -Fxq "$ge|$scratch/prefixes/ge|dxgi.hideNvidiaGpu = False|waitforexitandrun revolution.exe +timedemo bench" "$RECORD"
grep -Eq '^ge +1 +GE-Proton11-12 ' <<< "$out"
grep -Eq '^proton10 +1 +Proton 10\.0 ' <<< "$out"
# 990 frames at 10 ms and 10 at 50 ms: 1000 frames in 10.4 s.
grep -Eq '^everclear +avg 96\.2 fps, 1% low 20\.0, 0\.1% low 20\.0 \(2 runs\)' <<< "$out"
grep -Eq '^native +no frames logged' <<< "$out"
[[ ! -e $scratch/state/current.env ]] || { echo 'State left behind'; exit 1; }
if pgrep -fx 'sleep 301' > /dev/null; then echo 'Fake game left running'; exit 1; fi

# Native runs once Steam starts the Linux build...
: > "$RECORD"
touch "$scratch/native-mode"
out=$(EVERCLEAR_BENCH_NATIVE_READY=1 bench --runs 1 --runners native)
grep -Fxq "$scratch/game/revolution_linux|||" "$RECORD"
grep -Eq '^native +avg 96\.2 fps' <<< "$out"
# ...and a Proton runner will not time the Linux build.
if bench --runs 1 --runners ge 2> "$scratch/error" > /dev/null; then
    echo 'Unexpected success for GE-Proton without Proton'; exit 1
fi
grep -q 'without Proton' "$scratch/error"
rm "$scratch/native-mode"
# Native will not time a Proton launch.
if EVERCLEAR_BENCH_NATIVE_READY=1 bench --runs 1 --runners native 2> "$scratch/error" > /dev/null; then
    echo 'Unexpected success for native under Proton'; exit 1
fi
grep -q 'Steam still started Proton' "$scratch/error"

# Outside a benchmark the wrapper changes nothing.
[[ $("$scripts/bench-wrap.sh" echo plain) == plain ]]
# A game started without the launch option is reported.
if NO_WRAP=1 bench --runners ge --runs 1 2> "$scratch/error"; then
    echo 'Unexpected success without the launch option'; exit 1
fi
grep -q 'bench-wrap.sh %command%' "$scratch/error"
if bench --runners ge,dosbox 2> "$scratch/error"; then echo 'Unexpected runner accepted'; exit 1; fi
grep -q 'Unknown runner dosbox' "$scratch/error"
echo 'Benchmark checks passed.'
