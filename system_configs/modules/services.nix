# Background services shared between both machines: audio, and the
# per-user session daemons for wallpaper/idle handling.
#
# Bluetooth is deliberately NOT here - only the laptop has Bluetooth
# hardware, so it's defined in hosts/laptop.nix instead.
{ pkgs, ... }:
{
  # ---- Audio (Pipewire) ----------------------------------------------------
  services.pulseaudio.enable = false;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
  };
  
  # ---- Text expander ----------------------------------------------------
  services.espanso = with pkgs; {
    enable = true;
    package = espanso-wayland;
  };
  # Boot race: espanso can start before mango's display exists and crash.
  # Wait 2s between retries and allow 30 tries in 2 minutes, so it keeps
  # trying until the display is up instead of giving up in under a second.
  systemd.user.services.espanso = {
    # Shell matches need sh and system programs (mango…); the default
    # service PATH only has coreutils/grep/sed/findutils/systemd.
    path = [ "/run/current-system/sw" ];
    # Its popups (forms, choices) are GTK3: draw them with the Themey theme
    # (~/.themes/Themey, from ~/Claude/Themey) instead of the system one.
    environment.GTK_THEME = "Themey";
    serviceConfig.RestartSec = 2;
    unitConfig = {
      StartLimitIntervalSec = 120;
      StartLimitBurst = 30;
    };
  };
  # ---- Per-session daemons --------------------------------------------------
  # Idle, lock and the wallpaper are Nino's job (Quickshell), started from
  # assets/scripts/startup. xwayland-satellite was only in the laptop
  # config; it moved to hosts/LT0.nix with niri.
  security.pam.services.ly.enableGnomeKeyring = true;
  # Nino's lock screen (lock.qml, PamContext config "nino-lock")...
  security.pam.services.nino-lock.enableGnomeKeyring = true;
}
