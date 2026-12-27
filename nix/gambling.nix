# dude-gambling watcher: quotes the polymarket eth 15m window, pings discord
# when a fee-aware edge clears the bar, handles yes/no button interactions
# (forwarded by the dude2 gateway over loopback) and posts bet results into a
# thread on the alert message.
#
# the project is a private repo, so this bootstraps/updates a writable clone
# (same pattern as the ogusb reviewer) and runs it from the clone rather than
# the nix store.
{ config, lib, pkgs, ... }:

let
  cfg = config.services.dudeGambling;

  setupScript = pkgs.writeShellScript "dude-gambling-setup" ''
    set -eu
    REPO=${lib.escapeShellArg cfg.repoPath}

    # a manually started watcher would fight this one for the state file and
    # the interaction port.
    ${pkgs.procps}/bin/pkill -f 'node .*src/cli.js watch' 2>/dev/null || true

    if [ ! -e "$REPO/.git" ]; then
      ${pkgs.coreutils}/bin/mkdir -p "$(${pkgs.coreutils}/bin/dirname "$REPO")"
      TOKEN="$(${pkgs._1password-cli}/bin/op read ${lib.escapeShellArg cfg.githubTokenRef})"
      AUTH="$(${pkgs.coreutils}/bin/printf 'x-access-token:%s' "$TOKEN" | ${pkgs.coreutils}/bin/base64 -w0)"
      ${pkgs.git}/bin/git -c http.extraHeader="Authorization: basic $AUTH" \
        clone --branch ${lib.escapeShellArg cfg.branch} \
        ${lib.escapeShellArg cfg.remote} "$REPO"
    fi

    ${lib.optionalString cfg.syncOnStart ''
      if [ -z "$(${pkgs.git}/bin/git -C "$REPO" status --porcelain)" ]; then
        TOKEN="$(${pkgs._1password-cli}/bin/op read ${lib.escapeShellArg cfg.githubTokenRef})"
        AUTH="$(${pkgs.coreutils}/bin/printf 'x-access-token:%s' "$TOKEN" | ${pkgs.coreutils}/bin/base64 -w0)"
        ${pkgs.git}/bin/git -C "$REPO" -c http.extraHeader="Authorization: basic $AUTH" \
          pull --ff-only || true
      fi
    ''}

    if [ ! -d "$REPO/node_modules" ]; then
      ${pkgs.nodejs_22}/bin/npm --prefix "$REPO" ci --omit=dev
    fi
  '';

  runScript = pkgs.writeShellScript "dude-gambling-watch" ''
    set -eu
    export GAMBLING_DISCORD_BOT_TOKEN="$(${pkgs._1password-cli}/bin/op read ${lib.escapeShellArg cfg.discordTokenRef})"
    export GAMBLING_DISCORD_CHANNEL_ID=${lib.escapeShellArg cfg.discordChannelId}
    ${lib.optionalString (cfg.discordAllowedUserId != "") ''
      export GAMBLING_DISCORD_ALLOWED_USER_ID=${lib.escapeShellArg cfg.discordAllowedUserId}
    ''}
    ${lib.optionalString (cfg.obsidianDir != "") ''
      export OBSIDIAN_DIR=${lib.escapeShellArg cfg.obsidianDir}
    ''}
    export GAMBLING_VENUE=${lib.escapeShellArg cfg.venue}
    export GAMBLING_EXECUTE=${if cfg.execute then "1" else "0"}
    export GAMBLING_MODEL=${lib.escapeShellArg cfg.model}
    export GAMBLING_WINDOW_MINUTES=${toString cfg.windowMinutes}
    export GAMBLING_WATCH_INTERVAL_MS=${toString cfg.watchIntervalMs}
    export GAMBLING_RESOLVE_INTERVAL_MS=${toString cfg.resolveIntervalMs}
    export GAMBLING_ALERT_EDGE_DROP=${toString cfg.alertEdgeDrop}
    export GAMBLING_BANKROLL_REFRESH_MS=${toString cfg.bankrollRefreshMs}
    export GAMBLING_PRICE_SOURCE=${lib.escapeShellArg cfg.priceSource}
    export GAMBLING_EDGE_MARGIN=${toString cfg.edgeMargin}
    export GAMBLING_MAX_FRACTION=${toString cfg.maxFraction}
    export GAMBLING_MIN_PRICE=${toString cfg.minPrice}
    export GAMBLING_MIN_PROB=${toString cfg.minProb}
    export GAMBLING_MAX_EDGE=${toString cfg.maxEdge}
    export GAMBLING_REFLECT_APPLY=${if cfg.reflectApply then "1" else "0"}
    export GAMBLING_QUIET_START_HOUR=${toString cfg.quietStartHour}
    export GAMBLING_QUIET_END_HOUR=${toString cfg.quietEndHour}
    export GAMBLING_QUIET_TIME_ZONE=${lib.escapeShellArg cfg.quietTimeZone}
    ${lib.optionalString (cfg.kalshiApiKeyIdRef != "") ''
      export KALSHI_API_KEY_ID="$(${pkgs._1password-cli}/bin/op read ${lib.escapeShellArg cfg.kalshiApiKeyIdRef})"
    ''}
    ${lib.optionalString (cfg.kalshiPrivateKeyRef != "") ''
      export KALSHI_PRIVATE_KEY="$(${pkgs._1password-cli}/bin/op read ${lib.escapeShellArg cfg.kalshiPrivateKeyRef})"
    ''}
    export GAMBLING_PORT=${toString cfg.port}
    export GAMBLING_STATE_DIR=${lib.escapeShellArg cfg.stateDir}
    exec ${pkgs.nodejs_22}/bin/node ${lib.escapeShellArg "${cfg.repoPath}/src/cli.js"} watch
  '';
