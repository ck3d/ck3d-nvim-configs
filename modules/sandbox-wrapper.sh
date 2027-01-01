RW_PATHS=()

add_rw_path() {
  [ -n "$1" ] || return 0
  RW_PATHS+=("$("$REALPATH" -m -- "$1")")
}

# Create and grant $1/<dir>... The base may be a symlink, but nothing below it:
# a sandboxed process could have planted one to widen the next session's grants.
# Also rejects "..", "." and absolute or malformed names.
add_rw_subdir() {
  local base="$1"
  shift
  [ -n "$base" ] || return 0
  base="$("$REALPATH" -m -- "$base")"
  local dir target
  for dir in "$@"; do
    [ -n "$dir" ] || continue
    target="$base/$dir"
    [ "$("$REALPATH" -m -- "$target")" = "$target" ] || continue
    "$MKDIR" -p -- "$target" 2>/dev/null || continue
    RW_PATHS+=("$target")
  done
}

# Launch directory
launch_dir="$(pwd -P)"
add_rw_path "$launch_dir"

# Common .git directory only for verified linked git worktrees launched at the worktree root:
# the worktree metadata must point back to this very .git file
worktree_common_dir() (
  [ -f .git ] && [ ! -L .git ] || exit 0
  pointer="$(< .git)"
  [[ "$pointer" == "gitdir: "* ]] || exit 0
  gitdir="$("$REALPATH" -e -- "${pointer#gitdir: }" 2>/dev/null)" || exit 0
  common="${gitdir%/worktrees/*}"
  [ "$gitdir" = "$common/worktrees/${gitdir##*/}" ] || exit 0
  [ -f "$common/HEAD" ] && [ -d "$common/objects" ] && [ -d "$common/refs" ] || exit 0

  cd "$gitdir" 2>/dev/null || exit 0
  [ -f commondir ] && [ -f gitdir ] || exit 0
  [ "$("$REALPATH" -e -- "$(< commondir)" 2>/dev/null)" = "$common" ] || exit 0
  [ "$("$REALPATH" -e -- "$(< gitdir)" 2>/dev/null)" = "$launch_dir/.git" ] || exit 0
  printf '%s' "$common"
)
add_rw_path "$(worktree_common_dir)"

# Temp and runtime socket directories
add_rw_path "/tmp"
add_rw_path "${TMPDIR:-}"
add_rw_path "${XDG_RUNTIME_DIR:-}"

# Neovim profile XDG directories (respecting NVIM_APPNAME) + declared per-config paths
appname="${NVIM_APPNAME:-nvim}"
add_rw_subdir "${XDG_CACHE_HOME:-${HOME:+$HOME/.cache}}" "$appname" "${CACHE_DIRS[@]}"
add_rw_subdir "${XDG_STATE_HOME:-${HOME:+$HOME/.local/state}}" "$appname" "${STATE_DIRS[@]}"
add_rw_subdir "${XDG_DATA_HOME:-${HOME:+$HOME/.local/share}}" "$appname"
add_rw_subdir "${HOME:-}" "${HOME_PATHS[@]}"
if [ "$IS_DARWIN" = 1 ]; then
  add_rw_subdir "${HOME:+$HOME/Library/Caches}" "${CACHE_DIRS[@]}"
fi

# Explicit per-session opt-in paths (colon-separated)
IFS=':' read -r -a extra_rw <<< "${NVIM_SANDBOX_RW:-}"
for p in "${extra_rw[@]}"; do
  add_rw_path "$p"
done

# Allow --listen Unix socket path even if outside TMPDIR/XDG_RUNTIME_DIR
prev=""
for arg in "$@"; do
  [ "$arg" != "--" ] || break
  if [ "$prev" = "--listen" ] && [[ "$arg" == */* ]]; then
    sock_dir="$("$REALPATH" -m -- "${arg%/*}/")"
    if [ "$IS_DARWIN" = 1 ]; then
      # Not resolved further: the socket path itself could be a planted symlink
      RW_PATHS+=("$sock_dir/${arg##*/}")
    else
      # bwrap cannot bind a socket that does not exist yet
      RW_PATHS+=("$sock_dir")
    fi
  fi
  prev="$arg"
done

if [ "$IS_DARWIN" = 1 ]; then
  write_rules=""
  root_rules=""
  for p in "${RW_PATHS[@]}"; do
    escaped="${p//\\/\\\\}"
    escaped="${escaped//\"/\\\"}"
    if [ -d "$p" ]; then
      write_rules+="(allow file-write* (subpath \"$escaped\"))"$'\n'
      root_rules+="(deny file-write-unlink (literal \"$escaped\"))"$'\n'
    else
      write_rules+="(allow file-write* (literal \"$escaped\"))"$'\n'
    fi
  done

  # Keep granted directories themselves in place: replacing one with a symlink
  # would redirect the next session's grant. root_rules must follow write_rules.
  profile="${DARWIN_BASE_PROFILE}${write_rules}${root_rules}"

  exec /usr/bin/sandbox-exec -p "$profile" "$NVIM" "$@"
else
  bwrap_args=(
    --ro-bind / /
    --dev /dev
    --proc /proc
    --unshare-net
    --unshare-pid
    --unshare-ipc
    --die-with-parent
  )

  for p in "${RW_PATHS[@]}"; do
    if [ -e "$p" ]; then
      bwrap_args+=(--bind "$p" "$p")
    fi
  done

  exec "$BWRAP" "${bwrap_args[@]}" -- "$NVIM" "$@"
fi
