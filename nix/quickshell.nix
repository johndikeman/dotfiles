{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.programs.quickshellControlCenter;

  palette =
    if cfg.colorScheme != null then
      cfg.colorScheme
    else
      (
        config.colorScheme.palette or (throw ''
          programs.quickshellControlCenter: no nix-colors colorScheme is active.
          Import inputs.nix-colors.homeManagerModules.default and set `colorScheme`,
          or pass `programs.quickshellControlCenter.colorScheme`.
        '')
      );

  theme = pkgs.replaceVars ./quickshell/Theme.qml.in (
    lib.mapAttrs' (name: value: lib.nameValuePair name value) palette
  );

  configDir = pkgs.runCommand "quickshell-control-center-config" { } ''
    mkdir -p $out
    cp -r ${./quickshell}/. $out/
    rm -f $out/Theme.qml.in
    cp ${theme} $out/Theme.qml
  '';
in
{
  options.programs.quickshellControlCenter = {
    enable = lib.mkEnableOption "macOS-style quickshell control center";

    autostart = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Start the control center with the Hyprland user session.";
    };

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.quickshell;
      description = "Quickshell package to use.";
    };

    colorScheme = lib.mkOption {
      type = lib.types.nullOr (lib.types.attrsOf lib.types.str);
      default = null;
      description = ''
        Optional base16 palette override. Defaults to the active nix-colors
        `config.colorScheme.palette`, so theme switching keeps working.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    # pactl is used to move individual application streams between sinks.
    home.packages = [
      cfg.package
      pkgs.pipewire
      pkgs.wireplumber
      pkgs.pulseaudio
    ];

    xdg.configFile."quickshell/control-center".source = configDir;

    systemd.user.services.quickshell-control-center = lib.mkIf cfg.autostart {
      Unit = {
        Description = "Quickshell macOS-style control center";
        PartOf = [ "hyprland-session.target" ];
        After = [ "hyprland-session.target" ];
      };
      Service = {
        Type = "simple";
        ExecStart = "${cfg.package}/bin/quickshell -c control-center";
        Restart = "on-failure";
        RestartSec = 2;
      };
      Install.WantedBy = [ "hyprland-session.target" ];
    };
  };
}
