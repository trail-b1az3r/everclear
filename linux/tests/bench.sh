#!/usr/bin/env bash
# Offline checks of the Portal: Revolution benchmark with fake Steam,
# MangoHud and Proton. Never starts a real game.
set -euo pipefail
scripts=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
mkdir -p "$scratch/bin" "$scratch/GE-Proton11-12" "$scratch/home"
export HOME="$scratch/home" PATH="$scratch/bin:/usr/bin:/bin"
export EVERCLEAR_BENCH_STATE="$scratch/state" EVERCLEAR_BENCH_RESULTS="$scratch/results"
export EVERCLEAR_BENCH_COOLDOWN=0 EVERCLEAR_BENCH_LAUNCH_TIMEOUT=5 WRAP="$scripts/bench-wrap.sh"
export RECORD="$scratch/record"

# Steam starts the launch option with Proton's command, as %command% does.
cat > "$scratch/bin/steam" <<'STUB'
#!/usr/bin/env bash
[[ $1 == -applaunch && $2 == 601360 ]] || exit 2
shift 2
[[ ${NO_WRAP:-0} == 1 ]] && exit 0
exec "$WRAP" "$SCRATCH/GE-Proton11-12/proton" waitforexitandrun revolution.exe "$@"
STUB
printf '#!/usr/bin/env bash\nexec "$@"\n' > "$scratch/bin/mangohud"
# The fake game writes a MangoHud-style log and keeps running until closed.
cat > "$scratch/GE-Proton11-12/proton" <<'STUB'
#!/usr/bin/env bash
folder=$(sed -n 's/^output_folder=//p' "$MANGOHUD_CONFIGFILE")
printf '%s|%s|%s\n' "${PROTON_NO_NTSYNC:-}" "${PROTON_ENABLE_WAYLAND:-}" "$*" >> "$RECORD"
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
chmod +x "$scratch/bin/"* "$scratch/GE-Proton11-12/proton"
export SCRATCH=$scratch

out=$(bash "$scripts/bench-portal.sh" --runs 2 --warmup 0 --duration 1 \
    --profile 'big=DXVK_FRAME_RATE=0' -- +timedemo bench)
printf '%s\n' "$out"
[[ $(wc -l < "$RECORD") == 8 ]] || { echo 'Expected 8 runs'; exit 1; }
grep -qx '1||waitforexitandrun revolution.exe +timedemo bench' "$RECORD"
grep -qx '|1|waitforexitandrun revolution.exe +timedemo bench' "$RECORD"
grep -q 'GE-Proton11-12' <<< "$out"
# 990 frames at 10 ms and 10 at 50 ms: 1000 frames in 10.4 s.
grep -Eq '^default +avg 96\.2 fps, 1% low 20\.0, 0\.1% low 20\.0 \(2 runs\)' <<< "$out"
grep -Eq '^big +avg 96\.2 fps' <<< "$out"
[[ ! -e $scratch/state/current.env ]] || { echo 'State left behind'; exit 1; }
if pgrep -fx 'sleep 301' > /dev/null; then
    echo 'Fake game left running'; exit 1
fi

# Outside a benchmark the wrapper changes nothing.
[[ $("$scripts/bench-wrap.sh" echo plain) == plain ]]

# A game started without the launch option is reported.
if NO_WRAP=1 bash "$scripts/bench-portal.sh" --only --profile 'x=' --runs 1 2> "$scratch/error"; then
    echo 'Unexpected success without the launch option'; exit 1
fi
grep -q 'bench-wrap.sh %command%' "$scratch/error"
if bash "$scripts/bench-portal.sh" --profile 'bad=lower=1' 2> "$scratch/error"; then
    echo 'Unexpected success with a bad profile'; exit 1
fi
grep -q 'Bad variable' "$scratch/error"
echo 'Benchmark checks passed.'
