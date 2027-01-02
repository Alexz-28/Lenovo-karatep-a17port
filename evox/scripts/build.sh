#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROM_DIR="${1:?Usage: build.sh <rom_dir>}"
PRECHECK_TARGETS="${PRECHECK_TARGETS:-}"
DEVICE_CODENAME="${DEVICE_CODENAME:-karatep_mainline}"
BUILD_TARGET="${BUILD_TARGET:-bacon}"
BUILD_TYPE="${BUILD_TYPE:-userdebug}"
WITH_DEXPREOPT_FLAG="${WITH_DEXPREOPT_FLAG:-false}"

cd "$ROM_DIR"

if [[ ! -f .build-manifest-snapshot.xml ]]; then
    echo "==> Capturing pinned manifest snapshot before pruning .repo..."
    if [[ -f .repo/repo/repo ]]; then
        python3 .repo/repo/repo manifest -o .build-manifest-snapshot.xml -r
    else
        repo manifest -o .build-manifest-snapshot.xml -r
    fi
fi

if [[ -d .repo/projects || -d .repo/project-objects || -d .repo/manifests ]]; then
    rm -rf .repo
    mkdir -p .repo/repo
    cat > .repo/repo/repo << 'PY'
#!/usr/bin/env python3
from pathlib import Path
print((Path(__file__).resolve().parents[2] / ".build-manifest-snapshot.xml").read_text(), end="")
PY
    chmod +x .repo/repo/repo
fi

bash "${SCRIPT_DIR}/prune_tree.sh" "$ROM_DIR"

export BUILD_USERNAME="${BUILD_USERNAME:-mohamed4k-1}"
export BUILD_HOSTNAME="github-actions"
RAW_USE_CCACHE="${USE_CCACHE:-auto}"
if [[ "$RAW_USE_CCACHE" == "auto" ]]; then
    if [[ " ${BUILD_TARGET} ${PRECHECK_TARGETS} " == *" systemimage"* ]] || [[ " ${BUILD_TARGET} ${PRECHECK_TARGETS} " == *" bacon"* ]]; then
        export USE_CCACHE=0
    else
        export USE_CCACHE=1
    fi
elif [[ "$RAW_USE_CCACHE" == "true" ]] || [[ "$RAW_USE_CCACHE" == "1" ]]; then
    export USE_CCACHE=1
else
    export USE_CCACHE=0
fi
export CCACHE_EXEC="${CCACHE_EXEC:-$(command -v ccache || true)}"
export CCACHE_DIR="${CCACHE_DIR:-/home/runner/.ccache}"
export CCACHE_COMPILERCHECK=content
export CCACHE_SLOPPINESS=time_macros,include_file_mtime,file_macro
export CCACHE_NOHASHDIR=1
export CLANG_DEFAULT_DEBUG_LEVEL=debug_level_0
export SKIP_ABI_CHECKS=true

if [[ "$USE_CCACHE" == "1" ]] && [[ -n "$CCACHE_EXEC" ]]; then
    mkdir -p "$CCACHE_DIR"
    "$CCACHE_EXEC" -M "${CCACHE_MAXSIZE:-3.0G}" >/dev/null
    "$CCACHE_EXEC" -o compression=true -o compression_level=6 >/dev/null
    "$CCACHE_EXEC" -s || true
else
    echo "==> ccache disabled (USE_CCACHE=${USE_CCACHE}) to reserve /dev/root disk headroom."
fi

if [[ "$WITH_DEXPREOPT_FLAG" == "false" ]]; then
    export WITH_DEXPREOPT=false
fi

NPROC="$(nproc --all)"
if [[ -z "${JOBS:-}" ]]; then
    if [[ "$NPROC" -gt 2 ]]; then
        JOBS="$((NPROC - 1))"
    else
        JOBS="${NPROC}"
    fi
fi
export SOONG_NINJA="${SOONG_NINJA:-ninja}"
export NINJA_HIGHMEM_NUM_JOBS="${NINJA_HIGHMEM_NUM_JOBS:-1}"
export _JAVA_OPTIONS="${_JAVA_OPTIONS:--Xmx5g}"
export GOGC="${GOGC:-40}"
export GOMEMLIMIT="${GOMEMLIMIT:-24GiB}"
export GOMAXPROCS="${GOMAXPROCS:-2}"
echo "==> Building with -j${JOBS} (nproc=${NPROC}), SOONG_NINJA=${SOONG_NINJA}, NINJA_HIGHMEM_NUM_JOBS=${NINJA_HIGHMEM_NUM_JOBS}, _JAVA_OPTIONS=${_JAVA_OPTIONS}, GOGC=${GOGC}, GOMEMLIMIT=${GOMEMLIMIT}, GOMAXPROCS=${GOMAXPROCS}"
free -h || true


