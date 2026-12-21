{
  description = "Home Manager configuration of ubuntu";

  inputs = {
    # Specify the source of Home Manager and Nixpkgs.
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    dude.url = "github:johndikeman/dude";
    # dude2 coexists with dude1 (v1) on the same machine: separate branch, separate
    # config dir/state/token, distinct unit names. see dude2 branch flake.nix for
    # the module (services.dude2-agent). merge dude2 branch → dude2 branch input is
    # removed once dude2's flake.nix becomes the main flake.
    dude2.url = "github:johndikeman/dude/dude2";
    deploy-rs = {
      url = "github:johndikeman/deploy-rs";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      home-manager,
      deploy-rs,
      dude,
      dude2,
      ...
    }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs {
        system = "x86_64-linux";
        config.allowUnfree = true;
      };
    in
    {
      homeConfigurations."ubuntu" = home-manager.lib.homeManagerConfiguration {
        inherit pkgs;

        # Specify your home configuration modules here, for example,
        # the path to your home.nix.
        modules = [
          ./home.nix
          dude.homeManagerModules.dude-agent
          dude2.homeManagerModules.dude2-agent
        ];

        # Optionally use extraSpecialArgs
        # to pass through arguments to home.nix
      };

      deploy.nodes.vps = {
        hostname = "vps";
        profiles.ubuntu = {
          user = "ubuntu";
          path = deploy-rs.lib.${system}.activate.home-manager self.homeConfigurations."ubuntu";
        };
      };

      checks = builtins.mapAttrs (
        system: deployLib:
        deployLib.deployChecks self.deploy
        // {
          # cheap eval-time regression check for the home-assistant module:
          # catches a broken compose file/unit wiring without pulling the image.
          homeassistant-module =
            let
              hm = self.homeConfigurations."ubuntu".config;
              svc = hm.systemd.user.services.home-assistant;
              composeFile = hm.home.file.".config/homeassistant/compose.yaml".source;
              # setuid newuidmap/newgidmap are host prerequisites for rootless
              # podman; apt's autoremove once purged them and HA broke on reboot.
              prereqs = hm.home.activation.homeassistantRootlessPrereqs.data;
            in
            assert builtins.elem "default.target" svc.Install.WantedBy;
            assert builtins.any (line: builtins.match ".*podman-compose.* up -d" line != null) svc.Service.ExecStart;
            assert builtins.any (line: builtins.match ".*podman.*" line != null) svc.Service.Environment;
            assert pkgs.lib.hasInfix "/usr/bin/newuidmap" prereqs;
            assert pkgs.lib.hasInfix "apt-get install -y -qq uidmap" prereqs;
            pkgs.runCommand "homeassistant-module-check" { nativeBuildInputs = [ pkgs.gnugrep ]; } ''
              grep -q "network_mode: host" ${composeFile}
              grep -q "homeassistant:/config" ${composeFile}
              grep -q "graphroot = .*/.local/share/containers/storage" ${hm.home.file.".config/containers/storage.conf".source}
              touch $out
            '';

          # tailnet gateway: one caddy process in front of the local services,
          # with tailscale serve mapping 443/8443 to it. validates the generated
          # Caddyfile with caddy itself (no network needed).
          tailnet-gateway-module =
            let
              hm = self.homeConfigurations."ubuntu".config;
              gw = hm.systemd.user.services.tailnet-gateway;
              serve = hm.systemd.user.services.tailnet-gateway-tailscale-serve;
              caddyfile = hm.home.file.".config/caddy/Caddyfile".source;
            in
            assert builtins.elem "default.target" gw.Install.WantedBy;
            assert builtins.elem "default.target" serve.Install.WantedBy;
            # HA must not register its own :8443 serve root while the gateway owns it.
            assert !(hm.systemd.user.services ? home-assistant-tailscale-serve);
            assert builtins.any (line: builtins.match ".*tailscale serve.*--https=443.*" line != null) serve.Service.ExecStart;
            assert builtins.any (line: builtins.match ".*tailscale serve.*--https=8443.*" line != null) serve.Service.ExecStart;
            pkgs.runCommand "tailnet-gateway-module-check" {
              nativeBuildInputs = [
                pkgs.gnugrep
                pkgs.caddy
              ];
            } ''
              grep -q "route /review/\\*" ${caddyfile}
              grep -q "uri strip_prefix /review" ${caddyfile}
              grep -q "reverse_proxy http://127.0.0.1:4723" ${caddyfile}
              grep -q "route /ogusbreview/\\*" ${caddyfile}
              grep -q "uri strip_prefix /ogusbreview" ${caddyfile}
              grep -q "reverse_proxy http://127.0.0.1:4724" ${caddyfile}
              grep -q "reverse_proxy http://127.0.0.1:8124" ${caddyfile}
              grep -q "redir \* https://{host}:8443/ 302" ${caddyfile}
              # listeners must bind loopback but accept any Host header: tailscale
              # serve forwards the ts.net hostname, so a 127.0.0.1 host matcher
              # would silently return an empty 200 for every tailnet request.
              grep -q "bind 127.0.0.1" ${caddyfile}
              ! grep -q "http://127.0.0.1:8088 {" ${caddyfile}
              # caddy path matchers are exact without a trailing `*`: `route /`
              # only matches the literal root, so assets (/style.css) and API
              # calls (/api/...) got an empty 200. require the `/*` catch-all.
              grep -q "route /\\* {" ${caddyfile}
              ! grep -q "route / {" ${caddyfile}
              XDG_DATA_HOME=$TMPDIR XDG_CONFIG_HOME=$TMPDIR caddy validate --config ${caddyfile} --adapter caddyfile
              touch $out
            '';

          # OffGridUSB reviewer: unit is declared and boots the stdlib server on
          # loopback 4724 with the writable harness clone.
          ogusb-reviewer-module =
            let
              hm = self.homeConfigurations."ubuntu".config;
              svc = hm.systemd.user.services.ogusb-reviewer;
              caddyfile = hm.home.file.".config/caddy/Caddyfile".source;
              reviewer = builtins.head svc.Service.ExecStart;
              setup = svc.Service.ExecStartPre;
            in
            assert builtins.elem "default.target" svc.Install.WantedBy;
            assert builtins.length svc.Service.ExecStart == 1;
            pkgs.runCommand "ogusb-reviewer-module-check" {
              nativeBuildInputs = [ pkgs.gnugrep ];
            } ''
              grep -q "reviewer/server.py" ${reviewer}
              grep -q -- "--port 4724" ${reviewer}
              grep -q "clone" ${setup}
              grep -q "ogusbreview" ${caddyfile}
              touch $out
            '';

          # disk hygiene: weekly nix gc plus the disk-pressure alert timer.
          disk-maintenance-module =
            let
              hm = self.homeConfigurations."ubuntu".config;
              gcTimer = hm.systemd.user.timers.nix-gc;
              alertSvc = hm.systemd.user.services.disk-pressure-alert;
              alertTimer = hm.systemd.user.timers.disk-pressure-alert;
              script = builtins.head alertSvc.Service.ExecStart;
            in
            assert hm.nix.gc.automatic;
            assert hm.nix.gc.options == "--delete-older-than 14d";
            assert builtins.elem "weekly" gcTimer.Timer.OnCalendar;
            assert builtins.elem "timers.target" gcTimer.Install.WantedBy;
            assert builtins.length alertSvc.Service.ExecStart == 1;
            assert builtins.elem "timers.target" alertTimer.Install.WantedBy;
            pkgs.runCommand "disk-maintenance-module-check" {
              nativeBuildInputs = [ pkgs.gnugrep ];
            } ''
              grep -q "disk pressure: critical" ${script}
              grep -q "disk pressure: warning" ${script}
              grep -q "delete-older-than 3d" ${script}
              grep -q "876956553427693571" ${script}
              grep -q "op read" ${script}
              touch $out
            '';
        }
      ) deploy-rs.lib;
    };
}
