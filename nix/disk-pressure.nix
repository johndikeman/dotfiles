# Disk pressure alerting for the VPS.
#
# A small systemd user timer checks the monitored filesystems every few hours
# and pings Discord when usage crosses the warning/critical thresholds. Alerts
# are state-file backed: we page on transitions (ok -> warn/critical, and back)
# plus a daily repeat while still over the line, so a full disk doesn't spam
# the channel but also doesn't get forgotten.
#
# The Discord bot token is read from 1Password at runtime. `op` needs its
# service-account token, which comes from the existing dude env file by
# default; override `opEnvFile` if that ever moves.
{ config, lib, pkgs, ... }:

let
  cfg = config.services.diskPressureAlerting;
  stateDir = "${config.home.homeDirectory}/.local/state/disk-pressure";

  checkScript = pkgs.writeShellScript "disk-pressure-check" ''
    set -eu

    state_file=${lib.escapeShellArg "${stateDir}/state"}
    warn=${toString cfg.warnPercent}
    crit=${toString cfg.criticalPercent}
    repeat_after=${toString cfg.repeatAfterSeconds}
    channel=${lib.escapeShellArg cfg.channelId}
    token_ref=${lib.escapeShellArg cfg.discordTokenRef}

    now="$(${pkgs.coreutils}/bin/date +%s)"
    worst=0
    detail=""

    for path in ${lib.escapeShellArgs cfg.paths}; do
      pct="$(${pkgs.coreutils}/bin/df -P "$path" | ${pkgs.gawk}/bin/awk 'NR == 2 { gsub(/%/, "", $5); print $5 }')"
      line="$(${pkgs.coreutils}/bin/df -Ph "$path" | ${pkgs.gawk}/bin/awk 'NR == 2 { printf "%s used of %s (%s free, %s)", $3, $2, $4, $5 }')"
      detail="$detail- \`$path\`: $line
    "
      if [ "$pct" -gt "$worst" ]; then
        worst="$pct"
      fi
    done

    level="ok"
    if [ "$worst" -ge "$warn" ]; then
      level="warn"
    fi
    if [ "$worst" -ge "$crit" ]; then
      level="critical"
    fi

    prev_level="ok"
    prev_ts=0
    if [ -f "$state_file" ]; then
      read -r prev_level prev_ts < "$state_file" || true
    fi

    # send on state transitions, on recovery, and once per repeat window while
    # still over the line (otherwise stay quiet).
    send=0
    if [ "$level" != "$prev_level" ]; then
      send=1
    elif [ "$level" != "ok" ] && [ "$now" -ge "$((prev_ts + repeat_after))" ]; then
      send=1
    fi
    [ "$send" -eq 1 ] || exit 0

    msg=""
    if [ "$level" = "critical" ]; then
      msg=":rotating_light: **vps disk pressure: critical** — worst filesystem at ''${worst}%.

    ''${detail}
    nix gc runs weekly. to free space right now:
    \`nix-collect-garbage --delete-older-than 3d\`"
    elif [ "$level" = "warn" ]; then
      msg=":warning: **vps disk pressure: warning** — worst filesystem at ''${worst}%.

    ''${detail}
    nix gc runs weekly; keep an eye on it, or free space with \`nix-collect-garbage --delete-older-than 7d\`."
    elif [ "$prev_level" != "ok" ]; then
      msg=":white_check_mark: **vps disk pressure cleared** — worst filesystem back down to ''${worst}% (below ''${warn}%).

    ''${detail}"
    fi

    [ -n "$msg" ] || exit 0

    token="$(${pkgs._1password-cli}/bin/op read "$token_ref")"
    payload="$(${pkgs.jq}/bin/jq -n --arg content "$msg" '{content: $content}')"

    if ${pkgs.curl}/bin/curl -sf -X POST \
      -H "Authorization: Bot $token" \
      -H "Content-Type: application/json" \
      --data "$payload" \
      "https://discord.com/api/v10/channels/$channel/messages" >/dev/null; then
      printf '%s %s\n' "$level" "$now" > "$state_file"
    else
      echo "disk pressure alert: discord post failed" >&2
      exit 1
    fi
  '';
in
{
  options.services.diskPressureAlerting = {
    enable = lib.mkEnableOption "disk pressure alerting to Discord";

    paths = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ "/" ];
      description = "Filesystem paths to check (any path on the mount is fine).";
    };

    warnPercent = lib.mkOption {
      type = lib.types.int;
      default = 85;
      description = "Usage percentage that triggers a warning.";
    };

    criticalPercent = lib.mkOption {
      type = lib.types.int;
      default = 92;
      description = "Usage percentage that triggers a critical alert.";
    };

    repeatAfterSeconds = lib.mkOption {
      type = lib.types.int;
      default = 86400;
      description = "How often to repeat an unresolved warning/critical alert.";
    };

    schedule = lib.mkOption {
      type = lib.types.str;
      default = "*-*-* 0/6:15:00";
      description = "systemd OnCalendar expression for the check timer.";
    };

    channelId = lib.mkOption {
      type = lib.types.str;
      default = "876956553427693571";
      description = "Discord channel id to post alerts to.";
    };

    discordTokenRef = lib.mkOption {
      type = lib.types.str;
      default = "op://AI/dude 2 discord token/password";
      description = "1Password reference for the Discord bot token.";
    };

    opEnvFile = lib.mkOption {
      type = lib.types.str;
      default = "-${config.home.homeDirectory}/.config/dude/.env";
      description = ''
        Environment file exposing OP_SERVICE_ACCOUNT_TOKEN to `op`.
        A leading `-` makes a missing file non-fatal.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.user.services.disk-pressure-alert = {
      Unit.Description = "Check disk usage and alert Discord on pressure";
      Service = {
        Type = "oneshot";
        ExecStartPre = "${pkgs.coreutils}/bin/mkdir -p ${lib.escapeShellArg stateDir}";
        ExecStart = "${checkScript}";
        EnvironmentFile = [ cfg.opEnvFile ];
      };
    };

    systemd.user.timers.disk-pressure-alert = {
      Unit.Description = "Periodic disk pressure check";
      Timer = {
        OnCalendar = cfg.schedule;
        Persistent = true;
        Unit = "disk-pressure-alert.service";
      };
      Install.WantedBy = [ "timers.target" ];
    };
  };
}
