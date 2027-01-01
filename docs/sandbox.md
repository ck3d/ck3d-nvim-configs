# Neovim Sandbox Risk Model

High-level threat model and security goals for [`modules/sandbox.nix`](../modules/sandbox.nix).

## Threat Model & Attack Vectors

- Untrusted repos and files (malicious project configs, LSP/parser/formatter exploits)
- Compromised plugins, LSPs, or tools (supply-chain attacks, data exfiltration)
- Unwanted default behavior (telemetry, unsolicited schema or package downloads)
- Local pivot/escape vectors via shared host resources (filesystem writes, IPC, local sockets)

## Security Goals

- **IP network isolation (enforced)**: no internet, LAN, or localhost TCP/UDP access; on macOS, the system DNS resolver is blocked as well
- **Scoped filesystem writes (enforced)**:
  - Restrict writes to the launch directory
  - Automatically include the common `.git` directory only for verified linked git worktrees launched at the worktree root (subdirectories of repositories receive no parent `.git` grant)
  - Allow tool-declared state and cache directories (respecting the active Neovim profile), never following symlinks below their base directory
  - Allow temp and runtime directories as a whole (`/tmp`, `$TMPDIR`, `$XDG_RUNTIME_DIR`)
  - Allow the `--listen` socket path (on Linux, its whole parent directory)
  - Support explicit per-session opt-in for additional writable paths
- **Process & IPC isolation (partial)**: isolate signals, processes, and IPC; details differ between macOS and Linux due to OS sandbox primitives

## Trust Assumptions & Intentional Trade-offs

- **Unrestricted reads**: editor may read any user-accessible file; egress control relies on network isolation
- **Self-protected host bridges**: local host services (e.g. Orca, clipboard, SSH agent) are allowed assuming each service enforces its own authorization (e.g. YubiKey SSH keys requiring fingerprint per use)
- **Offline trade-off**: online features inside Neovim (e.g. remote schema fetches, package downloads, terminal networking) fail by design
- **Indirect egress residual risks**: data can still leave indirectly via writes to git/synced files, clipboard, or local services with network access

## Known Gaps

- Local host services lacking interactive authorization (e.g. container sockets, broad OS services) can weaken the sandbox boundary
- On Linux, local resolver sockets (e.g. nscd, systemd-resolved) stay reachable, so DNS queries can leak data
- Writable files may be executed outside the sandbox later: `.git/hooks` and `.git/config` (not visible in a git review) and shared tool caches
- Launching from a broad directory such as `$HOME` makes all of it writable

## Out of Scope

- OS, kernel, and sandbox-engine exploits
- Integrity of tracked files in the currently opened project (covered by normal git review)
- Availability / DoS (CPU, RAM, disk exhaustion)