# --- keep the runner alive: cap the build's RAM with a cgroup so heavy swapping inside the build cannot starve
# --- the runner agent (the hosted runner "lost communication" and died on earlier system image builds).
setup_memory_cap() {
    local cg=/sys/fs/cgroup/evoxbuild total_kb cap_kb
    [[ -f /sys/fs/cgroup/cgroup.controllers ]] || { echo "==> cgroup v2 not available, no memory cap"; return 0; }
    total_kb=$(awk '/MemTotal/{print $2}' /proc/meminfo)
    cap_kb=$(( total_kb - ${RUNNER_RESERVE_MB:-3584} * 1024 ))
    (( cap_kb < 8*1024*1024 )) && cap_kb=$(( 8*1024*1024 ))
    sudo mkdir -p "$cg" || return 0
    echo +memory | sudo tee /sys/fs/cgroup/cgroup.subtree_control >/dev/null 2>&1 || true
    echo "${cap_kb}K" | sudo tee "$cg/memory.max" >/dev/null 2>&1 || { echo "==> could not set memory.max"; return 0; }
    local me=$BASHPID
    echo "$me" | sudo tee "$cg/cgroup.procs" >/dev/null 2>&1 || { echo "==> could not join cgroup"; return 0; }
    echo "==> Build memory capped at $((cap_kb/1024)) MiB (rest is left to the runner); cgroup: $(cat /proc/self/cgroup)"
}
setup_memory_cap || true

# --- live diagnostics: push a small status file to branch diag-<run id>-<target> every 3 minutes, so a dead runner
# --- still leaves a trace of memory, swap, disk and OOM kills.
start_diag() {
    [[ -n "${DIAG_TOKEN:-}" && -n "${GITHUB_REPOSITORY:-}" ]] || return 0
    local d=/tmp/diag br="diag-${GITHUB_RUN_ID:-0}-${BUILD_TARGET}${DIAG_TAG:+-$DIAG_TAG}"
    rm -rf "$d"; mkdir -p "$d"
    (
        set +e +x
        cd "$d"
        git init -q . && git config user.name diag && git config user.email diag@example.invalid
        n=0
        while true; do
            {
                echo "== $(date -u +%H:%M:%SZ) $(free -m | awk '/Mem:/{printf "mem used %s/%s MB avail %s ",$3,$2,$7} /Swap:/{printf "swap %s/%s MB",$3,$2}') load $(cut -d' ' -f1-3 /proc/loadavg) disk $(df -BG --output=avail /home/runner | tail -1 | tr -d ' ')"
                echo "   cgroup mem $(( $(cat /sys/fs/cgroup/evoxbuild/memory.current 2>/dev/null || echo 0)/1048576 ))MB swap $(( $(cat /sys/fs/cgroup/evoxbuild/memory.swap.current 2>/dev/null || echo 0)/1048576 ))MB events: $(tr '\n' ' ' < /sys/fs/cgroup/evoxbuild/memory.events 2>/dev/null)"
                echo "   top: $(ps -eo rss,comm --sort=-rss 2>/dev/null | awk 'NR>1&&NR<=6{printf "%s=%dMB ",$2,$1/1024}')"
                sudo dmesg 2>/dev/null | grep -iE 'out of memory|oom-kill|killed process' | tail -2
            } >> status.txt
            tail -n 500 status.txt > status.tmp && mv status.tmp status.txt
            n=$((n+1))
            if (( n % 3 == 0 )); then
                git add -A >/dev/null 2>&1; git commit -q -m "diag $n" >/dev/null 2>&1
                timeout 40 git push -q -f "https://x-access-token:${DIAG_TOKEN}@github.com/${GITHUB_REPOSITORY}.git" "HEAD:refs/heads/${br}" >/dev/null 2>&1
            fi
            sleep 60
        done
    ) &
    DIAG_PID=$!
    echo "==> diagnostics are pushed to branch ${br}"
}
start_diag || true

set +u
# RisingOS: no bundled Google apps (the light build), and skip its MicroG download hook (403 on CI)
if [ -d vendor/microg ]; then
  export WITH_GMS=false
  rm -f vendor/microg/vendorsetup.sh
  echo "==> RisingOS tree: WITH_GMS=false, MicroG download hook removed"
fi
source build/envsetup.sh
source vendor/lineage/vars/aosp_target_release
lunch "lineage_${DEVICE_CODENAME}-${aosp_target_release}-${BUILD_TYPE}"

protect_runner_worker() {
    local pid
    for pid in $(pgrep -f 'Runner\.(Worker|Listener)' 2>/dev/null || true); do
        sudo renice -n -10 -p "$pid" >/dev/null 2>&1 || true
        sudo ionice -c 2 -n 0 -p "$pid" >/dev/null 2>&1 || true
        printf '%s\n' -900 | sudo tee "/proc/${pid}/oom_score_adj" >/dev/null 2>&1 || true
    done
}

