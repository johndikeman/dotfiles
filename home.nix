{ config, pkgs, ... }:

{
  imports = [
    ./nix/homeassistant.nix
    ./nix/tailnet-gateway.nix
    ./nix/ogusb-reviewer.nix
    ./nix/disk-pressure.nix
    ./nix/gambling.nix
    ./nix/gambling-monitor.nix
  ];

  # eth 15m watcher: alerts + yes/no buttons; results land in a thread.
  services.dudeGambling = {
    enable = true;
    discordAllowedUserId = "262772064195313664";
    # daost explicitly re-enabled for live 2026-12-22 (yolo)
    execute = true;
    kalshiApiKeyIdRef = "op://AI/k/id";
    kalshiPrivateKeyRef = "op://AI/k/key";
  };

  # Home Manager needs a bit of information about you and the paths it should
  # manage.
  home.username = "ubuntu";
  home.homeDirectory = "/home/ubuntu";


  # This value determines the Home Manager release that your configuration is
  # compatible with. This helps avoid breakage when a new Home Manager release
  # introduces backwards incompatible changes.
  #
  # You should not change this value, even if you update Home Manager. If you do
  # want to update the value, then make sure to first check the Home Manager
  # release notes.
  home.stateVersion = "25.11"; # Please read the comment before changing.

  # The home.packages option allows you to install Nix packages into your
  # environment.
  home.packages = [
    pkgs.gh
    pkgs.git
    pkgs.lazygit
    pkgs.neovim
    pkgs._1password-cli
    pkgs.deploy-rs
    # rootless containers: Home Assistant runs on podman-compose. nixpkgs
    # podman needs an explicit rootless graphroot or it defaults to
    # /var/lib/containers (see storage.conf below).
    pkgs.podman
    pkgs.podman-compose
  ];

  # nixpkgs podman does not always infer the rootless storage path, so pin it.
  # this keeps container images in the user's home (no root daemon, no
  # /var/lib/docker or /var/lib/containerd).
  home.file.".config/containers/storage.conf".text = ''
    [storage]
    driver = "overlay"
    graphroot = "${config.home.homeDirectory}/.local/share/containers/storage"
  '';

  # Home Manager is pretty good at managing dotfiles. The primary way to manage
  # plain files is through 'home.file'.
  home.file = {
    # # Building this configuration will create a copy of 'dotfiles/screenrc' in
    # # the Nix store. Activating the configuration will then make '~/.screenrc' a
    # # symlink to the Nix store copy.
    # ".screenrc".source = dotfiles/screenrc;

    # # You can also set the file content immediately.
    # ".gradle/gradle.properties".text = ''
    #   org.gradle.console=verbose
    #   org.gradle.daemon.idletimeout=3600000
    # '';
  };

  # Home Manager can also manage your environment variables through
  # 'home.sessionVariables'. These will be explicitly sourced when using a
  # shell provided by Home Manager. If you don't want to manage your shell
  # through Home Manager then you have to manually source 'hm-session-vars.sh'
  # located at either
  #
  #  ~/.nix-profile/etc/profile.d/hm-session-vars.sh
  #
  # or
  #
  #  ~/.local/state/nix/profiles/profile/etc/profile.d/hm-session-vars.sh
  #
  # or
  #
  #  /etc/profiles/per-user/ubuntu/etc/profile.d/hm-session-vars.sh
  #
  home.sessionVariables = {
    EDITOR = "nvim";
    # john is in austin; pin TZ so all agent-reported times are central time.
    # the system timezone is also set to America/Chicago (timedatectl on the vps,
    # persists outside nix since this is home-manager-on-ubuntu, not nixos).
    TZ = "America/Chicago";
  };

  nix = {
    package = pkgs.nix;
    settings.experimental-features = [
      "nix-command"
      "flakes"
    ];
    settings.trusted-users = [
      "ubuntu"
      "root"
    ];

    # weekly gc keeps /nix/store from slowly eating the 72GB root disk. keep
    # two weeks of generations — enough to roll back a broken deploy — and let
    # the timer catch up if the VPS was off when it was due.
    gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 14d";
      persistent = true;
    };
  };

  # ping the discord notify channel when the disk gets tight (85% warn,
  # 92% critical). checks every 6h, dedupes repeats to once a day.
  services.diskPressureAlerting = {
    enable = true;
  };

  # Home Assistant for the Hue lights. runs the official container under
  # rootless podman compose; UI is localhost-only and proxied on the tailnet at
  # :8443. john still needs to advertise the home LAN as a tailscale subnet
  # route on the GL-MT6000 before HA can reach the Hue bridge. see task doc.
  services.homeassistantContainer = {
    enable = true;
    # the tailnet gateway owns tailscale serve now, so HA does not register
    # its own :8443 mapping (would fight over the same serve root handler).
    tailscaleServe.enable = false;
  };

  # Single Caddy entrypoint for tailnet services. tailscale serve terminates
  # TLS and forwards here; see nix/tailnet-gateway.nix for the routing design.
  #
  # - main listener (:8088 -> tailnet :443): path routes
  #     /              dude2 session reviewer (backwards compatible)
  #     /review/*      same reviewer under a stable namespace
  #     /ogusbreview/* OffGridUSB answer-quality reviewer (harness clone)
  #     /ha            302 -> :8443 (HA cannot be hosted under a subpath)
  # - extra listener (:8089 -> tailnet :8443): Home Assistant at its own root
  services.tailnetGateway = {
    enable = true;
    routes = [
      {
        path = "/review";
        redirect = "/review/";
      }
      {
        path = "/review/*";
        upstream = "http://127.0.0.1:4723";
        stripPrefix = "/review";
      }
      {
        path = "/ogusbreview";
        redirect = "/ogusbreview/";
      }
      {
        path = "/ogusbreview/*";
        upstream = "http://127.0.0.1:4724";
        stripPrefix = "/ogusbreview";
      }
      {
        path = "/gambling";
        redirect = "/gambling/";
      }
      {
        path = "/gambling/*";
        upstream = "http://127.0.0.1:4730";
        stripPrefix = "/gambling";
      }
      {
        path = "/ha";
        redirect = "https://{host}:8443/";
        status = 302;
      }
      {
        path = "/ha/*";
        redirect = "https://{host}:8443/";
        status = 302;
      }
      # caddy path matchers are exact unless they end in `*`: `route /`
      # matches only the literal root, which is why /style.css, /app.js and
      # /api/* used to fall through to an empty 200. `/*` is the catch-all.
      {
        path = "/*";
        upstream = "http://127.0.0.1:4723";
      }
    ];

    extraListeners = {
      "8089" = "http://127.0.0.1:8124";
    };

    tailscaleServe.https = {
      "443" = 8088;
      "8443" = 8089;
    };
  };

  # OffGridUSB answer-quality session reviewer. Writable harness clone lives at
  # ~/ogusbreview (bootstrapped on first start), exposed on the tailnet at
  # /ogusbreview. Port 4724 is the harness default; dude2's reviewer stays on
  # 4723 behind /review.
  services.ogusbReviewer = {
    enable = true;
    port = 4724;
  };

  # full-screen 15m ETH window monitor, served at /gambling on the tailnet.
  services.dudeGamblingMonitor = {
    enable = true;
    port = 4730;
  };

  # Let Home Manager install and manage itself.
  programs.home-manager.enable = true;

  services.dude-agent = {
    enable = true;

    # the fixed-schedule main agent timer is superseded by the event-driven
    # wait system (john: the ai-tasks wait function was meant to replace it
    # entirely). explicit for clarity; timer.enable defaults false anyway.
    timer.enable = false;

    # event-driven wakeups: every 15 minutes the wait runner checks all wait
    # functions (ai-tasks.md watcher etc.) and invokes the agent when one
    # fires. overlapping ticks are locked/skipped while an agent runs.
    waitTimer.enable = true;
    waitTimer.interval = "*:0/15";

    # weekly meal planner: sunday 10:00 cdt — reads the recipes vault,
    # pantry state and discord feedback, writes the plan + shopping list
    # to the main vault + discord, and front-loads prep via calendar
    purposes.meal-planner = {
      # Sun *-*-* is sunday only; Persistent=true catches missed runs
      interval = "Sun *-*-* 10:00:00";
    };

    # every 2h: research macro/crypto news and write the gambling bot's prior.
    purposes.gambling-news = {
      # every 2h during the active day (08:00–24:00 CT), never 00:00–08:00
      interval = "*-*-* 08/2:00:00 America/Chicago";
    };

    # sync john's second obsidian vault (recipes) alongside main
    obsidianSync.extraVaults = [
      {
        name = "recipes";
        path = "/home/ubuntu/recipes";
      }
    ];
  };

  # dude2: dispatcher-centric multi-agent runtime, separate branch of the
  # dude repo (imported as a sibling flake input). runs alongside dude1
  # without touching its state — separate config dir (~/.config/dude2),
  # workspace, discord bot token (op://AI/dude 2 discord token/password),
  # and unit names (dude2-dispatch + dude2-wait timer). all state paths
  # are env-configurable via the module; see dude2 branch flake.nix.
  services.dude2-agent = {
    enable = true;
    # coexistence module (dude PR #132): runs the dude2 dispatcher beside v1.
    # the module's own stop list retires the legacy dude2-wait placeholder —
    # no explicit waitTimer override needed for that anymore (kept as a no-op
    # for module-revision compat).
    waitTimer.enable = false;

    # fallback channel for typing + replies from runs that have no discord
    # origin, and for failure notifications (a kimi 402 during the 2026-11-29
    # credit outage produced zero output anywhere — never again).
    notifyChannelId = "876956553427693571";

    # keep the same env file the dispatcher was consuming via a manual
    # drop-in override; now declared so it survives module redeploys.
    environmentFiles = [ "/home/ubuntu/.config/dude/.env" ];

    # pi custom model overrides, now declarative (dude PR #133 piModelsJson).
    # deepseek-v4.1-flash-1017 = dude2 primary; kimi kept with the maxTokens
    # credit-affordability cap; verda apiKey comes from $VERDA_API_KEY in the
    # env file above so no secrets live in this repo or the nix store.
    piModelsJson = import ./pi-models.json.nix;
  };
}
