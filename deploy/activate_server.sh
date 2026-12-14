#!/usr/bin/env bash
set -euo pipefail
cd /opt/xianxia-server
[[ $1 =~ ^srv_[a-f0-9]{32}$ ]] || exit 2
exec 9>.publish.lock
flock -n 9 || { echo "Another release is active" >&2; exit 1; }
engine=./Godot_v4.7.2-stable_linux.x86_64
work=$(mktemp -d .release.XXXXXXXX)
candidate=$work/new
unit=xianxia-server
swapping=0

healthy() {
    local pid previous='' i
    for ((i=0; i<15; i++)); do
        pid=$(systemctl show "$unit" -p MainPID --value) || return 1
        if [[ $pid =~ ^[1-9][0-9]*$ ]] && systemctl is-active --quiet "$unit" &&
            ss -H -ulnp 'sport = :7777' | grep -F "pid=$pid," >/dev/null; then
            if [[ $previous == "$pid" ]]; then return 0; fi
            previous=$pid
        else
            previous=''
        fi
        sleep 1
    done
    return 1
}

finish() {
    local rc=$?
    trap - EXIT HUP INT TERM
    rm -f -- "$1.zip" "$1.sh"
    if (( swapping )) && [[ -d $work/old ]]; then
        echo "Activation failed. Restoring previous app from $work/old" >&2
        if [[ -d app ]]; then mv app "$work/failed"; fi
        mv "$work/old" app
        if ! systemctl restart "$unit" || ! healthy; then
            echo "Rollback unhealthy. Inspect $work and journalctl -u $unit" >&2
            exit 2
        fi
        echo "Previous server restored" >&2
        rc=1
    fi
    rm -rf -- "$work"
    exit "$rc"
}
trap 'finish "$1"' EXIT
trap 'exit 1' HUP INT TERM

unzip -oq "$1.zip" -d "$candidate"
for file in project.godot scenes/{boot,main}.tscn scripts/{boot,main,network_manager}.gd; do
    test -s "$candidate/$file"
done
check_godot() {
    if ! timeout 90 "$engine" --headless --path "$candidate" "$@" >"$work/check.log" 2>&1 ||
        grep -Eq 'SCRIPT ERROR:|^ERROR:|Parse Error:' "$work/check.log"; then
        cat "$work/check.log" >&2
        exit 1
    fi
}
check_godot --import
check_godot --check-only --script res://scripts/boot.gd
check_godot --check-only --script res://scripts/main.gd

swapping=1
mv app "$work/old"
mv "$candidate" app
systemctl restart "$unit"
healthy
swapping=0
echo "Dedicated server is listening on UDP 7777"
