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
  godot,
  inputs,
  ...
}:

{
  # Custom font package definition
  nixpkgs.overlays = [
    (final: prev: {
      # Fix for cantarell-fonts build failure due to AFDKO 5.0 regression
      pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
        (python-final: python-prev: {
          afdko = python-prev.afdko.overrideAttrs (old: {
            postPatch = (old.postPatch or "") + ''
              substituteInPlace python/afdko/otfautohint/hinter.py \
                --replace-fail '        lo = None' "" \
                --replace-fail '        hi = None' ""
              sed -i '/for sidx, s0 in enumerate(hs0.stems\[0\]):/a \            hi = None' python/afdko/otfautohint/hinter.py
              sed -i '/for sidx, s0 in enumerate(hs0.stems\[0\]):/a \            lo = None' python/afdko/otfautohint/hinter.py
              sed -i "/elif isG == 'high':/{n;s/assert lo is not None and hi is not None/assert hi is not None/;}" python/afdko/otfautohint/hinter.py
            '';
          });
        })
      ];

      noto-fonts-color-emoji = prev.noto-fonts-color-emoji.overrideAttrs (old: {
        enableParallelBuilding = false;
      });

      cartograph-font = prev.stdenv.mkDerivation {
        name = "cartograph-font";
        src = prev.fetchFromGitHub {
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
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  networking.hostName = "nixos-macpro"; # Define your hostname.
  networking.nameservers = [
    "1.1.1.1"
    "8.8.8.8"
  ];
  # networking.wireless.enable = true;  # Enables wireless support via wpa_supplicant.

  # Configure network proxy if necessary
  # networking.proxy.default = "http://user:password@proxy:port/";
  # networking.proxy.noProxy = "127.0.0.1,localhost,internal.domain";

  # Enable networking
  networking.networkmanager.enable = true;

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
        command = "dbus-run-session start-hyprland -- -c /etc/greetd/hyprland.lua";
        user = "greeter";
      };
    };
  };

  # Create the Hyprland (Lua) config file for the greeter
  environment.etc."greetd/hyprland.lua".source = pkgs.replaceVars ./nix/greetd.lua {
    regreet = "${pkgs.regreet}/bin/regreet";
  };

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

  # flatpak for steam link
  services.flatpak.enable = true;
  # Enable OpenGL
  hardware.graphics = {
    enable = true;
  };

  hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;
  };

  programs.hyprland.enable = true;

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
    # Key-only login for the VPS agent over the tailnet.
    # (Public key, safe to commit.)
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILJiR7DmInibByBi9SdXn6TRiFfLFQPDJRY7j/9kI+he ubuntu@vps"
    ];
    packages = with pkgs; [
      #  thunderbird
    ];
  };

  programs.steam = {
    enable = true; # Master switch, already covered in installation
    remotePlay.openFirewall = true; # For Steam Remote Play
    dedicatedServer.openFirewall = true; # For Source Dedicated Server hosting
    # Other general flags if available can be set here.
    gamescopeSession.enable = true;
  };

  programs.gamescope.enable = true;

  # Let Home Manager install and manage itself.
  # Enable fish shell
  programs.fish.enable = true;

  # Install firefox.
  programs.firefox.enable = true;

  # Allow unfree packages
  nixpkgs.config.allowUnfree = true;
  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    substituters = [ "https://hyprland.cachix.org" ];
    trusted-substituters = [ "https://hyprland.cachix.org" ];
    trusted-public-keys = [ "hyprland.cachix.org-1:a7pgxzMz7+chwVL3/pzj6jIBMioiJM7ypFP8PwtkuGc=" ];
    # Required so non-root users are allowed to use the above substituter/keys.
    # Use @wheel for all sudo users, or list your username explicitly.
    trusted-users = [
      "root"
      "@wheel"
    ];
  };

  # List packages installed in system profile. To search, run:
  # $ nix search wget
  environment.systemPackages = [
    pkgs.neovim # Do not forget to add an editor to edit configuration.nix! The Nano editor is also installed by default.
    pkgs.git
    pkgs.unzip
    pkgs.nix-output-monitor
    pkgs.gparted
    rose-pine-hyprcursor
    pkgs.v4l-utils
    helium
    pkgs.xdg-desktop-portal-gtk
    xdg-desktop-portal-hyprland
    godot
  ];
  hardware.facetimehd.enable = true;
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
  # Keep it off the LAN/WAN: the only allowed entry point is the tailnet
  # interface below. Password auth is disabled, so this is key-only.
  services.openssh = {
    enable = true;
    openFirewall = false;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
    };
  };

  # upower is used by macpro-health and desktop battery widgets.
  services.upower.enable = true;

  services.mullvad-vpn.enable = true;
  services.tailscale.enable = true;

  networking.firewall = {
    enable = true;
    allowedTCPPorts = [
      8010
      57621
    ];
    allowedUDPPorts = [
      5353
      8010
    ];

    interfaces."podman+".allowedUDPPorts = [ 53 ];
    # SSH is reachable only over tailscale (not the LAN or internet).
    interfaces."tailscale0".allowedTCPPorts = [ 22 ];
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
