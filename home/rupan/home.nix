_:

{
  home.username = "rupan";
  home.homeDirectory = "/home/rupan";
  home.stateVersion = "25.11";

  home.sessionVariables.EDITOR = "nvim";
  home.sessionVariables.NIX_AGENT_USAGE_LOG = "1";

  programs.home-manager.enable = true;

  # Rendering `man home-configuration.nix` costs about a fifth of every host eval.
  manual.manpages.enable = false;
}
