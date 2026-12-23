{ pkgs, ... }:

{
  home.username = "root";
  home.homeDirectory = "/root";

  programs.bash.aiModels = {
    fast = "example/example-model";
    default = "example/example-model";
  };

  opencode.personalConfigFile = ./opencode.json;

  home.packages = with pkgs; [
    coreutils
    diffutils
    findutils
    gnutar
    gzip
    gnugrep
    which
    xdg-utils
  ];
}
