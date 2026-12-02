{
  config,
  lib,
  pkgs,
  ...
}:

let
  palette = config.colorScheme.palette;
in
{
  # Dunst kept drifting away from the active nix-colors palette. Everything
  # here is derived from it so theme swaps also re-theme notifications.
  services.dunst = {
    enable = true;
    iconTheme = {
      package = pkgs.papirus-icon-theme;
      name = "Papirus-Dark";
      size = "32x32";
    };

    settings = {
      global = {
        width = 360;
        height = 320;
        origin = "top-right";
        offset = "18x48";
        transparency = 6;
        frame_width = 1;
        frame_color = palette.base0D;
        separator_color = "frame";
        separator_height = 2;
        corner_radius = 14;
        padding = 14;
        horizontal_padding = 16;
        text_icon_padding = 14;
        icon_position = "left";
        max_icon_size = 48;
        progress_bar = true;
        progress_bar_height = 4;
        progress_bar_frame_width = 0;
        progress_bar_min_width = 150;
        progress_bar_max_width = 300;
        markup = "full";
        format = "<b>%s</b>\n%b";
        font = "Cartograph CF 10";
        highlight = palette.base0A;
      };

      urgency_low = {
        background = palette.base01;
        foreground = palette.base05;
        frame_color = palette.base0D;
        timeout = 5;
      };

      urgency_normal = {
        background = palette.base01;
        foreground = palette.base05;
        frame_color = palette.base0D;
        timeout = 8;
      };

      urgency_critical = {
        background = palette.base01;
        foreground = palette.base05;
        frame_color = palette.base08;
        timeout = 0;
      };
    };
  };
}
