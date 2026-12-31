{ pkgs, nix2nvimrc, ... }:
let
  inherit (nix2nvimrc) luaExpr;
in
{
  configs."mini.statusline" = {
    plugins = [ pkgs.vimPlugins.mini-statusline ];
    setup.args = {
      content.active = luaExpr ''
        function()
          local statusline = require("mini.statusline")
          local mode, mode_hl = statusline.section_mode({ trunc_width = 120 })
          local git = statusline.section_git({ trunc_width = 40 })
          local diff = statusline.section_diff({ trunc_width = 75 })
          local diagnostics = statusline.section_diagnostics({ trunc_width = 75 })
          local lsp = statusline.section_lsp({ trunc_width = 75 })
          local filename = statusline.section_filename({ trunc_width = 140 })
          local fileinfo = statusline.section_fileinfo({ trunc_width = 120 })
          local location = statusline.section_location({ trunc_width = 75 })
          local search = statusline.section_searchcount({ trunc_width = 75 })
          local orca_status = ""
          if not statusline.is_truncated(100) then
            local orca = package.loaded.orca
            if type(orca) == "table" and type(orca.statusline) == "function" then
              local ok, res = pcall(orca.statusline)
              if ok and type(res) == "string" then
                orca_status = res
              end
            end
          end

          return statusline.combine_groups({
            { hl = mode_hl, strings = { mode } },
            { hl = "MiniStatuslineDevinfo", strings = { git, diff, diagnostics, lsp } },
            "%<",
            { hl = "MiniStatuslineFilename", strings = { filename } },
            "%=",
            { hl = "MiniStatuslineFileinfo", strings = { orca_status, fileinfo } },
            { hl = mode_hl, strings = { search, location } },
          })
        end
      '';
    };
  };
}
