#!/usr/bin/env bash
# firefox-startup.sh — Firefox login layout (4 Dec 2026, system-setup thread).
#
#   workspace 1: one window, four tabs in this order:
#       1. Gmail        personal  (no container)
#       2. Gmail        BsB container
#       3. Asana        BsB container
#       4. Todoist      personal  (no container)
#   workspace 2: one empty window.
#
# Why a script and not `exec-once = [workspace N] firefox ...`:
#   - Firefox has ONE profile here (sh1zvebo.default-release); "personal" vs "Bitesize Bio" are
#     Multi-Account Containers, which the command line cannot target directly. The extension's
#     own handler does: ext+container:name=<Container>&url=<URL> opens URL in that container.
#   - A second `firefox` call hands off to the running process and exits, so Hyprland's
#     exec-rule (matched on the launched PID) never applies to the second window. Instead each
#     new window is found by its address and moved with movetoworkspacesilent.
#   - The window rule `workspace 2, tag:browser*` sends every Firefox window to 2 first; the
#     ws1 window is moved off it afterwards.
#
# Container tabs are opened only after the first window exists and the extension has had a
# moment to load: on a cold start an ext+container link sent too early shows "unknown protocol".
#
# Log: ~/.local/state/firefox-startup.log

set -u

BSB_CONTAINER="BsB"   # container name as shown in Multi-Account Containers
GMAIL="https://mail.google.com/mail/u/0/"
ASANA="https://app.asana.com/"
TODOIST="https://app.todoist.com/app/today"

LOG="$HOME/.local/state/firefox-startup.log"
mkdir -p "$(dirname "$LOG")"
exec >>"$LOG" 2>&1
echo "=== $(date '+%F %T') firefox-startup"

# URL that opens $2 inside container $1 via Multi-Account Containers.
container_url() { printf 'ext+container:name=%s&url=%s' "$1" "$2"; }

# Addresses of all Firefox windows, one per line, sorted (for comm).
ff_windows() {
  hyprctl clients -j | jq -r '.[] | select(.class == "org.mozilla.firefox") | .address' | sort
}

# Wait up to 20 s for a Firefox window not in $1 (newline list); print its address.
wait_new_window() {
  local before="$1" new
  for _ in $(seq 1 100); do
    new=$(comm -13 <(printf '%s\n' "$before") <(ff_windows) | head -n1)
    if [ -n "$new" ]; then echo "$new"; return 0; fi
    sleep 0.2
  done
  return 1
}

# --- workspace 1: the four-tab window -------------------------------------------------------
before=$(ff_windows)
firefox --new-window "$GMAIL" &
if ! win1=$(wait_new_window "$before"); then
  echo "ERROR: first Firefox window never appeared"; exit 1
fi
hyprctl dispatch movetoworkspacesilent "1,address:$win1"
echo "ws1 window $win1"

sleep 3   # let Multi-Account Containers register its ext+container handler
# --new-tab goes to the window Firefox last saw ACTIVE, and a silent move never activates it:
# without this focus the tabs land in whichever Firefox window was used before (seen 4 Dec when
# the script ran with Fraser's own windows open). Focusing switches the view to ws1, which is
# where a login starts anyway.
hyprctl dispatch focuswindow "address:$win1"
sleep 0.5
for url in "$(container_url "$BSB_CONTAINER" "$GMAIL")" \
           "$(container_url "$BSB_CONTAINER" "$ASANA")" \
           "$TODOIST"; do
  firefox --new-tab "$url"   # goes to the most recently active window: the ws1 one
  sleep 1                    # keep tab order stable
done

# --- workspace 2: an empty window -----------------------------------------------------------
before=$(ff_windows)
firefox --new-window about:blank &
if win2=$(wait_new_window "$before"); then
  hyprctl dispatch movetoworkspacesilent "2,address:$win2"
  echo "ws2 window $win2"
else
  echo "ERROR: second Firefox window never appeared"
fi
