{ pkgs, ... }:
{
  configs.diffview = {
    after = [ "mini.icons" ];
    plugins = [ pkgs.vimPlugins.diffview-nvim ];
    setup = { };
  };
}
