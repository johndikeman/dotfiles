# move the gambling news-research cadence off v1's purpose timer and onto
# dude2. the timer only drops a queue entry; dude2-dispatch starts the
# isolated purpose run.
{ config, pkgs, ... }:

let
  queueDir = "${config.home.homeDirectory}/.config/dude2/queue.d";
  notifyChannelId = "876956553427693571";

  enqueue = pkgs.writeShellScript "dude2-gambling-news-enqueue" ''
    set -eu
    ${pkgs.coreutils}/bin/mkdir -p ${queueDir}
    stamp="$(${pkgs.coreutils}/bin/date -u +%Y%m%dT%H%M%SZ)"
    file="${queueDir}/gambling-news-$stamp.json"
    tmp="$file.tmp"
    ${pkgs.coreutils}/bin/printf '%s\n' '{"purpose":"gambling-news","trigger":"scheduled gambling-news research","channelId":"${notifyChannelId}","context":"scheduled run: research fresh macro/crypto news and write the 2h eth prior."}' > "$tmp"
    ${pkgs.coreutils}/bin/mv "$tmp" "$file"
  '';
in
{
  systemd.user.services.dude2-gambling-news = {
    Unit = {
      Description = "Queue dude2 gambling-news research";
      After = [ "network.target" ];
    };
    Service = {
      Type = "oneshot";
      ExecStart = "${enqueue}";
    };
  };

  systemd.user.timers.dude2-gambling-news = {
    Unit.Description = "dude2 gambling-news research timer";
    Timer = {
      # every 2h during the active day (08:00-22:00 CT)
      OnCalendar = "*-*-* 08/2:00:00 America/Chicago";
      Persistent = true;
    };
    Install.WantedBy = [ "timers.target" ];
  };
}
