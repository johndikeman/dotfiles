{ pkgs, ... }:

{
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
  ];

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
  };

  # Let Home Manager install and manage itself.
  programs.home-manager.enable = true;

  services.dude-agent = {
    enable = true;

    # the dispatcher polls quickly and fires only after seven quiet minutes.
    fileWatch.pollIntervalMs = 5000;
    fileWatch.quietPeriodMs = 420000;
    environmentFiles = [ "/home/ubuntu/dude-workspace/.env" ];
    notifyChannelId = "876956553427693571";

    # weekly meal planner: sunday 10:00 cdt — reads the recipes vault,
    # pantry state and discord feedback, writes the plan + shopping list
    # to the main vault + discord, and front-loads prep via calendar
    purposes.meal-planner = {
      # Sun *-*-* is sunday only; Persistent=true catches missed runs
      interval = "Sun *-*-* 10:00:00";
    };

    # sync john's second obsidian vault (recipes) alongside main
    obsidianSync.extraVaults = [
      {
        name = "recipes";
        path = "/home/ubuntu/recipes";
      }
    ];
  };

}
