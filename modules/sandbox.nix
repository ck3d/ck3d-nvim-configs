# Sandbox risk model and hardening goals: see docs/sandbox.md
{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) mkOption types;

  cfg = config.sandbox;
in
{
  options.sandbox = {
    pkg = mkOption {
      type = types.package;
      default = config.wrapper.drv;
      description = "Neovim package to wrap";
    };
    drv = mkOption {
      internal = true;
      type = types.package;
    };
  }
  //
    lib.mapAttrs
      (
        _: description:
        mkOption {
          type = types.listOf types.str;
          default = [ ];
          inherit description;
        }
      )
      {
        cacheDirs = "Subdirectories under XDG_CACHE_HOME (and ~/Library/Caches on macOS) allowed for writing";
        stateDirs = "Subdirectories under XDG_STATE_HOME allowed for writing";
        homePaths = "Paths relative to HOME allowed for writing";
      };

  config.sandbox.drv =
    let
      inherit (cfg.pkg.meta) mainProgram;
      isDarwin = pkgs.stdenvNoCC.hostPlatform.isDarwin;

      darwinBaseProfile = ''
        (version 1)
        (deny default)
        (allow file-read*)

        ; Minimal device writes for terminals, PTYs, and /dev/null
        (allow file-write*
          (literal "/dev/null")
          (literal "/dev/zero")
          (literal "/dev/tty")
          (literal "/dev/ptmx")
          (regex #"^/dev/ttys"))

        (deny network*)
        ; Allow local IPC (e.g. Orca) while blocking direct IP connections.
        (allow network-outbound (remote unix-socket))
        ; The system resolver would forward DNS queries, and data encoded in them
        (deny network-outbound (literal "/private/var/run/mDNSResponder"))
        (allow network-bind network-inbound (local unix-socket))

        (allow signal (target same-sandbox))
        (allow process-fork)
        (allow process-exec)

        (allow sysctl-read)
        (allow mach-lookup)
        (allow ipc-posix-shm)

        (allow pseudo-tty)
        (allow file-ioctl)

        (allow system-socket)
      '';

      wrapperText = ''
        #!${lib.getExe pkgs.bash}
        set -euo pipefail

        NVIM=${lib.escapeShellArg (lib.getExe cfg.pkg)}
        REALPATH=${lib.escapeShellArg (lib.getExe' pkgs.coreutils "realpath")}
        MKDIR=${lib.escapeShellArg (lib.getExe' pkgs.coreutils "mkdir")}
        CACHE_DIRS=(${lib.escapeShellArgs (lib.unique cfg.cacheDirs)})
        STATE_DIRS=(${lib.escapeShellArgs (lib.unique cfg.stateDirs)})
        HOME_PATHS=(${lib.escapeShellArgs (lib.unique cfg.homePaths)})
        IS_DARWIN=${if isDarwin then "1" else "0"}
        DARWIN_BASE_PROFILE=${lib.escapeShellArg (lib.optionalString isDarwin darwinBaseProfile)}
        BWRAP=${lib.escapeShellArg (lib.optionalString (!isDarwin) (lib.getExe pkgs.bubblewrap))}
        ${builtins.readFile ./sandbox-wrapper.sh}
      '';

      sandboxTestScript = pkgs.writeShellApplication {
        name = "${cfg.pkg.pname}-sandbox-test";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.gitMinimal
        ];
        text = ''
          NVIM=${lib.escapeShellArg (lib.getExe config.sandbox.drv)}
          UNSANDBOXED_NVIM=${lib.escapeShellArg (lib.getExe cfg.pkg)}
          TOOL_CACHE_DIRS=(${lib.escapeShellArgs (lib.unique cfg.cacheDirs)})
          ${builtins.readFile ./sandbox-test.sh}
        '';
      };
    in
    pkgs.stdenvNoCC.mkDerivation {
      pname = cfg.pkg.pname + "-sandbox";
      inherit (cfg.pkg) version;

      dontUnpack = true;
      dontBuild = true;
      passAsFile = [ "wrapperText" ];
      inherit wrapperText;

      installPhase = ''
        install -Dm755 "$wrapperTextPath" "$out/bin/${mainProgram}"
      '';

      doInstallCheck = true;
      nativeInstallCheckInputs = [ pkgs.shellcheck ];
      installCheckPhase = ''
        shellcheck -s bash "$out/bin/${mainProgram}"
      '';

      passthru = cfg.pkg.passthru // {
        sandboxTest = sandboxTestScript;
        tests =
          (cfg.pkg.passthru.tests or { })
          // lib.optionalAttrs (!isDarwin && config.languages == [ ]) {
            sandbox = pkgs.testers.runNixOSTest {
              name = "${cfg.pkg.pname}-sandbox-test";
              nodes.machine = {
                users.users.tester = {
                  isNormalUser = true;
                  home = "/home/tester";
                };
              };
              testScript = ''
                machine.wait_for_unit("multi-user.target")
                machine.succeed("su - tester -c '${lib.getExe sandboxTestScript}'")
              '';
            };
          };
      };

      meta = {
        inherit mainProgram;
        platforms = if isDarwin then lib.platforms.darwin else pkgs.bubblewrap.meta.platforms;
      };
    };
}
