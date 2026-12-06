# Home Assistant on the home-manager VPS.
#
# Home Assistant has no first-class home-manager module, so this runs the
# official container through rootless podman + podman-compose as a systemd
# user service. host networking is deliberate: HA uses mDNS/SSDP discovery for
# Hue, Cast, etc. the web UI is bound to localhost and exposed on the tailnet
# with `tailscale serve`, so it is never reachable from the public internet.
#
# podman (nixpkgs) runs rootless; home.nix also installs it and sets a rootless
# storage.conf so the nix build uses ~/.local/share/containers instead of
# /var/lib/containers. docker/containerd are intentionally not used on this
# host anymore (their ~11GB of image layers was the disk-space problem).
{ config, lib, pkgs, ... }:

let
  cfg = config.services.homeassistantContainer;
  configDir = "${config.home.homeDirectory}/.homeassistant";
  composeFile = "${config.xdg.configHome}/homeassistant/compose.yaml";
  # prefer the distro tailscale CLI so its version matches the running
  # tailscaled; fall back to nixpkgs for portability.
  tailscale =
    if builtins.pathExists "/usr/bin/tailscale"
    then "/usr/bin/tailscale"
    else "${pkgs.tailscale}/bin/tailscale";
  compose = "${pkgs.podman-compose}/bin/podman-compose --file ${composeFile}";
