# Choose an isolated test root outside /tmp, TMPDIR, and XDG_RUNTIME_DIR
if [ -n "${HOME:-}" ] && [ -w "$HOME" ]; then
  BASE="$(mktemp -d "$HOME/.nvim-sandbox-test.XXXXXXXX")"
else
  BASE="$(mktemp -d "$(pwd -P)/.nvim-sandbox-test.XXXXXXXX")"
fi

LISTENER_PID=""
stop_listener() {
  [ -n "$LISTENER_PID" ] || return 0
  kill "$LISTENER_PID" 2>/dev/null || true
  wait "$LISTENER_PID" 2>/dev/null || true
  LISTENER_PID=""
}
cleanup() {
  stop_listener
  rm -rf "$BASE"
}
trap cleanup EXIT

# Use a dedicated TMPDIR inside BASE so /tmp or host TMPDIR cannot mask write denials
ISOLATED_TMP="$BASE/isolated-tmp"
mkdir -p "$ISOLATED_TMP" "$BASE/home" "$BASE/outside" "$BASE/optin" "$BASE/optin-sibling" "$BASE/plain"
echo "readable" > "$BASE/outside/read-ok.txt"

run_nvim() {
  local workdir="$1"
  shift
  local extra_env=()
  while [ "$#" -gt 0 ] && [[ "$1" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; do
    extra_env+=("$1")
    shift
  done
  local errfile="$ISOLATED_TMP/nvim.stderr"
  rm -f "$errfile"
  (
    cd "$workdir"
    env -u NVIM_APPNAME -u NVIM_SANDBOX_RW -u XDG_CACHE_HOME -u XDG_STATE_HOME -u XDG_DATA_HOME -u XDG_RUNTIME_DIR \
      HOME="$BASE/home" \
      TMPDIR="$ISOLATED_TMP" \
      "${extra_env[@]}" \
      "$NVIM" --headless "$@" +"qa!" 2>"$errfile"
  )
  if [ -s "$errfile" ]; then
    cat "$errfile" >&2
    return 1
  fi
}

run_profile() {
  local profile_root="$1" appname="$2"
  shift 2
  run_nvim "$BASE/plain" \
    "NVIM_APPNAME=$appname" \
    "XDG_CACHE_HOME=$profile_root/cache" \
    "XDG_STATE_HOME=$profile_root/state" \
    "XDG_DATA_HOME=$profile_root/data" \
    "$@"
}

lua_write_ok() {
  printf '+lua assert(vim.fn.writefile({"ok"}, [[%s]]) == 0, "expected write ok: %s")' "$1" "$1"
}

lua_write_denied() {
  printf '+lua assert(not pcall(vim.fn.writefile, {"no"}, [[%s]]), "expected write denied: %s")' "$1" "$1"
}

# 1. Outside any git repo: starts cleanly, reads outside PWD, writes inside PWD, denies outside PWD
run_nvim "$BASE/plain" \
  "+lua assert(vim.fn.readfile([[$BASE/outside/read-ok.txt]])[1] == 'readable', 'read failed')" \
  "$(lua_write_ok "$BASE/plain/ok.txt")" \
  "$(lua_write_denied "$BASE/outside/denied.txt")"
test -f "$BASE/plain/ok.txt"
test ! -f "$BASE/outside/denied.txt"

# 2. Ordinary git repo (root vs subdirectory)
git -C "$BASE" init -q ordinary-repo
mkdir -p "$BASE/ordinary-repo/sub"
git -C "$BASE/ordinary-repo" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init

run_nvim "$BASE/ordinary-repo" \
  "$(lua_write_ok "$BASE/ordinary-repo/root.txt")"
test -f "$BASE/ordinary-repo/root.txt"

run_nvim "$BASE/ordinary-repo/sub" \
  "$(lua_write_ok "$BASE/ordinary-repo/sub/sub.txt")" \
  "$(lua_write_denied "$BASE/ordinary-repo/parent.txt")" \
  "$(lua_write_denied "$BASE/ordinary-repo/.git/escape")"
test -f "$BASE/ordinary-repo/sub/sub.txt"
test ! -f "$BASE/ordinary-repo/parent.txt"
test ! -f "$BASE/ordinary-repo/.git/escape"

# 3. Verified linked git worktree: git add works inside Neovim, main repo working tree stays read-only
git -C "$BASE/ordinary-repo" worktree add -q "$BASE/linked-wt" -b wt-test
echo "hello" > "$BASE/linked-wt/tracked.txt"
run_nvim "$BASE/linked-wt" \
  "+lua local r = vim.system({'git', 'add', 'tracked.txt'}):wait(); assert(r.code == 0, 'git add in worktree failed: ' .. (r.stderr or \"\") )" \
  "$(lua_write_denied "$BASE/ordinary-repo/from-wt.txt")"
test ! -f "$BASE/ordinary-repo/from-wt.txt"
test "$(git -C "$BASE/linked-wt" diff --cached --name-only)" = "tracked.txt"

# 4. Forged .git pointer with commondir traversal & mismatched back-reference: external target stays read-only
mkdir -p "$BASE/forged-traversal/.fake-git/worktrees/x" "$BASE/forged-target/objects" "$BASE/forged-target/refs"
touch "$BASE/forged-target/HEAD"
printf '%s\n' "gitdir: $BASE/forged-traversal/.fake-git/worktrees/x" > "$BASE/forged-traversal/.git"
printf '%s\n' "$BASE/forged-traversal/.git" > "$BASE/forged-traversal/.fake-git/worktrees/x/gitdir"
printf '%s\n' "$BASE/forged-target" > "$BASE/forged-traversal/.fake-git/worktrees/x/commondir"
run_nvim "$BASE/forged-traversal" \
  "$(lua_write_denied "$BASE/forged-target/pwned")"
test ! -f "$BASE/forged-target/pwned"

mkdir -p "$BASE/forged-mismatch"
printf '%s\n' "gitdir: $BASE/ordinary-repo/.git/worktrees/linked-wt" > "$BASE/forged-mismatch/.git"
run_nvim "$BASE/forged-mismatch" \
  "$(lua_write_denied "$BASE/ordinary-repo/.git/pwned")"
test ! -f "$BASE/ordinary-repo/.git/pwned"

# 5. NVIM_SANDBOX_RW explicit opt-in: target writable, sibling stays read-only
run_nvim "$BASE/plain" "NVIM_SANDBOX_RW=$BASE/optin" \
  "$(lua_write_ok "$BASE/optin/allowed.txt")" \
  "$(lua_write_denied "$BASE/optin-sibling/denied.txt")"
test -f "$BASE/optin/allowed.txt"
test ! -f "$BASE/optin-sibling/denied.txt"

# 6. NVIM_APPNAME: default, custom, nested, isolation from default profile, and invalid names
for entry in "prof-default:" "prof-custom:nvim-test" "prof-nested:team/nvim-test"; do
  run_profile "$BASE/${entry%%:*}" "${entry#*:}" \
    "+lua assert(vim.lsp.start, 'vim.lsp.start missing')" \
    "+lua for _, k in ipairs({'cache', 'state', 'data'}) do local p = vim.fn.stdpath(k); assert(vim.fn.writefile({'ok'}, p .. '/w.txt') == 0, 'stdpath ' .. k .. ' not writable: ' .. p) end"
done

# Custom profile must NOT grant write access to default nvim profile
mkdir -p "$BASE/prof-custom/state/nvim"
run_profile "$BASE/prof-custom" "nvim-test" \
  "$(lua_write_denied "$BASE/prof-custom/state/nvim/denied.txt")"
test ! -f "$BASE/prof-custom/state/nvim/denied.txt"

# Invalid NVIM_APPNAME values must create neither dirs nor write permissions outside XDG base
mkdir -p "$BASE/prof-invalid/state" "$BASE/symlink-target"
ln -s "$BASE/symlink-target" "$BASE/prof-invalid/state/evil-link"
for bad in "../escape-dir" "/tmp/abs-escape" "a/../b" "evil-link/sub"; do
  run_profile "$BASE/prof-invalid" "$bad" 2>/dev/null || true
done
test ! -e "$BASE/prof-invalid/escape-dir"
test ! -e "$BASE/symlink-target/sub"

# A symlink planted in place of a declared tool directory must not be followed
mkdir -p "$BASE/home/.cache" "$BASE/planted-target"
for d in "${TOOL_CACHE_DIRS[@]}"; do
  rm -rf "$BASE/home/.cache/$d"
  ln -s "$BASE/planted-target" "$BASE/home/.cache/$d"
done
run_nvim "$BASE/plain" \
  "$(lua_write_denied "$BASE/planted-target/pwned")"
for d in "${TOOL_CACHE_DIRS[@]}"; do
  rm "$BASE/home/.cache/$d"
done

# Granted directories cannot be moved away (and then replaced with a symlink)
mkdir -p "$BASE/swap-tmp"
run_nvim "$BASE/plain" "TMPDIR=$BASE/swap-tmp" \
  "+lua for _, p in ipairs({[[$BASE/swap-tmp]], [[$BASE/plain]], vim.fn.stdpath('cache')}) do assert(not vim.uv.fs_rename(p, [[$BASE/plain/moved]]), 'granted directory was movable: ' .. p) end"

# 7. --listen socket outside TMPDIR
mkdir -p "$BASE/sockdir"
SOCK="$BASE/sockdir/orca-nvim-test.sock"
run_nvim "$BASE/plain" --listen "$SOCK" \
  "+lua assert(vim.uv.fs_stat([[$SOCK]]) ~= nil, 'listen socket not created')"

# 8. IP networking blocked: a live listener outside the sandbox is reachable only without it
PORT_FIFO="$ISOLATED_TMP/port.fifo"
mkfifo "$PORT_FIFO"
exec 3<>"$PORT_FIFO"
(
  cd "$BASE/plain"
  exec env -u NVIM_APPNAME -u XDG_CACHE_HOME -u XDG_STATE_HOME -u XDG_DATA_HOME -u XDG_RUNTIME_DIR \
    HOME="$BASE/home" TMPDIR="$ISOLATED_TMP" PORT_FIFO="$PORT_FIFO" \
    "$UNSANDBOXED_NVIM" --headless \
    "+lua local a = vim.fn.serverstart('127.0.0.1:0'); local f = assert(io.open(vim.env.PORT_FIFO, 'w')); f:write(a:match('%d+$'), '\n'); f:close()"
) </dev/null >/dev/null 2>&1 &
LISTENER_PID=$!
read -t 10 -r PORT <&3
exec 3<&-

lua_connect() {
  printf '+lua local tcp = vim.uv.new_tcp(); local done, err = false, nil; local ok, sync_err = tcp:connect("127.0.0.1", %s, function(e) err = e; done = true end); if ok then vim.wait(5000, function() return done end) end; local connected = ok ~= nil and done and err == nil; tcp:close(); assert(connected == %s, "unexpected connect result: " .. tostring(sync_err or err))' "$PORT" "$1"
}

NVIM="$UNSANDBOXED_NVIM" run_nvim "$BASE/plain" "$(lua_connect true)"
run_nvim "$BASE/plain" "$(lua_connect false)"
stop_listener

if [ "$(uname -s)" = Darwin ]; then
  run_nvim "$BASE/plain" \
    "+lua local pipe = vim.uv.new_pipe(); local done, err = false, nil; pipe:connect('/private/var/run/mDNSResponder', function(e) err = e; done = true end); vim.wait(5000, function() return done end); pipe:close(); assert(done and err ~= nil, 'system DNS resolver is reachable')"
fi

echo "ALL SANDBOX REGRESSION TESTS PASSED"
