{
  vimUtils,
  fetchFromGitHub,
  nix-update-script,
}:
vimUtils.buildVimPlugin rec {
  pname = "orca.nvim";
  version = "0.5.0";

  src = fetchFromGitHub {
    owner = "AnhVanGiang";
    repo = "orca-neovim";
    tag = "v${version}";
    hash = "sha256-7739lfukJ6XuAQbF0CXjwClM7xHooKHGTq3z5i2Gl+s=";
  };

  nvimRequireCheck = "orca";

  passthru.updateScript = nix-update-script { };
}
