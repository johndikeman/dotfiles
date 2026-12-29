# dude2 gambling monitor.
#
# a full-screen, tailnet-only look at the live 15-minute ETH window: spot
# series, strike, model p(up), and the bot's current/recent positions. served
# by a tiny dependency-free node process (public kalshi + binance data, local
# journal for positions) and fronted by the tailnet gateway at /gambling.
{ config, lib, pkgs, ... }:

let
  cfg = config.services.dudeGamblingMonitor;
  appDir = "${config.home.homeDirectory}/.local/share/dude-gambling-monitor";
in
{
  options.services.dudeGamblingMonitor = {
    enable = lib.mkEnableOption "dude2 gambling 15m monitor";

    host = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1";
      description = "Bind address (loopback only; the tailnet gateway fronts it).";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 4730;
      description = "Loopback port for the monitor app.";
    };

    stateDir = lib.mkOption {
      type = lib.types.str;
      default = "${config.home.homeDirectory}/.local/state/dude-gambling-kalshi";
      description = "Watcher state directory containing journal.jsonl.";
    };

    kalshiEnv = lib.mkOption {
      type = lib.types.enum [ "prod" "demo" ];
      default = "prod";
      description = "Kalshi API environment for the public market lookup.";
    };
  };

  config = lib.mkIf cfg.enable {
    home.file = {
      "${appDir}/server.mjs".source = ../monitor/server.mjs;
      "${appDir}/index.html".source = ../monitor/index.html;
      "${appDir}/app.js".source = ../monitor/app.js;
      "${appDir}/style.css".source = ../monitor/style.css;
      "${appDir}/fonts/DSEG7Classic-Bold.woff2".source = ../monitor/fonts/DSEG7Classic-Bold.woff2;
      "${appDir}/fonts/DSEG-LICENSE.txt".source = ../monitor/fonts/DSEG-LICENSE.txt;
    };

    systemd.user.services.dude-gambling-monitor = {
      Unit = {
        Description = "dude2 gambling 15m monitor";
        After = [ "network-online.target" ];
        StartLimitIntervalSec = 0;
      };
      Service = {
        Type = "simple";
        WorkingDirectory = appDir;
        Environment = [
          "PORT=${toString cfg.port}"
          "HOST=${cfg.host}"
          "MONITOR_DIR=${appDir}"
          "GAMBLING_STATE_DIR=${cfg.stateDir}"
          "KALSHI_ENV=${cfg.kalshiEnv}"
          "PATH=${lib.makeBinPath [ pkgs.nodejs_22 pkgs.coreutils ]}:/usr/bin:/bin"
        ];
        ExecStart = "${pkgs.nodejs_22}/bin/node ${appDir}/server.mjs";
        Restart = "always";
        RestartSec = 5;
      };
      Install.WantedBy = [ "default.target" ];
    };
  };
}
