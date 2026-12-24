#!/bin/zsh

set -u

ADB="$HOME/Library/Android/sdk/platform-tools/adb"
SCRCPY="/opt/homebrew/bin/scrcpy"
TARGET_MODEL="SM-F968N"
TARGET_SERIAL="${TARGET_SERIAL:?Set TARGET_SERIAL}"
KNOWN_ADDRESS="${KNOWN_ADDRESS:-}"
LOCK_DIR="/tmp/com.armsone.bk-android-mirror.lock"
SELECT_ABC="${0:A:h}/SelectABC"

export ADB
export PATH="/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin"

notify() {
    /usr/bin/osascript -e "display notification \"$1\" with title \"BK Android Mirror\"" >/dev/null 2>&1
}

if ! /bin/mkdir "$LOCK_DIR" 2>/dev/null; then
    notify "이미 미러링이 실행 중입니다."
    exit 0
fi

INPUT_GUARD_PID=""
cleanup() {
    if [[ -n "$INPUT_GUARD_PID" ]]; then
        /bin/kill "$INPUT_GUARD_PID" >/dev/null 2>&1 || true
        wait "$INPUT_GUARD_PID" 2>/dev/null || true
    fi
    /bin/rm -rf "$LOCK_DIR"
}
trap cleanup EXIT INT TERM

if [[ -x "$SELECT_ABC" ]]; then
    "$SELECT_ABC" >/dev/null 2>&1 &
    INPUT_GUARD_PID=$!
fi

if [[ ! -x "$ADB" || ! -x "$SCRCPY" ]]; then
    notify "adb 또는 scrcpy를 찾을 수 없습니다."
    exit 1
fi

verify_target() {
    local candidate="$1"
    local model serial
    model="$($ADB -s "$candidate" shell getprop ro.product.model 2>/dev/null | /usr/bin/tr -d '\r')"
    serial="$($ADB -s "$candidate" shell getprop ro.serialno 2>/dev/null | /usr/bin/tr -d '\r')"
    [[ "$model" == "$TARGET_MODEL" && "$serial" == "$TARGET_SERIAL" ]]
}

connected_target() {
    $ADB devices -l 2>/dev/null | /usr/bin/awk '$2 == "device" && $0 ~ /model:SM_F968N/ { print $1; exit }'
}

connect_candidate() {
    local candidate="$1"
    [[ -n "$candidate" ]] || return 1
    $ADB connect "$candidate" >/dev/null 2>&1 || true
    verify_target "$candidate"
}

device="$(connected_target)"

if [[ -z "$device" ]] && connect_candidate "$KNOWN_ADDRESS"; then
    device="$KNOWN_ADDRESS"
fi

if [[ -z "$device" ]]; then
    for candidate in $($ADB mdns services 2>/dev/null | /usr/bin/awk '/_adb-tls-connect\._tcp/ { print $NF }'); do
        if connect_candidate "$candidate"; then
            device="$candidate"
            break
        fi
    done
fi

if [[ -z "$device" ]]; then
    for candidate in $(/usr/sbin/arp -a 2>/dev/null | /usr/bin/sed -n 's/.*(\([0-9.]*\)).*/\1:5555/p'); do
        if connect_candidate "$candidate"; then
            device="$candidate"
            break
        fi
    done
fi

if [[ -z "$device" ]]; then
    interface="$(/sbin/route -n get default 2>/dev/null | /usr/bin/awk '/interface:/ { print $2; exit }')"
    local_ip="$(/usr/sbin/ipconfig getifaddr "$interface" 2>/dev/null || true)"
    prefix="${local_ip%.*}"
    if [[ -n "$local_ip" && "$prefix" != "$local_ip" ]]; then
        temp_file="$(/usr/bin/mktemp -t bk-android-mirror)"
        /usr/bin/jot 254 | /usr/bin/awk -v p="$prefix" '{ print p "." $1 ":5555" }' | \
            /usr/bin/xargs -P 32 -n 1 /bin/zsh -c '/usr/bin/nc -z -G 1 "${1%:*}" 5555 >/dev/null 2>&1 && print -r -- "$1"' _ >"$temp_file"
        while IFS= read -r candidate; do
            if connect_candidate "$candidate"; then
                device="$candidate"
                break
            fi
        done <"$temp_file"
        /bin/rm -f "$temp_file"
    fi
fi

if [[ -z "$device" ]]; then
    notify "무선 네트워크에서 SM-F968N을 찾지 못했습니다."
    exit 2
fi

notify "SM-F968N에 연결했습니다."
(
    /bin/sleep 2
    "$ADB" -s "$device" shell settings put secure show_ime_with_hard_keyboard 1 >/dev/null 2>&1 || true
    "$ADB" -s "$device" shell settings put secure show_keyboard_button 1 >/dev/null 2>&1 || true
    current_subtype=$("$ADB" -s "$device" shell settings get secure selected_input_method_subtype 2>/dev/null | /usr/bin/tr -d '\r')
    if [[ "$current_subtype" != "4521984" ]]; then
        "$ADB" -s "$device" shell input keycombination KEYCODE_SHIFT_LEFT KEYCODE_SPACE >/dev/null 2>&1 || true
    fi
) &
"$SCRCPY" -s "$device" --keyboard=uhid --window-title "BK Android Phone"
exit_code=$?
exit "$exit_code"
