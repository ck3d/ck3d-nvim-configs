{ pkgs, ... }:
{
  configs.orca = {
    after = [ "leader" ];
    plugins = [ pkgs.vimPlugins.orca-nvim ];
    setup = { };
  };
}
