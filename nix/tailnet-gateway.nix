# Tailnet service gateway.
#
# one Caddy process sits in front of the local-only services on this VPS and
# gives them stable routes under the tailnet hostname. `tailscale serve`
# terminates TLS with the ts.net certificate and forwards plain HTTP to Caddy,
# so nothing is ever exposed to the public internet (no funnel).
#
# why a gateway instead of one `tailscale serve` per port:
#   - routes are declarative and live in git, not in tailscaled's state
#   - path routes (/review) and root routes (:8443 for HA) share one config
#   - adding a service is one entry in `routes` or `extraListeners`
#
# note: Home Assistant does NOT support being served from a subpath (its
# frontend uses absolute /frontend_latest/... URLs). it therefore gets its own
# listener (default 8089 -> HA on 8124) mounted on its own tailscale port
# (8443), while path-routable services live on 443. /ha redirects there so
# there is still one discoverable URL.
{ config, lib, pkgs, ... }:

let
  cfg = config.services.tailnetGateway;
  # prefer the distro tailscale CLI so its version matches tailscaled.
  tailscale =
    if builtins.pathExists "/usr/bin/tailscale"
    then "/usr/bin/tailscale"
    else "${pkgs.tailscale}/bin/tailscale";

  routeOptions = {
    options = {
      path = lib.mkOption {
        type = lib.types.str;
        description = ''
        Caddy path matcher, e.g. `/review/*`. order is preserved. NOTE: caddy
        path matchers are exact unless they end in `*`, so a catch-all must be
        `/*`, not `/` (the latter matches only the literal root path).
      '';
      };
      upstream = lib.mkOption {
        type = lib.types.str;
        default = "";
        description = "reverse_proxy target (mutually exclusive with redirect).";
      };
      redirect = lib.mkOption {
        type = lib.types.str;
        default = "";
        description = "redir target (mutually exclusive with upstream).";
      };
      status = lib.mkOption {
        type = lib.types.int;
        default = 308;
        description = "redirect status code.";
      };
      stripPrefix = lib.mkOption {
        type = lib.types.str;
        default = "";
        description = "path prefix removed before proxying (for apps mounted at a subpath).";
      };
    };
  };

  renderRoute = r: ''
    route ${r.path} {
    ${lib.optionalString (r.stripPrefix != "") "  uri strip_prefix ${r.stripPrefix}"}
    ${
      if r.redirect != ""
      then "  redir * ${r.redirect} ${toString r.status}"
      else "  reverse_proxy ${r.upstream}"
    }
    }
  '';

  # NOTE: `http://127.0.0.1:8088 { ... }` is a Caddy *host matcher* as well as
  # a listener, so tailscale serve (which forwards the ts.net Host header) got
  # an empty 200. use a bare port + explicit `bind` to listen on loopback while
  # accepting any Host header.
  renderListener = port: upstream: ''
    :${port} {
      bind ${cfg.listenAddress}
      reverse_proxy ${upstream}
    }
  '';

  caddyfile = ''
    {
      admin off
      auto_https off
      log {
        output stderr
      }
    }

    :${toString cfg.httpPort} {
      bind ${cfg.listenAddress}
    ${lib.concatMapStringsSep "\n" renderRoute cfg.routes}
    }

    ${lib.concatStringsSep "\n" (lib.mapAttrsToList renderListener cfg.extraListeners)}
  '';

  caddyfileFile = pkgs.writeText "Caddyfile" caddyfile;
in
{
  options.services.tailnetGateway = {
    enable = lib.mkEnableOption "Caddy gateway for local services on the tailnet";

    listenAddress = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1";
      description = "localhost address Caddy binds to (tailscale serve forwards to it).";
    };

    httpPort = lib.mkOption {
      type = lib.types.port;
      default = 8088;
      description = "loopback port for the main path-routed listener (served on tailscale :443).";
    };

    routes = lib.mkOption {
      type = lib.types.listOf (lib.types.submodule routeOptions);
      default = [ ];
      description = ''
        ordered path routes for the main listener. put specific paths before
        catch-alls: Caddy evaluates `route` blocks in order and the first match
        wins.
      '';
    };

    extraListeners = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      description = ''
        additional loopback ports that proxy an entire service at its root.
        useful for apps that cannot live under a subpath (Home Assistant).
      '';
    };

    tailscaleServe = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "register the tailscale serve HTTPS -> Caddy mappings.";
      };

      https = lib.mkOption {
        type = lib.types.attrsOf lib.types.port;
        default = { };
        description = ''
          map of tailscale HTTPS port -> local Caddy listener port, e.g.
          { "443" = 8088; "8443" = 8089; }. 443 must be quoted in Nix.
        '';
      };
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = lib.all (r: (r.upstream == "") != (r.redirect == "")) cfg.routes;
        message = "services.tailnetGateway.routes: set exactly one of `upstream` or `redirect` per route.";
      }
      {
        assertion = lib.all (r: r.redirect == "" || r.stripPrefix == "") cfg.routes;
        message = "services.tailnetGateway.routes: `stripPrefix` only makes sense for proxy routes.";
      }
      {
        assertion = cfg.tailscaleServe.enable -> cfg.tailscaleServe.https != { };
        message = "services.tailnetGateway.tailscaleServe.https must contain at least one mapping when enabled.";
      }
    ];

    # expose the generated file for inspection/debugging and flake checks.
    home.file.".config/caddy/Caddyfile".source = caddyfileFile;

    systemd.user.services.tailnet-gateway = {
      Unit = {
        Description = "Caddy gateway for tailnet services";
        After = [ "network.target" ];
        Wants = [ "network.target" ];
      };
      Service = {
        ExecStartPre = "${pkgs.caddy}/bin/caddy validate --config ${caddyfileFile} --adapter caddyfile";
        ExecStart = "${pkgs.caddy}/bin/caddy run --config ${caddyfileFile} --adapter caddyfile";
        Restart = "on-failure";
        RestartSec = 5;
        # caddy validate/run want a writable data dir for its autosave state.
        Environment = [ "XDG_DATA_HOME=%h/.local/share" "XDG_CONFIG_HOME=%h/.config" ];
      };
      Install.WantedBy = [ "default.target" ];
    };

    systemd.user.services.tailnet-gateway-tailscale-serve = lib.mkIf cfg.tailscaleServe.enable {
      Unit = {
        Description = "Expose the Caddy gateway on the tailnet via tailscale serve";
        After = [ "tailnet-gateway.service" ];
        Wants = [ "tailnet-gateway.service" ];
      };
      Service = {
        Type = "oneshot";
        RemainAfterExit = true;
        # tailscaled may not be ready right after boot; retry instead of
        # leaving the tailnet without a route.
        Restart = "on-failure";
        RestartSec = 10;
        ExecStart = lib.mapAttrsToList (
          tailscalePort: caddyPort:
          "${tailscale} serve --bg --yes --https=${tailscalePort} http://${cfg.listenAddress}:${toString caddyPort}"
        ) cfg.tailscaleServe.https;
      };
      Install.WantedBy = [ "default.target" ];
    };

    home.activation.tailnetGatewayNotice = lib.mkIf cfg.tailscaleServe.enable (
      lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        if [ -z "''${TAILNET_GATEWAY_NOTICE_SHOWN:-}" ]; then
          verboseEcho "tailnet gateway routes: ${lib.concatStringsSep ", " (map (r: r.path) cfg.routes)} (tailscale ports: ${lib.concatStringsSep ", " (lib.attrNames cfg.tailscaleServe.https)})"
          export TAILNET_GATEWAY_NOTICE_SHOWN=1
        fi
      ''
    );
  };
}