in
{
  options.services.homeassistantContainer = {
    enable = lib.mkEnableOption "Home Assistant (official container, podman compose)";

    port = lib.mkOption {
      type = lib.types.port;
      # 8123 is occupied by the langfuse clickhouse container on this VPS.
      default = 8124;
      description = "Port Home Assistant listens on inside the host network.";
    };

    bindAddress = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1";
      description = ''
        Address the Home Assistant web UI binds to. keep the default unless
        you have a specific reason; the tailscale serve proxy expects localhost.
      '';
    };

    image = lib.mkOption {
      type = lib.types.str;
      default = "ghcr.io/home-assistant/home-assistant:stable";
      description = "Container image to run.";
    };

    timezone = lib.mkOption {
      type = lib.types.str;
      default = config.home.sessionVariables.TZ or "America/Chicago";
      description = "TZ passed to the container.";
    };

    tailscaleServe = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Expose the UI on the tailnet via `tailscale serve` (HTTPS).";
      };

      httpsPort = lib.mkOption {
        type = lib.types.port;
        default = 8443;
        description = ''
          Tailscale serve HTTPS port. 443 is already used by the session
          reviewer on this VPS, hence the default 8443.
        '';
      };
    };
  };

  config = lib.mkIf cfg.enable {
    # rootless podman needs setuid `newuidmap`/`newgidmap` helpers to create
    # subordinate UID/GID mappings. this VPS is home-manager-on-ubuntu, so the
    # helpers come from the distro `uidmap` package rather than nix (nix store
    # binaries are not setuid). apt's autoremove purged `uidmap` when docker was
    # removed, which only surfaced on the next reboot: every podman call then
    # failed with `exec: "newuidmap": executable file not found in $PATH` and
    # Home Assistant could not start. install it idempotently on every switch.
    home.activation.homeassistantRootlessPrereqs = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      if [ ! -x /usr/bin/newuidmap ] || [ ! -x /usr/bin/newgidmap ]; then
        verboseEcho "installing uidmap (newuidmap/newgidmap) for rootless podman"
        if [ "$(id -u)" -eq 0 ]; then
          /usr/bin/apt-get install -y -qq uidmap || warnEcho "could not install uidmap; rootless podman may fail"
        elif command -v sudo >/dev/null 2>&1 && sudo -n true 2>/dev/null; then
          sudo -n /usr/bin/apt-get install -y -qq uidmap || warnEcho "could not install uidmap; rootless podman may fail"
        else
          warnEcho "missing /usr/bin/newuidmap and no passwordless sudo; install the distro uidmap package"
        fi
      fi
    '';

    # HA rewrites configuration.yaml after onboarding, so only seed it when it
    # does not exist yet. everything else lives in the bind-mounted config dir.
    home.activation.homeassistantConfig = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run mkdir -p "${configDir}" "${dirOf composeFile}"
      if [ ! -e "${configDir}/configuration.yaml" ]; then
        run cat > "${configDir}/configuration.yaml" <<'HA_CONFIG'
# seeded by home-manager; Home Assistant owns this file after first start.
# UI deliberately listens on localhost only and is proxied over tailscale.
default_config:

http:
  server_host: ${cfg.bindAddress}
  server_port: ${toString cfg.port}
  # tailscale serve connects over loopback and sets X-Forwarded-For; without
  # this HA rejects every request from it with 400 Bad Request.
  use_x_forwarded_for: true
  trusted_proxies:
    - 127.0.0.1
    - ::1
HA_CONFIG
      fi

      # HA moved HTTP settings into .storage/http: YAML changes are staged as a
      # "pending" trial and auto-reverted after 5 minutes unless promoted. On a
      # fresh install that would revert to the default port (8123, occupied by
      # langfuse) and lose the proxy settings. Pre-seed the stable slot once so
      # HA starts directly with our values.
      if [ ! -e "${configDir}/.storage/http" ]; then
        run mkdir -p "${configDir}/.storage"
        run cat > "${configDir}/.storage/http" <<HA_HTTP
{
  "version": 3,
  "minor_version": 1,
  "key": "http",
  "data": {
    "stable": {
      "server_port": ${toString cfg.port},
      "server_host": [ "${cfg.bindAddress}" ],
      "use_x_forwarded_for": true,
      "trusted_proxies": [ "127.0.0.1/32", "::1/128" ],
      "cors_allowed_origins": [ "https://cast.home-assistant.io" ],
      "login_attempts_threshold": -1,
      "ip_ban_enabled": true,
      "ssl_profile": "intermediate_v6",
      "use_x_frame_options": true,
      "created_at": "1970-01-01T00:00:00+00:00",
      "error": null,
      "error_message": null
    },
    "pending": null,
    "yaml_migration_done": true
  }
}
HA_HTTP
      fi
    '';

    home.file.".config/homeassistant/compose.yaml".text = ''
      services:
        homeassistant:
          container_name: homeassistant
          image: ${cfg.image}
          network_mode: host
          volumes:
            - ${configDir}:/config
            - /etc/localtime:/etc/localtime:ro
          environment:
            TZ: ${cfg.timezone}
          restart: unless-stopped
          stop_grace_period: 60s
    '';

    systemd.user.services.home-assistant = {
      Unit = {
        Description = "Home Assistant";
        After = [ "network-online.target" ];
        Wants = [ "network-online.target" ];
      };
      Service = {
        # podman-compose `up` without -d exits after starting the container, which
        # made systemd reap the unit (and its cgroup, killing conmon/HA). run
        # detached, keep the unit active via oneshot/RemainAfterExit, and let
        # podman's `restart: unless-stopped` policy supervise the container.
        Type = "oneshot";
        RemainAfterExit = true;
        # `-` = best effort: start still works from the local image if offline.
        ExecStartPre = "-${compose} pull";
        ExecStart = "${compose} up -d";
        ExecStop = "${compose} down";
        Restart = "on-failure";
        RestartSec = 10;
        TimeoutStartSec = 600;
        TimeoutStopSec = 120;
        # podman-compose shells out to `podman`; make sure the nixpkgs one wins
        # over any distro podman and that newuidmap/newgidmap stay reachable.
        Environment = [ "PATH=${pkgs.podman}/bin:/usr/bin:/bin" ];
      };
      Install.WantedBy = [ "default.target" ];
    };

    systemd.user.services.home-assistant-tailscale-serve = lib.mkIf cfg.tailscaleServe.enable {
      Unit = {
        Description = "Expose Home Assistant on the tailnet via tailscale serve";
        After = [ "home-assistant.service" ];
        Wants = [ "home-assistant.service" ];
      };
      Service = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = "${tailscale} serve --bg --yes --https=${toString cfg.tailscaleServe.httpsPort} http://${cfg.bindAddress}:${toString cfg.port}";
        # tailscale serve has no stable per-port "off" subcommand across
        # versions; leave the proxy registered so the UI returns 502 (not a
        # public port) when HA is stopped, and only clear it on explicit disable.
      };
      Install.WantedBy = [ "default.target" ];
    };

    home.activation.homeassistantNotice = lib.mkIf cfg.tailscaleServe.enable (lib.hm.dag.entryAfter [ "homeassistantConfig" ] ''
      if [ -z "''${HOMEASSISTANT_NOTICE_SHOWN:-}" ]; then
        verboseEcho "Home Assistant is served on the tailnet at https://<this-host>.<tailnet>.ts.net:${toString cfg.tailscaleServe.httpsPort} (create the admin account on first visit)"
        export HOMEASSISTANT_NOTICE_SHOWN=1
      fi
    '');
  };
}