run_mka() {
    protect_runner_worker
    (
        while true; do
            sleep 45
            echo "[heartbeat $(date -u +%H:%M:%SZ)] $(free -h | awk '/Mem:|Swap:/{printf "%s %s/%s ", $1,$3,$2}')| DiskAvail $(df -BG --output=avail . | tail -1 | tr -d ' ')"
        done
    ) &
    local hb_pid=$!
    trap "kill ${hb_pid} 2>/dev/null || true" RETURN
    local rc=0
    if {
        renice -n "${BUILD_NICE:-15}" -p "$BASHPID" >/dev/null 2>&1 || true
        ionice -c "${BUILD_IONICE_CLASS:-3}" -p "$BASHPID" >/dev/null 2>&1 || true
        mka -j"${JOBS}" "$@"
    } 2>&1 | python3 -u "${SCRIPT_DIR}/filter_mka_log.py"; then
        rc=0
    else
        rc=$?
    fi
    kill "${hb_pid}" 2>/dev/null || true
    wait "${hb_pid}" 2>/dev/null || true
    return "${rc}"
}

report_disk_summary() {
    local rc=$?
    echo "==> End-of-build disk summary (exit=${rc}):"
    df -h . || true
    if [[ -d out ]]; then
        du -h --max-depth=2 out 2>/dev/null | sort -hr | head -n 15 || true
    fi
    return "${rc}"
}
trap report_disk_summary EXIT

if [[ -f /swapfile_soong ]]; then
    echo "==> Generating Soong/Kati Ninja files before reclaiming /swapfile_soong..."
    run_mka --skip-ninja
    if [[ "${PLAN_ONLY:-0}" == "1" ]]; then echo "==> Planning finished (PLAN_ONLY), leaving the build to the next step."; exit 0; fi
    sudo swapoff /swapfile_soong
    sudo rm -f /swapfile_soong
    echo "==> Reclaimed /swapfile_soong (maximizing disk headroom for Ninja/packaging):"
    export GOGC=25
    export GOMEMLIMIT=10GiB
    export GOMAXPROCS=2
    free -h || true
    df -h .
fi

if [[ "${PLAN_ONLY:-0}" == "1" ]]; then
    run_mka --skip-ninja
    echo "==> Planning finished (PLAN_ONLY), leaving the build to the next step."; exit 0
fi

if [[ -n "$PRECHECK_TARGETS" ]]; then
    echo "==> Building precheck targets first: ${PRECHECK_TARGETS} with -j${JOBS}"
    run_mka ${PRECHECK_TARGETS}
fi

# Disk guard: when the runner is nearly out of disk, stop ninja cleanly (like Ctrl-C) so the saved state can still be
# written, instead of letting the runner die with nothing saved.
if [[ "${PLAN_ONLY:-0}" != "1" ]]; then
    (
        while sleep 20; do
            avail_mb=$(df -m --output=avail /home/runner 2>/dev/null | tail -1 | tr -dc 0-9)
            if [[ -n "$avail_mb" ]] && (( avail_mb < ${DISK_GUARD_MB:-4500} )); then
                echo "==> DISK GUARD: only ${avail_mb} MB free, stopping the build so its state can be saved"
                pkill -INT -x soong_ui || pkill -INT -x ninja || true
                break
            fi
        done
    ) &
fi

echo "==> Building target: ${BUILD_TARGET} with -j${JOBS}"
attempt=1; max_attempts=3
until run_mka ${BUILD_TARGET}; do
    rc=$?
    if (( rc == 130 || rc == 143 || rc == 124 )); then echo "==> stopped by the time limit (exit ${rc}), not retrying"; exit "$rc"; fi
    if (( attempt >= max_attempts )); then echo "==> giving up after ${attempt} attempts"; exit "$rc"; fi
    attempt=$((attempt+1)); (( JOBS > 1 )) && JOBS=$((JOBS-1))
    echo "==> build stopped (exit ${rc}); resuming where ninja left off, attempt ${attempt}/${max_attempts} with -j${JOBS}"
    free -h || true; sleep 20
done

if [[ " ${BUILD_TARGET} " == *" vendorimage"* ]]; then
    echo "==> Verifying vendor VINTF manifest via checkvintf..."
    run_mka checkvintf
    "${ANDROID_HOST_OUT}/bin/checkvintf" --check-one \
        --dirmap "/vendor:${ANDROID_PRODUCT_OUT}/vendor" \
        --property ro.boot.product.vendor.sku=
fi

if [[ "$USE_CCACHE" == "1" ]] && [[ -n "$CCACHE_EXEC" ]]; then
    echo "==> Final ccache stats:"
    "$CCACHE_EXEC" -s || true
fi
