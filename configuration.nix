# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).

{
  config,
  pkgs,
  lib,
  rose-pine-hyprcursor,
  helium,
  xdg-desktop-portal-hyprland,
  inputs,
  ...
}:

{
  # Custom font package definition
  nixpkgs.overlays = [
    (self: super: {
      cartograph-font = super.stdenv.mkDerivation {
        name = "cartograph-font";
        src = super.fetchFromGitHub {
          owner = "g5becks";
          repo = "Cartograph";
          rev = "master";
          sha256 = "0hwpvgmjjb04jwk6bd650cnzyba32vm3gvffz42b1xdkny5j5irz";
        };
        installPhase = ''
          mkdir -p $out/share/fonts/opentype
          cp *.otf $out/share/fonts/opentype/
        '';
      };
    })
  ];
  imports = [
    # Include the results of the hardware scan.
    ./hardware-configuration.nix
  ];
  # Bootloader.
  boot.loader.systemd-boot.enable = lib.mkForce false;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.lanzaboote = {
    enable = true;
    pkiBundle = "/var/lib/sbctl/";
  };

  networking.hostName = "nixos"; # Define your hostname.
  # networking.wireless.enable = true;  # Enables wireless support via wpa_supplicant.

  # Configure network proxy if necessary
  # networking.proxy.default = "http://user:password@proxy:port/";
  # networking.proxy.noProxy = "127.0.0.1,localhost,internal.domain";

  # Enable networking
  networking.networkmanager.enable = true;

  # Bluetooth for headphones, keyboards and the quickshell control center.
  hardware.bluetooth.enable = true;
  hardware.bluetooth.powerOnBoot = true;

  # Set your time zone.
  time.timeZone = "America/Chicago";

  # Select internationalisation properties.
  i18n.defaultLocale = "en_US.UTF-8";

  i18n.extraLocaleSettings = {
    LC_ADDRESS = "en_US.UTF-8";
    LC_IDENTIFICATION = "en_US.UTF-8";
    LC_MEASUREMENT = "en_US.UTF-8";
    LC_MONETARY = "en_US.UTF-8";
    LC_NAME = "en_US.UTF-8";
    LC_NUMERIC = "en_US.UTF-8";
    LC_PAPER = "en_US.UTF-8";
    LC_TELEPHONE = "en_US.UTF-8";
    LC_TIME = "en_US.UTF-8";
  };

  # Enable the X11 windowing system.
  # services.xserver.enable = true;

  # Enable the GNOME Desktop Environment.
  # services.xserver.displayManager.gdm.enable = true;
  # services.xserver.desktopManager.gnome.enable = true;
  programs.nix-ld.enable = true;
  programs.nix-ld.libraries = with pkgs; [
    libdecor
    wayland
    dbus
    dbus.lib
    fontconfig
    fontconfig.lib
    libpulseaudio
    speechd-minimal
    udev
    vulkan-loader
    libx11
    libxcursor
    libxinerama
    libxext
    libxrandr
    libxrender
    libxi
    libxfixes
    libxcb
    libxkbcommon
    fontconfig
    alsa-lib
    libdecor
    dbus
    libpulseaudio
  ];

  xdg = {
    mime.defaultApplications = {
      "inode/directory" = [ "nemo.desktop" ];
      "application/x-gnome-saved-search" = [ "nemo.desktop" ];
    };
    portal = {
      enable = true;
      extraPortals = [
        xdg-desktop-portal-hyprland
        pkgs.xdg-desktop-portal-gtk
        pkgs.kdePackages.xdg-desktop-portal-kde
      ];
      # xdgOpenUsePortal = true;
      config.hyprland = {
        default = [
          "hyprland"
          "gtk"
        ];
        "org.freedesktop.impl.portal.FileChooser" = "kde";
        "org.freedesktop.impl.portal.Print" = "kde";
      };

    };
  };

  nix.registry.nixpkgs.flake = inputs.nixpkgs;
  programs.k3b.enable = true;
  services.udisks2.enable = true;
  programs.regreet = {
    enable = true;

    # Optional: Configure regreet settings
    settings = {
      # Add any regreet-specific settings here
      # Example:
      # background = {
      #   path = "/path/to/wallpaper.jpg";
      #   fit = "Cover";
      # };
    };

    # Optional: Configure theme settings
    theme = {
      name = "Adwaita-dark"; # or your preferred theme
    };

    iconTheme = {
      name = "Adwaita";
    };

    font = {
      name = "Cartograph CF";
      size = 16;
    };

    # Optional: Add custom CSS
    # extraCss = ''
    #   window {
    #     background: rgba(0, 0, 0, 0.8);
    #   }
    # '';
  };

  # Configure greetd to use Hyprland instead of cage
  services.greetd = {
    enable = true;
    settings = {
      default_session = {
        command = "dbus-run-session start-hyprland -- -c /etc/greetd/hyprland.conf";
        user = "greeter";
      };
    };
  };

  # Create the Hyprland config file for the greeter
  environment.etc."greetd/hyprland.conf".text = ''
    # Launch regreet and exit Hyprland when it's done
    exec-once = ${pkgs.regreet}/bin/regreet; hyprctl dispatch exit

    # Disable Hyprland branding and splash
    misc {
      disable_hyprland_logo = true
      disable_splash_rendering = true
    }

    monitor = HDMI-A-1,3840x2160,0x0,1.5

    # Optional: Set some basic input settings
    input {
      kb_layout = us
      follow_mouse = 1
      touchpad {
        natural_scroll = false
      }
    }

    # Optional: Basic window rules for regreet
    general {
      gaps_in = 0
      gaps_out = 0
      border_size = 0
    }

    # Optional: Disable animations for faster startup
    animations {
      enabled = false
    }
  '';

  environment.etc."1password/custom_allowed_browsers" = {
    text = ''
      firefox
      helium
    '';
    mode = "0755";
  };

  # Ensure the greeter user exists
  users.users.greeter = {
    isSystemUser = true;
    group = "greeter";
  };

  users.groups.greeter = { };

  programs.dconf.enable = true;

  # Configure keymap in X11
  # services.xserver.xkb = {
  #  layout = "us";
  #  variant = "";
  #};

  # Enable CUPS to print documents.
  services.xserver.enable = true;
  services.xserver.desktopManager.cinnamon.enable = true;

  services.printing.enable = true;

  # Enable sound with pipewire.
  services.pulseaudio.enable = false;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
    # If you want to use JACK applications, uncomment this
    #jack.enable = true;
    wireplumber = {
      enable = true;
      extraConfig = {
        "99-audio-routing" = {
          # 1. Stop WirePlumber from fighting EasyEffects for routing control
          "monitor.stream.rules" = [
            {
              matches = [
                { "application.name" = "easyeffects"; }
              ];
              actions = {
                update-props = {
                  # Forces WirePlumber to back off. EasyEffects will handle its own linking safely.
                  "node.autoconnect" = false;
                  "node.dont-fallback" = true;
                };
              };
            }
          ];

          # wpctl status to find the right name if this stops working for some reason
          "monitor.alsa.rules" = [
            {
              matches = [
                { "device.name" = "alsa_card.usb-Generic_USB_Audio-00.2"; }
              ];
              actions = {
                update-props = {
                  "device.profile" = "pro-audio";
                };
              };
            }
          ];
        };
        "100-declarative-defaults" = {
          # 1. Stop WirePlumber from reading ~/.local state files for defaults
          "wireplumber.settings" = {
            "node.restore-default-targets" = false;
          };

          # 2. Force the USB Audio Pro sink to the top of the priority list
          "monitor.alsa.rules" = [
            {
              matches = [
                # You must replace this with your exact node.name! (See below)
                { "node.name" = "alsa_output.usb-Generic_USB_Audio-00.2.pro-output-0"; }
              ];
              actions = {
                update-props = {
                  "priority.session" = 9999;
                  "priority.driver" = 9999;
                };
              };
            }
          ];
        };
      };
    };
    # use the example session manager (no others are packaged yet so this is enabled by default,
    # no need to redefine it in your config for now)
    #media-session.enable = true;
  };
  services.gnome.gnome-keyring.enable = true;
  security.pam.services.wayland.enableGnomeKeyring = true;

  security.sudo.extraRules = [
    {
      users = [ "john" ];
      commands = [
        {
          command = "/run/current-system/sw/bin/nixos-rebuild";
          options = [ "NOPASSWD" ];
        }
      ];
    }
  ];
  # Enable touchpad support (enabled default in most desktopManager).
  # services.xserver.libinput.enable = true;

  # Enable OpenGL
  hardware.graphics = {
    enable = true;
  };

  # Load nvidia driver
  services.xserver.videoDrivers = [ "nvidia" ];
  programs.hyprland.enable = true;

  # Enable NVIDIA settings
  hardware.nvidia = {
    modesetting.enable = true;
    powerManagement.enable = true;
    powerManagement.finegrained = false;
    open = true;
    nvidiaSettings = true;
    package = config.boot.kernelPackages.nvidiaPackages.stable;
  };

  systemd.services."nvidia-suspend".enable = true;
  systemd.services."nvidia-resume".enable = true;
  systemd.services."nvidia-hibernate".enable = true;

  # Define a user account. Don't forget to set a password with ‘passwd’.
  users.users.john = {
    isNormalUser = true;
    description = "john";
    extraGroups = [
      "networkmanager"
      "wheel"
      "podman"
      "cdrom"
    ];
    shell = pkgs.fish;
    packages = with pkgs; [
      #  thunderbird
    ];
  };

  users.users.jess = {
    isNormalUser = true;
    description = "jess";
    extraGroups = [
      "networkmanager"
      "wheel"
    ];
    initialHashedPassword = "$6$6uCfkbpJR0gOWaa/$n9rdhFZPpjqI5MK21Y10OOQCnjkV35yxI9C9gpk1SdOqAnLoIA5G4DyOJ7km7dM9l.YtRPOCG2FcVmHapISu.1";
  };

  programs.steam = {
    enable = true; # Master switch, already covered in installation
    remotePlay.openFirewall = true; # For Steam Remote Play
    dedicatedServer.openFirewall = true; # For Source Dedicated Server hosting
    # Other general flags if available can be set here.
  };

  programs.gamescope.enable = true;

  # Let Home Manager install and manage itself.
  # Enable fish shell
  programs.fish.enable = true;

  # Install firefox.
  programs.firefox.enable = true;

  # Allow unfree packages
  nixpkgs.config.allowUnfree = true;
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];
  # List packages installed in system profile. To search, run:
  # $ nix search wget
  environment.systemPackages = [
    pkgs.neovim # Do not forget to add an editor to edit configuration.nix! The Nano editor is also installed by default.
    pkgs.git
    pkgs.unzip
    pkgs.sbctl
    pkgs.nix-output-monitor
    pkgs.gparted
    rose-pine-hyprcursor
    pkgs.v4l-utils
    helium
    pkgs.xdg-desktop-portal-gtk
    xdg-desktop-portal-hyprland
  ];

  # Font configuration
  fonts = {
    packages = with pkgs; [
      cartograph-font
    ];
    fontconfig = {
      defaultFonts = {
        monospace = [ "Cartograph CF" ];
        sansSerif = [ "Cartograph CF" ];
        serif = [ "Cartograph CF" ];
      };
    };
  };

  environment.variables.EDITOR = "nvim";

  programs._1password.enable = true;
  programs._1password-gui = {
    enable = true;
    polkitPolicyOwners = [
      "john"
      "jess"
    ];
  };

  services.logind.settings.Login = {
    HandlePowerKey = "ignore";
  };

  # Some programs need SUID wrappers, can be configured further or are
  # started in user sessions.
  # programs.mtr.enable = true;
  # programs.gnupg.agent = {
  #   enable = true;
  #   enableSSHSupport = true;
  # };

  # List services that you want to enable:

  # Enable the OpenSSH daemon.
  # services.openssh.enable = true;

  services.mullvad-vpn.enable = true;
  services.tailscale.enable = true;

  networking.firewall = {
    enable = true;
    allowedTCPPorts = [
      8010
      57621
      # OffGridUSB swarm + local llm (task-swarm-web-ui):
      # nixpkgs here rejects string port ranges, so explicit ports:
      # 50025 = swarm node port as configured on this host's UI,
      # 50052/50053 = swarm node defaults, 50055 = ggml rpc-server,
      # 8080 = llama-server for clustered inference
      50025
      50052
      50053
      50055
      8080
      8000  # OffGridUSB web app default port (discovery membership announces)
    ];
    allowedUDPPorts = [
      5353
      8010
      # swarm LAN discovery announces
      50051
    ];

    interfaces."podman+".allowedUDPPorts = [ 53 ];

    # multi-homed host (wifi wlo1 + usb-ethernet enp0s20f0u3u4u5 share the
    # same subnet): the strict rpfilter mangle chain silently drops inbound
    # LAN packets whenever the FIB's best reverse path resolves to the
    # other interface — which bit the OffGridUSB swarm (2026-11-02).
    checkReversePath = false;
  };

  # the usb-ethernet NIC's NetworkManager connection marks its DHCP address
  # noprefixroute and does not install the /24 prefix route, so reverse-path
  # and reply routing for LAN peers resolve to wifi. guard re-asserts it.
  systemd.services.enp-route-guard = {
    description = "re-assert usb-ethernet NIC subnet route";
    serviceConfig.Type = "oneshot";
    path = [ pkgs.iproute2 pkgs.gawk ];
    script = ''
      line="$(ip -4 -o addr show dev enp0s20f0u3u4u5 scope global 2>/dev/null | head -n1)"
      [ -n "$line" ] || exit 0
      prefix="$(echo "$line" | awk '{print $4}')"
      if ! echo "$prefix" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/[0-9]+$'; then
        echo "enp-route-guard: invalid prefix [$prefix], skipping" 2>&1
        exit 0
      fi
      # ip route rejects prefixes with host bits set ("Invalid prefix for given
      # prefix length"), so mask the interface address down to the network addr:
      addr="''${prefix%/*}"; plen="''${prefix#*/}"
      IFS=. read -r o1 o2 o3 o4 <<< "$addr"
      ipint=$(( (o1<<24) | (o2<<16) | (o3<<8) | o4 ))
      mask=$(( (0xffffffff << (32 - plen)) & 0xffffffff ))
      netint=$(( ipint & mask ))
      net="$(( (netint>>24)&255 )).$(( (netint>>16)&255 )).$(( (netint>>8)&255 )).$(( netint&255 ))"
      echo "enp-route-guard: adding $net/$plen dev enp0s20f0u3u4u5 src $addr metric 50" 2>&1
      ip route replace "$net/$plen" dev enp0s20f0u3u4u5 src "$addr" metric 50
    '';
  };
  systemd.timers.enp-route-guard = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = "30s";
      OnUnitActiveSec = "60s";
      Unit = "enp-route-guard.service";
    };
  };

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It‘s perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "25.05"; # Did you read the comment?

  virtualisation = {
    containers.enable = true;
    podman = {
      enable = true;
      dockerSocket.enable = true;
      dockerCompat = true;
      defaultNetwork.settings = {
        dns_enabled = true;
      };
    };
  };
}
