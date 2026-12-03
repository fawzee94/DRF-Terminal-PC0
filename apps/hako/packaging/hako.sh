#!@shell@
# Starts Hako: the system's Godot runs the exported hako.pck. Paths go
# after "--": Godot hands those to the app.
#
# One window: when Hako is already running, its paths go to the running
# app's inbox instead, and this launch ends before any window opens.
# Same lock and inbox as the app's SingleInstance (standalone/single_instance.gd).
PATH=@path@:$PATH

# the daily app's user folder: Godot's XDG data folder + custom_user_dir_name
data="${XDG_DATA_HOME:-$HOME/.local/share}/hako"
pid=$(cat "$data/running.pid" 2>/dev/null)

if [ -n "$pid" ] && [ -d "/proc/$pid" ]; then
  # absolute: the running app doesn't know this launch's folder
  paths=()
  for arg in "$@"; do
    paths+=("$(realpath -m -- "$arg")")
  done
  mkdir -p "$data/inbox"
  # named like the app's requests: microseconds (17 digits), then our pid
  name="$(printf '%017d' "$(date +%s%6N)")-$$.json"
  # written beside the inbox, then moved in whole: never read half-written
  jq -n '$ARGS.positional' --args "${paths[@]}" > "$data/$name"
  mv "$data/$name" "$data/inbox/$name"
  # the running app takes requests every half second
  for _ in $(seq 20); do
    [ -e "$data/inbox/$name" ] || exit 0
    sleep 0.1
  done
  # nobody took it: the lock was stale (a reused process id)
  rm -f "$data/inbox/$name" "$data/running.pid"
fi

exec @godot@ --main-pack @pck@ -- "$@"