in
{
  options.services.dudeGambling = {
    enable = lib.mkEnableOption "dude-gambling eth up/down watcher";

    repoPath = lib.mkOption {
      type = lib.types.str;
      default = "${config.home.homeDirectory}/dude-gambling";
      description = "Writable clone of the private dude-gambling repo.";
    };

    remote = lib.mkOption {
      type = lib.types.str;
      default = "https://github.com/dudeagent/dude-gambling.git";
      description = "Git remote cloned on first start.";
    };

    branch = lib.mkOption {
      type = lib.types.str;
      default = "main";
      description = "Branch cloned on first start.";
    };

    syncOnStart = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Fast-forward the clone on start when it has no local changes.";
    };

    githubTokenRef = lib.mkOption {
      type = lib.types.str;
      default = "op://AI/dudeagent-github-pat/token";
      description = "1Password reference for a GitHub token with access to the private gambling repo.";
    };

    discordTokenRef = lib.mkOption {
      type = lib.types.str;
      default = "op://AI/dude 2 discord token/password";
      description = "1Password reference for the discord bot token.";
    };

    discordChannelId = lib.mkOption {
      type = lib.types.str;
      default = "876956553427693571";
      description = "Channel where edge alerts and buttons are posted.";
    };

    discordAllowedUserId = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "Only this discord user may confirm/skip bets (empty = anyone).";
    };

    obsidianDir = lib.mkOption {
      type = lib.types.str;
      default = "${config.home.homeDirectory}/vault";
      description = "Obsidian vault root for reflection reports (empty = state dir).";
    };

    stateDir = lib.mkOption {
      type = lib.types.str;
      default = "${config.home.homeDirectory}/.local/state/dude-gambling-kalshi";
      description = "Persistent watcher/journal state.";
    };

    edgeMargin = lib.mkOption {
      type = lib.types.float;
      default = 0.02;
      description = "Extra edge required for a ping on top of edgeThreshold (e.g. 2pp).";
    };

    maxFraction = lib.mkOption {
      type = lib.types.float;
      default = 0.04;
      description = "Hard cap on stake as a fraction of bankroll (4% by default).";
    };

    minPrice = lib.mkOption {
      type = lib.types.float;
      default = 0.35;
      description = "Lowest per-share price we'll trade. kills longshot entries.";
    };

    minProb = lib.mkOption {
      type = lib.types.float;
      default = 0.70;
      description = "Only alert when the picked side's model probability clears this floor.";
    };

    maxEdge = lib.mkOption {
      type = lib.types.float;
      default = 0.20;
      description = "Sanity cap on fee-aware edge; above this is treated as a model bug.";
    };

    reflectApply = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Apply reflection tuning when it clears the bootstrap + improvement gates.";
    };

    quietStartHour = lib.mkOption {
      type = lib.types.int;
      default = 0;
      description = "Local hour (0-23) when quiet hours start (midnight by default).";
    };

    quietEndHour = lib.mkOption {
      type = lib.types.int;
      default = 8;
      description = "Local hour (0-23) when quiet hours end.";
    };

    quietTimeZone = lib.mkOption {
      type = lib.types.str;
      default = "America/Chicago";
      description = "Timezone for quiet hours (daost trades CT).";
    };

    priceSource = lib.mkOption {
      type = lib.types.str;
      default = "cfbenchmarks";
      description = "Kalshi spot source: cfbenchmarks (the settlement index) or hyperliquid.";
    };

    model = lib.mkOption {
      type = lib.types.str;
      default = "twap-ewma-abs";
      description = "Active model (twap-ewma-abs = TWAP-exact EWMA-ABS default).";
    };

    windowMinutes = lib.mkOption {
      type = lib.types.int;
      default = 15;
      description = "Market window duration in minutes (display/config guard; venues are 15m).";
    };

    watchIntervalMs = lib.mkOption {
      type = lib.types.int;
      default = 20000;
      description = "How often to quote the active window.";
    };

    resolveIntervalMs = lib.mkOption {
      type = lib.types.int;
      default = 60000;
      description = "How often to check ended windows for settlement.";
    };

    bankrollRefreshMs = lib.mkOption {
      type = lib.types.int;
      default = 60000;
      description = "How often to refresh the live bankroll used by kelly sizing.";
    };

    alertEdgeDrop = lib.mkOption {
      type = lib.types.float;
      default = 0.01;
      description = "Only re-confirm if the edge dropped by more than this (1pp).";
    };

    venue = lib.mkOption {
      type = lib.types.str;
      default = "kalshi";
      description = "Market backend: kalshi or polymarket.";
    };

    execute = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Place real orders (GAMBLING_EXECUTE=1). leave off for paper.";
    };

    kalshiApiKeyIdRef = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "1Password ref for the kalshi API key id (empty = no auth / paper only).";
    };

    kalshiPrivateKeyRef = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "1Password ref for the kalshi RSA/Ed25519 private key PEM.";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 4789;
      description = "Loopback port for forwarded discord button interactions.";
    };

    environmentFiles = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ "${config.home.homeDirectory}/.config/dude/.env" ];
      description = "Environment files providing OP_SERVICE_ACCOUNT_TOKEN.";
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.user.services.dude-gambling = {
      Unit = {
        Description = "dude-gambling eth up/down watcher";
        After = [ "network-online.target" ];
        StartLimitIntervalSec = 0;
      };
      Service = {
        Type = "simple";
        WorkingDirectory = cfg.repoPath;
        Environment = [
          "PATH=${lib.makeBinPath [ pkgs.git pkgs.coreutils pkgs.nodejs_22 pkgs._1password-cli pkgs.procps ]}:/usr/bin:/bin"
        ];
        EnvironmentFile = cfg.environmentFiles;
        ExecStartPre = "${setupScript}";
        ExecStart = "${runScript}";
        Restart = "always";
        RestartSec = 10;
      };
      Install.WantedBy = [ "default.target" ];
    };
  };
}
