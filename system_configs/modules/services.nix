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
  # ---- Per-session daemons --------------------------------------------------
  # Idle, lock and the wallpaper are Nino's job (Quickshell), started from
  # assets/scripts/startup. xwayland-satellite was only in the laptop
  # config; it moved to hosts/LT0.nix with niri.
  security.pam.services.ly.enableGnomeKeyring = true;
  # Nino's lock screen (lock.qml, PamContext config "nino-lock")...
  security.pam.services.nino-lock.enableGnomeKeyring = true;
}
