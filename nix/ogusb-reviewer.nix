# OffGridUSB answer-quality session reviewer.
#
# The harness keeps its data in git (JSON session files + labels), so the
# reviewer needs a writable clone, not a read-only nix-store checkout. This
# module bootstraps a clone from the private GitHub repo on first start, then
# runs the python stdlib reviewer on loopback. The tailnet gateway exposes it
# at /ogusbreview; it is never bound to the public interface.
{ config, lib, pkgs, ... }:

let
  cfg = config.services.ogusbReviewer;

  setupScript = pkgs.writeShellScript "ogusb-reviewer-setup" ''
    set -eu
    REPO=${lib.escapeShellArg cfg.repoPath}

    # Read the GitHub PAT only when cloning/pulling, not on every service start.
    if [ ! -e "$REPO/.git" ]; then
      ${pkgs.coreutils}/bin/mkdir -p "$(${pkgs.coreutils}/bin/dirname "$REPO")"
      TOKEN="$(${pkgs._1password-cli}/bin/op read ${lib.escapeShellArg cfg.githubTokenRef})"
      AUTH="$(${pkgs.coreutils}/bin/printf 'x-access-token:%s' "$TOKEN" | ${pkgs.coreutils}/bin/base64 -w0)"
      ${pkgs.git}/bin/git -c http.extraHeader="Authorization: basic $AUTH" \
        clone --branch ${lib.escapeShellArg cfg.branch} \
        ${lib.escapeShellArg cfg.remote} "$REPO"
    fi

    # commit-on-save runs as this user; make the clone independent of any
    # global git identity so labels always produce a commit.
    ${pkgs.git}/bin/git -C "$REPO" config user.name ${lib.escapeShellArg cfg.gitUserName}
    ${pkgs.git}/bin/git -C "$REPO" config user.email ${lib.escapeShellArg cfg.gitUserEmail}

    ${lib.optionalString cfg.syncOnStart ''
      # safe fast-forward only: local label commits must never be clobbered.
      if ${pkgs.git}/bin/git -C "$REPO" diff --quiet \
         && ${pkgs.git}/bin/git -C "$REPO" diff --cached --quiet; then
        TOKEN="$(${pkgs._1password-cli}/bin/op read ${lib.escapeShellArg cfg.githubTokenRef})"
        AUTH="$(${pkgs.coreutils}/bin/printf 'x-access-token:%s' "$TOKEN" | ${pkgs.coreutils}/bin/base64 -w0)"
        ${pkgs.git}/bin/git -C "$REPO" -c http.extraHeader="Authorization: basic $AUTH" \
          pull --ff-only || true
      fi
    ''}
  '';

  reviewerScript = pkgs.writeShellScript "ogusb-reviewer" ''
    set -eu
    ${lib.optionalString (cfg.tokenFile != "") ''
      export OGUSB_REVIEW_TOKEN="$(${pkgs.coreutils}/bin/cat ${lib.escapeShellArg cfg.tokenFile})"
    ''}
    exec ${pkgs.python3}/bin/python3 \
      ${lib.escapeShellArg "${cfg.repoPath}/reviewer/server.py"} \
      --repo ${lib.escapeShellArg cfg.repoPath} \
      --host ${lib.escapeShellArg cfg.host} \
      --port ${toString cfg.port}
  '';
in
{
  options.services.ogusbReviewer = {
    enable = lib.mkEnableOption "OffGridUSB answer-quality session reviewer";

    repoPath = lib.mkOption {
      type = lib.types.str;
      default = "${config.home.homeDirectory}/ogusbreview";
      description = "Writable harness clone used by the reviewer (contains sessions/).";
    };

    remote = lib.mkOption {
      type = lib.types.str;
      default = "https://github.com/dudeagent/offlineusbtestharness.git";
      description = "Git remote cloned on first start.";
    };

    branch = lib.mkOption {
      type = lib.types.str;
      default = "main";
      description = "Branch cloned on first start.";
    };

    githubTokenRef = lib.mkOption {
      type = lib.types.str;
      default = "op://AI/dudeagent-github-pat/token";
      description = "1Password reference for a GitHub token with access to the private harness repo.";
    };

    gitUserName = lib.mkOption {
      type = lib.types.str;
      default = "dudeagent";
      description = "Local commit author name for labels saved through the UI.";
    };

    gitUserEmail = lib.mkOption {
      type = lib.types.str;
      default = "dude@johnf.art";
      description = "Local commit author email for labels saved through the UI.";
    };

    syncOnStart = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Fast-forward the clone on start when it has no local changes.";
    };

    environmentFiles = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ "/home/ubuntu/.config/dude/.env" ];
      description = "Environment files providing OP_SERVICE_ACCOUNT_TOKEN for clone/pull.";
    };

    host = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1";
      description = "Bind address (loopback only; the tailnet gateway fronts it).";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 4724;
      description = "Loopback port for the reviewer.";
    };

    tokenFile = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "Optional file containing OGUSB_REVIEW_TOKEN (empty = tailnet-only).";
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.user.services.ogusb-reviewer = {
      Unit = {
        Description = "OffGridUSB session reviewer";
        After = [ "network.target" ];
        StartLimitIntervalSec = 0;
      };
      Service = {
        Type = "simple";
        WorkingDirectory = config.home.homeDirectory;
        Environment = [
          "PATH=${lib.makeBinPath [ pkgs.git pkgs.coreutils ]}:/usr/bin:/bin"
        ];
        EnvironmentFile = cfg.environmentFiles;
        ExecStartPre = "${setupScript}";
        ExecStart = "${reviewerScript}";
        Restart = "on-failure";
        RestartSec = 5;
      };
      Install.WantedBy = [ "default.target" ];
    };
  };
}
