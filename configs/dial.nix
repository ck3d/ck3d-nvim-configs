{ pkgs, nix2nvimrc, ... }:
let
  inherit (nix2nvimrc) luaExpr toKeymap;
in
{
  configs.dial = {
    plugins = [ pkgs.vimPlugins.dial-nvim ];
    lua = [
      ''
        local augend = require("dial.augend")
        require("dial.config").augends:register_group({
          default = {
            augend.integer.alias.decimal,
            augend.integer.alias.hex,
            augend.date.alias["%Y-%m-%d"],
            augend.date.alias["%Y/%m/%d"],
            augend.date.alias["%d.%m.%Y"],
            augend.date.alias["%H:%M:%S"],
            augend.date.alias["%H:%M"],
            augend.constant.alias.bool,
            augend.semver.alias.semver,
          },
        })
      ''
    ];
    keymaps = map (toKeymap { silent = true; }) [
      [
        "n"
        "<C-a>"
        (luaExpr "function() require('dial.map').manipulate('increment', 'normal') end")
        { desc = "Increment"; }
      ]
      [
        "n"
        "<C-x>"
        (luaExpr "function() require('dial.map').manipulate('decrement', 'normal') end")
        { desc = "Decrement"; }
      ]
      [
        "n"
        "g<C-a>"
        (luaExpr "function() require('dial.map').manipulate('increment', 'gnormal') end")
        { desc = "Increment (g)"; }
      ]
      [
        "n"
        "g<C-x>"
        (luaExpr "function() require('dial.map').manipulate('decrement', 'gnormal') end")
        { desc = "Decrement (g)"; }
      ]
      [
        "x"
        "<C-a>"
        (luaExpr "function() require('dial.map').manipulate('increment', 'visual') end")
        { desc = "Increment"; }
      ]
      [
        "x"
        "<C-x>"
        (luaExpr "function() require('dial.map').manipulate('decrement', 'visual') end")
        { desc = "Decrement"; }
      ]
      [
        "x"
        "g<C-a>"
        (luaExpr "function() require('dial.map').manipulate('increment', 'gvisual') end")
        { desc = "Increment (g)"; }
      ]
      [
        "x"
        "g<C-x>"
        (luaExpr "function() require('dial.map').manipulate('decrement', 'gvisual') end")
        { desc = "Decrement (g)"; }
      ]
    ];
  };
}
