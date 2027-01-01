{
  config,
  pkgs,
  lib,
  nix2nvimrc,
  ...
}:
let
  inherit (nix2nvimrc) luaExpr;
  inherit (config) hasLang;

  langs = {
    bash = {
      servers.bashls = { };
      # https://github.com/bash-lsp/bash-language-server?tab=readme-ov-file#dependencies
      packages = [
        pkgs.bash-language-server
        pkgs.shellcheck
        pkgs.shfmt
      ];
    };
    beancount = {
      servers.beancount.init_options.root_file = "Root.beancount";
      packages = [ pkgs.beancount-language-server ];
    };
    cpp = {
      servers.clangd = { };
      packages = [ pkgs.clang-tools ];
      sandbox.cacheDirs = [ "clangd" ];
    };
    css = {
      servers.cssls = { };
      packages = [ pkgs.vscode-langservers-extracted ];
    };
    go = {
      servers.gopls = {
        # nvim-lspconfig's default gopls root_dir calls `go env` via vim.system,
        # which throws ENOENT when `go` is not in PATH.
        root_dir = luaExpr ''
          function(bufnr, on_dir)
            on_dir(vim.fs.root(bufnr, { "go.work", "go.mod", ".git" }))
          end
        '';
      };
      packages = [ pkgs.gopls ];
      sandbox.cacheDirs = [
        "go-build"
        "gopls"
      ];
    };
    html = {
      servers.html = { };
      packages = [ pkgs.vscode-langservers-extracted ];
    };
    javascript = {
      servers.ts_ls = { };
      packages = [
        pkgs.typescript-language-server
        pkgs.nodejs
        pkgs.tsx
      ];
    };
    json = {
      servers.jsonls = { };
      packages = [ pkgs.vscode-langservers-extracted ];
    };
    lua = {
      servers.lua_ls.settings.Lua = ./sumneko_lua.config.lua;
      packages = [
        pkgs.lua-language-server
      ]
      ++ lib.optional (config ? wrapper.pkg.lua) config.wrapper.pkg.lua;
    };
    nickel = {
      servers.nickel_ls = { };
      packages = [
        pkgs.nls
        pkgs.nickel
      ];
    };
    nix = {
      servers.nixd = {
        # https://github.com/nix-community/nixd/blob/main/nixd/docs/configuration.md#where-to-place-the-configuration
        settings.nixd.formatting.command = [ "nixfmt" ];
      };
      packages = [
        pkgs.nixd
        pkgs.nixfmt
      ];
      sandbox.cacheDirs = [ "nix" ];
    };
    python = {
      servers.pyright = { };
      packages = [
        pkgs.pyright
        pkgs.python3
      ];
    };
    rust = {
      servers.rust_analyzer = { };
      # default config of rust-analyzer expects cargo:
      # https://github.com/neovim/nvim-lspconfig/blob/master/lua/lspconfig/configs/rust_analyzer.lua#L58
      packages = [
        pkgs.rust-analyzer
        pkgs.cargo
        # since cargo depends on rustc, lets make it available:
        pkgs.cargo.rustc
      ];
    };
    typst = {
      servers.tinymist = { };
      packages = [
        pkgs.tinymist
        pkgs.typstyle
        pkgs.typst
      ];
      sandbox.cacheDirs = [ "typst" ];
    };
    xml = {
      servers.lemminx.filetypes = [ "xslt" ];
      packages = [ pkgs.lemminx ];
      sandbox.homePaths = [ ".lemminx" ];
    };
    yaml = {
      servers.yamlls = { };
      packages = [ pkgs.yaml-language-server ];
    };
  };

  enabledLangs = lib.filterAttrs (name: _: hasLang name) langs;
  enabledLangList = lib.attrValues enabledLangs;
  servers = lib.concatMapAttrs (_: lang: lang.servers) enabledLangs;
in
{
  configs.lsp = {
    after = [ "global" ];
    plugins = [ pkgs.vimPlugins.nvim-lspconfig ];
    lsp = {
      configs = lib.filterAttrs (_: cfg: cfg != { }) servers;
      enable = lib.attrNames servers;

      keymaps = map (nix2nvimrc.toKeymap { silent = true; }) [
        [
          "n"
          "gD"
          (luaExpr "vim.lsp.buf.declaration")
          { desc = "Goto declaration"; }
        ]
        [
          "n"
          "gd"
          (luaExpr "vim.lsp.buf.definition")
          { desc = "Goto definition"; }
        ]
      ];

      on_attach = ./lsp-on_attach.lua;
    };

    env.PATH.values = lib.concatMap (lang: lang.packages) enabledLangList;
  };

  sandbox = lib.mkMerge (lib.catAttrs "sandbox" enabledLangList);
}
