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

  osdConfig = pkgs.replaceVars ./quickshell/OsdConfig.qml.in {
    osdPosition = cfg.osd.position;
    osdTimeout = toString cfg.osd.timeout;
    osdMargin = toString cfg.osd.margin;
    osdEnabled = lib.boolToString cfg.osd.enable;
    controlCenterEnabled = lib.boolToString cfg.controlCenter.enable;
  };

  configDir = pkgs.runCommand "quickshell-control-center-config" { } ''
    mkdir -p $out
    cp -r ${./quickshell}/. $out/
    rm -f $out/Theme.qml.in $out/OsdConfig.qml.in
    cp ${theme} $out/Theme.qml
    cp ${osdConfig} $out/OsdConfig.qml
  '';
in
{
  options.programs.quickshellControlCenter = {
    enable = lib.mkEnableOption "macOS-style quickshell control center and OSD";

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

    controlCenter = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Enable the control center panel. The waybar entry point is configured separately in hyprland.nix.";
      };
    };

    osd = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Enable the brightness/volume HUD.";
      };

      position = lib.mkOption {
        type = lib.types.enum [
          "top-left"
          "top-center"
          "top-right"
          "center"
          "bottom-left"
          "bottom-center"
          "bottom-right"
        ];
        default = "top-center";
        description = "Where the brightness/volume HUD appears.";
      };

      timeout = lib.mkOption {
        type = lib.types.ints.positive;
        default = 1200;
        description = "How long the HUD stays visible, in milliseconds.";
      };

      margin = lib.mkOption {
        type = lib.types.ints.positive;
        default = 24;
        description = "Distance from the screen edge for anchored HUD positions.";
      };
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
        # Restart when the generated QML changes so a rebuild actually applies
        # control-center edits instead of leaving the old process running.
        X-Restart-Triggers = [ "${configDir}" ];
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
