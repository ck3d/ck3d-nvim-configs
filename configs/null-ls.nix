{
  config,
  pkgs,
  lib,
  nix2nvimrc,
  ...
}:
let
  inherit (config) hasLang;
  hasPrettier = builtins.any hasLang [
    "javascript"
    "markdown"
  ];
  statixCfg = pkgs.writers.writeTOML "statix.yaml" {
    disabled = [
      "repeated_keys"
    ];
  };
in
{
  configs.null-ls = {
    inherit (config.config.lspconfig) after;
    plugins = [
      pkgs.vimPlugins.none-ls-nvim
      pkgs.vimPlugins.plenary-nvim
    ];
    setup.args = {
      sources = map (s: nix2nvimrc.luaExpr ("require'null-ls.builtins'." + s)) (
        lib.optional hasPrettier "formatting.prettier"
        ++ lib.optionals (hasLang "nix") [
          "code_actions.statix"
          "diagnostics.statix.with({ extra_args = { '--config', '${statixCfg}' }})"
        ]
        ++ lib.optionals (hasLang "lua") [
          "formatting.stylua"
        ]
      );
      on_attach = ./lspconfig-on_attach.lua;
    };
    env.PATH.values =
      lib.optional hasPrettier pkgs.prettier
      ++ lib.optional (hasLang "nix") pkgs.statix
      ++ lib.optional (hasLang "lua") pkgs.stylua;
  };
}
