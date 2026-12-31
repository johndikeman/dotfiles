{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
let
  osdHelper = pkgs.writeShellApplication {
    name = "osd-helper.sh";
    runtimeInputs = [
      pkgs.libnotify
      pkgs.quickshell
    ];
    text = builtins.readFile ../scripts/osd-helper.sh;
  };

  volumeScript = pkgs.writeShellApplication {
    name = "volume.sh";
    runtimeInputs = [
      pkgs.pamixer
      osdHelper
    ];
    text = builtins.readFile ../scripts/volume.sh;
  };

  brightnessScript = pkgs.writeShellApplication {
    name = "brightnessbuttons.sh";
    runtimeInputs = [
      pkgs.brightnessctl
      pkgs.gawk
      osdHelper
    ];
    text = builtins.readFile ../scripts/brightnessbuttons.sh;
  };

  controlCenterStatus = pkgs.writeShellApplication {
    name = "controlcenter-status.sh";
    runtimeInputs = [
      pkgs.pamixer
      pkgs.networkmanager
      pkgs.bluez
      pkgs.gawk
      pkgs.gnused
      pkgs.jq
    ];
    text = builtins.readFile ../scripts/controlcenter-status.sh;
  };

  sysmonPython = pkgs.writeText "waybar-sysmon.py" (
    builtins.readFile ../scripts/waybar-sysmon.py
  );

  sysmon = pkgs.writeShellApplication {
    name = "waybar-sysmon";
    runtimeInputs = [ pkgs.python3 pkgs.librsvg ];
    text = ''
      exec ${pkgs.python3}/bin/python3 ${sysmonPython} \
        --out "$HOME/.cache/waybar/waybar-sysmon.png" \
        --state "$HOME/.cache/waybar/waybar-sysmon-state.json" \
        --cpu-color "#${config.colorScheme.palette.base0A}" \
        --mem-color "#${config.colorScheme.palette.base0D}" \
        --gpu-color "#${config.colorScheme.palette.base0E}" \
        --track-color "#${config.colorScheme.palette.base03}"
    '';
  };

  moonPhasePython = pkgs.writeText "moon-phase.py" (
    builtins.readFile ../scripts/moon-phase.py
  );

  moonPhase = pkgs.writeShellApplication {
    name = "moon-phase";
    runtimeInputs = [ pkgs.python3 ];
    text = ''
      exec ${pkgs.python3}/bin/python3 ${moonPhasePython}
    '';
  };

  # Waybar's control-center entry only makes sense while the panel is enabled.
  controlCenterEnabled =
    config.programs.quickshellControlCenter.controlCenter.enable or false;
in
{
  home.packages = with pkgs; [
    # Essential utilities
    waybar # Status bar
    wofi # Application launcher
    dunst # Notification daemon
    libnotify # Notification library
    awww # Wallpaper
    wl-clipboard # Clipboard manager
    cliphist # clipboard history
    slurp # Screen area selection
    pamixer # Audio control
    brightnessctl # Brightness control
    networkmanagerapplet # Network manager tray
    blueman # Bluetooth manager
    swaylock-effects # Screen locker
    swayidle # Idle management
    kitty # Terminal emulator
    xdg-desktop-portal-hyprland # XDG portal
    polkit_gnome # Authentication agent
    qt5.qtwayland # QT wayland support
    qt6.qtwayland # QT6 wayland support
    adwaita-icon-theme # Icon theme
    papirus-icon-theme # Additional icon theme
    catppuccin-gtk # GTK theme
    hyprshutdown
    hyprsunset
    # Fonts are managed in configuration.nix

    (pkgs.writeShellApplication {
      name = "swww-randomize.sh";
      runtimeInputs = [ awww ];
      text = builtins.readFile ../scripts/swww-randomize.sh;
    })
    osdHelper
    volumeScript
    brightnessScript
    controlCenterStatus
    sysmon
    moonPhase
    pavucontrol
    (pkgs.writeShellApplication {
      name = "modcopypaste.sh";
      runtimeInputs = [
        pkgs.jq
        pkgs.hyprland
        pkgs.coreutils
      ];
      text = builtins.readFile ../scripts/modcopypaste.sh;
    })
    (pkgs.writeShellApplication {
      name = "powermenu.sh";
      runtimeInputs = [
        wofi
        hyprshutdown
      ];
      text = builtins.readFile ../scripts/powermenu.sh;
    })
    (pkgs.writeShellApplication {
      name = "window-switcher.sh";
      runtimeInputs = [
        jq
        wofi
        gawk
      ];
      text = builtins.readFile ../scripts/window-switcher.sh;
    })
    (pkgs.writeShellApplication {
      name = "firefox-history.sh";
      runtimeInputs = [
        sqlite
        wofi
        libnotify
        gawk
      ];
      text = builtins.readFile ../scripts/firefox-history.sh;
    })
  ];

  services.swayidle =
    let
      # Hyprland
      display = status: "hyprctl dispatch dpms ${status}";
    in
    {
      enable = true;
      timeouts = [
        {
          timeout = 300; # in seconds
          command = "${pkgs.libnotify}/bin/notify-send 'monitor turning off in two mins' -t 5000";
        }
        {
          timeout = 420;
          command = display "off";
          resumeCommand = display "on";
        }
      ];
      events = {
        before-sleep = display "off";
        after-resume = display "on";
      };
    };

  # Enable Hyprland
  wayland.windowManager.hyprland = {
    enable = true;
    package = null;
    portalPackage = null;
    systemd = {
      enable = true;
      enableXdgAutostart = true;
    };
    configType = "lua";
    settings = { };

    extraConfig = builtins.readFile (pkgs.replaceVars ./main.lua {
      wallpapers = "${inputs.wallpapers}";
    });

    xwayland = {
      enable = true;
    };
  };

  xdg.configFile."hypr/main.lua".source = pkgs.replaceVars ./main.lua {
    wallpapers = "${inputs.wallpapers}";
  };
  xdg.configFile."hypr/hyprland.conf" = {
    text = "autogenerated = 0";
    force = true;
  };
  xdg.configFile."hypr/colors.lua".source = pkgs.replaceVars ./colors.lua.in {
    base00 = config.colorScheme.palette.base00;
    base01 = config.colorScheme.palette.base01;
    base02 = config.colorScheme.palette.base02;
    base03 = config.colorScheme.palette.base03;
    base04 = config.colorScheme.palette.base04;
    base05 = config.colorScheme.palette.base05;
    base06 = config.colorScheme.palette.base06;
    base07 = config.colorScheme.palette.base07;
    base08 = config.colorScheme.palette.base08;
    base09 = config.colorScheme.palette.base09;
    base0A = config.colorScheme.palette.base0A;
    base0B = config.colorScheme.palette.base0B;
    base0C = config.colorScheme.palette.base0C;
    base0D = config.colorScheme.palette.base0D;
    base0E = config.colorScheme.palette.base0E;
    base0F = config.colorScheme.palette.base0F;
  };

  # Configure waybar
  programs.waybar = {
    enable = true;
    settings = {
      mainBar = {
        layer = "top";
        position = "top";
        modules-left = [
          "hyprland/workspaces"
          "hyprland/window"
        ];
        modules-center = [ "clock" ];
        modules-right =
          (if controlCenterEnabled then [ "custom/controlcenter" ] else [ "network" "pulseaudio" ])
          ++ [
            "custom/sysmon"
            "battery"
            "tray"
            "custom/powermenu"
          ];

        "custom/sysmon" = {
          exec = "waybar-sysmon";
          interval = 2;
          return-type = "json";
          tooltip = true;
          image-path = "${config.home.homeDirectory}/.cache/waybar/waybar-sysmon.png";
          icon-size = 22;
          on-click = "kitty -e btop";
        };

        "custom/controlcenter" = {
          exec = "controlcenter-status.sh";
          interval = 2;
          return-type = "json";
          tooltip = true;
          on-click = "quickshell ipc -c control-center call controlCenter toggle";
          on-click-right = "pavucontrol";
        };

        "custom/powermenu" = {
          exec = "moon-phase";
          interval = 1800;
          return-type = "json";
          tooltip = true;
          on-click = "quickshell ipc -c control-center call controlCenter toggle";
        };

        "hyprland/workspaces" = {
          format = "{name}";
          on-click = "activate";
        };

        "clock" = {
          format = "{:%I:%M %p}";
          format-alt = "{:%Y-%m-%d}";
          tooltip-format = "<big>{:%Y %B}</big>\n<tt><small>{calendar}</small></tt>";
        };

        "cpu" = {
          format = "{usage}% cpu";
          tooltip = false;
        };

        "memory" = {
          format = "{}% mem";
        };

        "battery" = {
          states = {
            "good" = 95;
            "warning" = 30;
            "critical" = 15;
          };
          format = "{capacity}% {icon}";
          format-charging = "{capacity}% ⚡{icon}";
          format-plugged = "{capacity}% ";
          format-alt = "{time} {icon}";
          format-icons = [
            "🪫"
            "🪫"
            "🔋"
            "🔋"
            "🔋"
          ];
        };

        "network" = {
          format-wifi = "🛜 {essid} ({signalStrength}%) ";
          format-ethernet = "{ipaddr}/{cidr} ";
          tooltip-format = "{ifname} via {gwaddr} ";
          format-linked = "{ifname} (No IP) ";
          format-disconnected = "disconnected :(";
          format-alt = "{ifname}: {ipaddr}/{cidr}";
        };

        "pulseaudio" = {
          format = "{volume}% {icon}";
          format-bluetooth = "{volume}% {icon}";
          format-bluetooth-muted = "muted {icon}";
          format-muted = "muted {icon}";
          format-source = "{volume}% ";
          format-source-muted = "";
          format-icons = {
            headphone = "🎧";
            hands-free = "🎧";
            headset = "🎧";
            phone = "📱";
            portable = "📱";
            car = "🚗";
            default = [
              "🎧"
              "🎧"
              "🎧"
            ];
          };
          on-click = "pavucontrol";
        };

        "tray" = {
          icon-size = 18;
          spacing = 10;
        };
      };
    };
    style = pkgs.replaceVars ../css/waybar.css (
      {
        shadow_x = "-3px";
        shadow_y = "3px";
      }
      // lib.attrsets.filterAttrs (
        name: value:
        lib.strings.hasInfix name "base00 base01 base02 base03 base04 base05 base06 base07 base08 base09 base0A base0B base0C base0D base0E base0F"
      ) config.colorScheme.palette
    );
  };

  # Configure wofi application launcher
  programs.wofi = {
    enable = true;
    settings = {
      width = "50%";
      height = "40%";
      location = "center";
      show = "drun";
      prompt = "Search...";
      filter_rate = 100;
      allow_markup = true;
      no_actions = true;
      halign = "fill";
      orientation = "vertical";
      content_halign = "fill";
      insensitive = true;
      allow_images = true;
      image_size = 40;
      gtk_dark = true;
    };
    style = pkgs.replaceVars ../css/wofi.css (
      lib.attrsets.filterAttrs (
        name: value:
        lib.strings.hasInfix name "base00 base01 base02 base03 base04 base05 base06 base07 base08 base09 base0A base0B base0C base0D base0E base0F"
      ) config.colorScheme.palette
    );
  };

  programs.kitty = lib.mkForce {
    enable = true;
    settings = {
      dynamic_background_opacity = true;
      window_padding_width = 10;
      background_opacity = "0.9";
      background_blur = 5;
      background = "#${config.colorScheme.palette.base00}";
      foreground = "#${config.colorScheme.palette.base05}";
      cursor = "#${config.colorScheme.palette.base0A}";
      selection_background = "#${config.colorScheme.palette.base05}";
      # https://github.com/kdrag0n/base16-kitty/blob/master/templates/default.mustache
      color0 = "#${config.colorScheme.palette.base00}";
      color8 = "#${config.colorScheme.palette.base03}";
      color1 = "#${config.colorScheme.palette.base08}";
      color9 = "#${config.colorScheme.palette.base09}";
      color2 = "#${config.colorScheme.palette.base0B}";
      color10 = "#${config.colorScheme.palette.base0A}";
      color3 = "#${config.colorScheme.palette.base0A}";
      color11 = "#${config.colorScheme.palette.base02}";
      color4 = "#${config.colorScheme.palette.base0D}";
      color12 = "#${config.colorScheme.palette.base04}";
      color5 = "#${config.colorScheme.palette.base0E}";
      color13 = "#${config.colorScheme.palette.base06}";
      color6 = "#${config.colorScheme.palette.base0C}";
      color14 = "#${config.colorScheme.palette.base0F}";
      color7 = "#${config.colorScheme.palette.base05}";
      color15 = "#${config.colorScheme.palette.base07}";

      selection_foreground = "#${config.colorScheme.palette.base00}";
    };
  };

  # GTK theme settings
  gtk = {
    enable = true;
    gtk3.extraConfig = {
      gtk-application-prefer-dark-theme = 1;
    };
    gtk4.extraConfig = {
      gtk-application-prefer-dark-theme = 1;
    };
    theme = {
      name = "Catppuccin-Mocha-Standard-Blue-Dark";
      package = pkgs.catppuccin-gtk.override {
        accents = [ "blue" ];
        variant = "mocha";
      };
    };
    gtk4.theme = config.gtk.theme;
    iconTheme = {
      name = "Papirus-Dark";
      package = pkgs.papirus-icon-theme;
    };
    font = {
      name = "Cartograph CF";
      size = 11;
    };
  };

  # Configure environment variables
  home.sessionVariables = {
    # Tell electron apps to use wayland
    NIXOS_OZONE_WL = "1";
    # make firefox use wayland?
    MOZ_ENABLE_WAYLAND = "1";
    # Set default applications
    TERMINAL = "kitty";
    BROWSER = "firefox";
    EDITOR = "nvim";
    # Enable QT apps to use wayland
    QT_QPA_PLATFORM = "wayland;xcb";
    QT_AUTO_SCREEN_SCALE_FACTOR = "1";
    # GTK theme
    GTK_THEME = "Catppuccin-Mocha-Standard-Blue-Dark";
    LIBVA_DRIVER_NAME = "nvidia";
    __GLX_VENDOR_LIBRARY_NAME = "nvidia";
    AWWW_TRANSITION_FPS = 60;
    AWWW_TRANSITION_STEP = 2;
    HYPRCURSOR_THEME = "rose-pine-hyprcursor";
  };
}
