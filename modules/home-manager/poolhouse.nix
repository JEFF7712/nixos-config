{
  config,
  lib,
  pkgs,
  ...
}:
{
  options.poolhouse.enable = lib.mkEnableOption "the compute pool client and its agent skill" // {
    default = config.ai-tools.enable;
    defaultText = lib.literalExpression "config.ai-tools.enable";
  };

  config = lib.mkIf config.poolhouse.enable {
    home.packages = [ pkgs.poolhouse ];
    home.file.".claude/skills/poolhouse/SKILL.md".source = "${pkgs.poolhouse}/share/poolhouse/SKILL.md";
  };
}
