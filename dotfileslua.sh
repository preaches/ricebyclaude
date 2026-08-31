#!/usr/bin/env bash
#
# Setup script for https://github.com/43PR/dotfiles — NEW Lua/Noctalia branch
# on CachyOS / Hyprland 0.55+, German keyboard layout.
#
# IMPORTANT CONTEXT (read before running):
# The 43PR/dotfiles repo is, at the time this script was written, MID-MIGRATION
# from the old Waybar/Rofi/Wlogout/hyprlang setup to CachyOS's new stock
# "Hyprland Noctalia" Lua-based profile. Its own install.sh, packages.txt, and
# README are currently inconsistent with the actual file tree (the config
# folder was renamed .config -> CachyOs, packages.txt still lists the old
# waybar/wlogout/quickshell packages, and default apps in variables.lua are
# still CachyOS's generic Dolphin/Firefox/GNOME choices, not 43PR's own
# Thunar/Brave/xed from the README). This script works around all of that
# rather than relying on the repo's own (currently broken) install.sh.
#
# What changed vs. the old (hyprlang/.conf) script:
#   - Noctalia now replaces Waybar, the Rofi app-picker, wlogout, and the
#     quickshell wallpaper picker entirely (one shell, controlled via
#     `noctalia msg ...`). Rofi itself is kept only because the repo's own
#     opacity-switcher script (SUPER+O) still shells out to it.
#   - Hyprland's own config is now Lua (hyprland.lua + config/*.lua), not
#     hyprland.conf/keybinds.conf/rules.conf.
#   - hyprlock.conf no longer ships in the repo; Noctalia handles session
#     lock (SUPER+L) itself, so the old hyprlock German-layout-indicator
#     fix no longer applies.
#   - Spicetify's theme/Marketplace config is no longer shipped in the repo
#     (no config-xpui.ini). This script re-applies spicetify with the
#     Marketplace custom app enabled via spicetify's own CLI, but does not
#     force a specific visual theme, since the old one isn't here anymore.
#   - Everything unrelated to Hyprland's own config format (SDDM theme,
#     Discord XWayland fix, Spotify/Spicetify) carries over unchanged.
#
# Run as your normal user (it uses sudo where needed).

set -uo pipefail

REPO_URL="https://github.com/43PR/dotfiles.git"
CLONE_DIR="$HOME/.local/src/43PR-dotfiles-lua"
BACKUP_DIR="$HOME/.config-backup-lua-$(date +%Y%m%d-%H%M%S)"

info()  { echo -e "\e[1;34m[*]\e[0m $*"; }
warn()  { echo -e "\e[1;33m[!]\e[0m $*"; }
ok()    { echo -e "\e[1;32m[+]\e[0m $*"; }

if [ "$EUID" -eq 0 ]; then
  echo "Please do not run this as root. Run as your normal user." >&2
  exit 1
fi

# ---------------------------------------------------------------------------
# 1. Detect AUR helper
# ---------------------------------------------------------------------------
AUR_HELPER=""
if command -v paru >/dev/null 2>&1; then
  AUR_HELPER="paru"
elif command -v yay >/dev/null 2>&1; then
  AUR_HELPER="yay"
else
  warn "No AUR helper (paru/yay) found. Installing paru..."
  sudo pacman -S --needed --noconfirm base-devel git
  git clone https://aur.archlinux.org/paru.git /tmp/paru-build
  (cd /tmp/paru-build && makepkg -si --noconfirm)
  AUR_HELPER="paru"
fi
ok "Using AUR helper: $AUR_HELPER"

# ---------------------------------------------------------------------------
# 2. Packages
#    Corrected vs. the repo's own (stale) packages.txt: drops waybar/
#    wlogout/quickshell (replaced by Noctalia), adds noctalia itself, plus
#    everything needed for the carried-over customizations (Spotify,
#    Spicetify, Discord, SDDM theme).
# ---------------------------------------------------------------------------
OFFICIAL_PKGS=(
  hyprland rofi hyprlock jq xdg-desktop-portal-hyprland xorg-xwayland
  awww grim slurp imagemagick
  cliphist wl-clipboard
  pipewire pipewire-pulse wireplumber
  kitty thunar xed
  tumbler ffmpegthumbnailer papirus-icon-theme nwg-look
  mpv
  ttf-jetbrains-mono-nerd ttf-font-awesome
  curl unzip gammastep brightnessctl nvtop btop cava fastfetch
  spotify-launcher sddm python pciutils
)

AUR_PKGS=(
  noctalia-shell
  hyprmod
  papirus-folders
  spicetify-cli
  discord
  uwsm
  sddm-theme-sugar-candy-git
)

info "Installing official repo packages..."
sudo pacman -S --needed --noconfirm "${OFFICIAL_PKGS[@]}"

info "Installing AUR packages (this can take a while)..."
"$AUR_HELPER" -S --needed --noconfirm "${AUR_PKGS[@]}"

ok "Package installation done."

# ---------------------------------------------------------------------------
# 3. Clone the dotfiles
# ---------------------------------------------------------------------------
if [ -d "$CLONE_DIR" ]; then
  info "Repo already cloned, pulling latest..."
  git -C "$CLONE_DIR" pull
else
  info "Cloning $REPO_URL ..."
  git clone --depth=1 "$REPO_URL" "$CLONE_DIR"
fi

if [ ! -d "$CLONE_DIR/CachyOs" ]; then
  echo "Expected $CLONE_DIR/CachyOs not found — the repo's layout may have" >&2
  echo "changed again since this script was written. Check the repo by hand." >&2
  exit 1
fi

# ---------------------------------------------------------------------------
# 4. Backup existing configs that would be overwritten
# ---------------------------------------------------------------------------
mkdir -p "$BACKUP_DIR"
for d in fastfetch fish hypr kitty noctalia rofi; do
  if [ -e "$HOME/.config/$d" ]; then
    info "Backing up existing ~/.config/$d -> $BACKUP_DIR/$d"
    mv "$HOME/.config/$d" "$BACKUP_DIR/$d"
  fi
done
ok "Backups saved to $BACKUP_DIR"

# ---------------------------------------------------------------------------
# 5. Copy dotfiles into place
#    NOTE: the repo's own install.sh copies from "$REPO_DIR/.config", which
#    no longer exists (renamed to CachyOs) -- that's why it currently fails.
#    We copy from the real path instead.
# ---------------------------------------------------------------------------
mkdir -p "$HOME/.config"
cp -a "$CLONE_DIR/CachyOs/." "$HOME/.config/"
mkdir -p "$HOME/Pictures"
cp -a "$CLONE_DIR/Wallpapers/." "$HOME/Pictures/Wallpapers/"
ok "Dotfiles copied to ~/.config, wallpapers copied to ~/Pictures/Wallpapers"

# ---------------------------------------------------------------------------
# 6. Fix hardcoded /home/user paths (opacity.sh, fastfetch config)
# ---------------------------------------------------------------------------
info "Fixing hardcoded /home/user paths -> $HOME ..."
grep -rl "/home/user" "$HOME/.config" 2>/dev/null | while read -r f; do
  sed -i "s#/home/user#$HOME#g" "$f"
done
chmod +x "$HOME/.config/hypr/scripts/"*.sh 2>/dev/null || true
ok "Hardcoded paths fixed."

# ---------------------------------------------------------------------------
# 7. German keyboard layout
#    inputs.lua ships with no kb_layout key at all (defaults to system/US),
#    so insert one into the existing hl.config({ input = { ... } }) table
#    rather than trying to replace a value that isn't there.
# ---------------------------------------------------------------------------
INPUTS_LUA="$HOME/.config/hypr/config/inputs.lua"
if [ -f "$INPUTS_LUA" ]; then
  if grep -q 'kb_layout' "$INPUTS_LUA"; then
    sed -i 's/kb_layout = "[^"]*"/kb_layout = "de"/' "$INPUTS_LUA"
  else
    sed -i '/input = {/a\        kb_layout = "de",' "$INPUTS_LUA"
  fi
  ok "German keyboard layout set in $INPUTS_LUA"
else
  warn "$INPUTS_LUA not found — skipping keyboard layout fix."
fi

# ---------------------------------------------------------------------------
# 8. Safe monitor default
#    monitors.lua unconditionally disables eDP-1 (the original author's
#    desk setup with an external monitor) -- exact same black-screen risk
#    on a laptop-only machine as the old hyprlang version had. The second
#    block (output = MONITOR1, which defaults to "" in variables.lua) is
#    already a safe catch-all for every connected monitor, so we just
#    remove the eDP-1-disable block instead of trying to guess a real name.
# ---------------------------------------------------------------------------
MONITORS_LUA="$HOME/.config/hypr/config/monitors.lua"
if [ -f "$MONITORS_LUA" ]; then
  python3 - "$MONITORS_LUA" <<'PYEOF'
import re, sys
path = sys.argv[1]
with open(path) as f:
    content = f.read()
pattern = re.compile(
    r'hl\.monitor\(\{\s*output\s*=\s*"eDP-1",\s*disabled\s*=\s*true,\s*\}\)\s*\n*',
    re.DOTALL,
)
new_content, n = pattern.subn('', content)
if n == 0:
    print("WARN: eDP-1 disable block not found, leaving monitors.lua untouched")
else:
    with open(path, "w") as f:
        f.write(new_content)
    print(f"Removed {n} eDP-1-disable block(s).")
PYEOF
  ok "Monitor config now relies solely on the safe MONITOR1=\"\" catch-all."
else
  warn "$MONITORS_LUA not found — skipping monitor fix."
fi

# ---------------------------------------------------------------------------
# 9. Default apps: Thunar / Brave / xed (matches the README's stated
#    features; variables.lua currently still has CachyOS's stock Noctalia
#    defaults -- Dolphin/Firefox/GNOME Text Editor -- since 43PR hasn't
#    re-branded this file yet after importing the new base).
# ---------------------------------------------------------------------------
VARIABLES_LUA="$HOME/.config/hypr/config/variables.lua"
if [ -f "$VARIABLES_LUA" ]; then
  sed -i 's/FILE_MANAGER = "[^"]*"/FILE_MANAGER = "thunar"/' "$VARIABLES_LUA"
  sed -i 's/BROWSER *= "[^"]*"/BROWSER      = "brave"/' "$VARIABLES_LUA"
  sed -i 's/EDITOR *= "[^"]*"/EDITOR       = "xed"/' "$VARIABLES_LUA"
  ok "Default apps set to Thunar / Brave / xed in $VARIABLES_LUA"
else
  warn "$VARIABLES_LUA not found — skipping default-app fix."
fi

# ---------------------------------------------------------------------------
# 7b2. Optional: keep or disable Brave's rice transparency
#      windowrules.lua now applies a BLANKET 0.8 opacity to every window
#      (not just a specific app list like the old rules.conf did). To keep
#      Brave fully opaque without touching that blanket rule (which SUPER+O
#      / opacity.sh cycles at runtime), we append a more specific rule for
#      brave-browser that Hyprland evaluates after it, overriding just that
#      one app.
# ---------------------------------------------------------------------------
WINDOWRULES_LUA="$HOME/.config/hypr/config/windowrules.lua"
if [ -f "$WINDOWRULES_LUA" ]; then
  BRAVE_OPACITY_ANSWER="y"
  if [ -t 0 ]; then
    read -rp "Keep Brave's window transparency from the rice? [Y/n] " -t 30 BRAVE_OPACITY_ANSWER || BRAVE_OPACITY_ANSWER="y"
  fi
  case "$BRAVE_OPACITY_ANSWER" in
    [nN]*)
      if grep -q 'brave-browser.*opacity = "1.0 override"' "$WINDOWRULES_LUA"; then
        ok "Brave opacity override already present, skipping."
      else
        {
          echo ""
          echo "-- Keep Brave fully opaque despite the blanket opacity rule above"
          echo '-- (added by setup script; SUPER+O / opacity.sh only touches the FIRST'
          echo "-- opacity rule in this file, so this one is unaffected by that toggle)"
          echo 'hl.window_rule({ match = { class = "^(brave-browser)$" }, opacity = "1.0 override" })'
        } >> "$WINDOWRULES_LUA"
        ok "Brave will render fully opaque."
      fi
      ;;
    *)
      ok "Keeping Brave's transparency (default rice look)."
      ;;
  esac
else
  warn "$WINDOWRULES_LUA not found — skipping Brave opacity option."
fi

# ---------------------------------------------------------------------------
# 10. Spotify via spotify-launcher + Spicetify (Marketplace only -- the
#     repo no longer ships a spicetify theme/config-xpui.ini, so there's
#     no specific visual theme to re-apply here anymore).
# ---------------------------------------------------------------------------
SPOTIFY_INSTALL_DIR="$HOME/.local/share/spotify-launcher/install/usr/share/spotify"

info "Running spotify-launcher once to download/install the Spotify client..."
spotify-launcher >/tmp/spotify-launcher.log 2>&1 &
SPOTIFY_PID=$!
for i in $(seq 1 60); do
  [ -d "$SPOTIFY_INSTALL_DIR" ] && break
  sleep 1
done
sleep 3
pkill -f spotify 2>/dev/null || true
wait "$SPOTIFY_PID" 2>/dev/null || true

if [ -d "$SPOTIFY_INSTALL_DIR" ]; then
  ok "Spotify installed to $SPOTIFY_INSTALL_DIR"
  info "Configuring spicetify (spotify_path + Marketplace)..."
  spicetify config spotify_path "$SPOTIFY_INSTALL_DIR" >/dev/null 2>&1 || true
  spicetify config custom_apps marketplace >/dev/null 2>&1 || true
  spicetify restore >/dev/null 2>&1 || true
  if spicetify backup apply; then
    ok "Spicetify applied with Marketplace enabled. No specific theme is set --"
    ok "open the Marketplace (gear icon in Spotify) to pick one."
  else
    warn "spicetify backup apply failed — run manually later: spicetify restore; spicetify backup apply"
  fi
else
  warn "Spotify didn't finish downloading/installing within 60s (slow connection?) — run 'spotify-launcher' manually later, then 'spicetify restore; spicetify backup apply'."
fi

# ---------------------------------------------------------------------------
# 11. Discord: force XWayland so global mute/deafen keybinds work
#     (unchanged from before -- entirely independent of Hyprland's config
#     format, this is purely a Discord .desktop launcher patch)
# ---------------------------------------------------------------------------
info "Patching Discord's .desktop launcher to force XWayland..."
DISCORD_DESKTOP_CANDIDATES=(
  "/usr/share/applications/discord.desktop"
  "/var/lib/flatpak/exports/share/applications/com.discordapp.Discord.desktop"
  "$HOME/.local/share/flatpak/exports/share/applications/com.discordapp.Discord.desktop"
)
DISCORD_SRC=""
for c in "${DISCORD_DESKTOP_CANDIDATES[@]}"; do
  if [ -f "$c" ]; then
    DISCORD_SRC="$c"
    break
  fi
done

if [ -n "$DISCORD_SRC" ]; then
  DISCORD_DEST_DIR="$HOME/.local/share/applications"
  DISCORD_DEST="$DISCORD_DEST_DIR/$(basename "$DISCORD_SRC")"
  mkdir -p "$DISCORD_DEST_DIR"
  cp "$DISCORD_SRC" "$DISCORD_DEST"
  if ! grep -q -- '--ozone-platform=x11' "$DISCORD_DEST"; then
    sed -i -E 's|^(Exec=\S+)|\1 --ozone-platform=x11|' "$DISCORD_DEST"
  fi
  if grep -q -- '--ozone-platform=x11' "$DISCORD_DEST"; then
    ok "Discord will launch via XWayland: $(grep '^Exec=' "$DISCORD_DEST")"
    update-desktop-database "$DISCORD_DEST_DIR" 2>/dev/null || true
  else
    warn "Couldn't patch $DISCORD_DEST — check its Exec= line manually."
  fi
else
  warn "No Discord .desktop file found — skipping the XWayland fix (re-run after Discord installs)."
fi

# ---------------------------------------------------------------------------
# 12. Theme the SDDM login screen (Sugar Candy) -- identical to the old
#     script, completely independent of Hyprland's config format.
# ---------------------------------------------------------------------------
info "Enabling SDDM..."
sudo systemctl enable sddm.service 2>/dev/null || true

info "Installing the Sugar Candy SDDM theme..."
SDDM_THEME_DIR="/usr/share/sddm/themes/Sugar-Candy"
SDDM_BG_SOURCE="$HOME/Pictures/Wallpapers/w2.jpg"

if [ -f "$SDDM_THEME_DIR/theme.conf" ] && [ -f "$SDDM_BG_SOURCE" ]; then
  sudo mkdir -p "$SDDM_THEME_DIR/Backgrounds"
  sudo cp "$SDDM_BG_SOURCE" "$SDDM_THEME_DIR/Backgrounds/rice-background.jpg"
  sudo sed -i 's|^Background=.*|Background="Backgrounds/rice-background.jpg"|'  "$SDDM_THEME_DIR/theme.conf"
  sudo sed -i 's|^DimBackgroundImage=.*|DimBackgroundImage="0.25"|'              "$SDDM_THEME_DIR/theme.conf"
  sudo sed -i 's|^PartialBlur=.*|PartialBlur="true"|'                           "$SDDM_THEME_DIR/theme.conf"
  sudo sed -i 's|^BlurRadius=.*|BlurRadius="60"|'                               "$SDDM_THEME_DIR/theme.conf"
  sudo sed -i 's|^MainColor=.*|MainColor="white"|'                              "$SDDM_THEME_DIR/theme.conf"
  sudo sed -i 's|^AccentColor=.*|AccentColor="#9b9b9b"|'                        "$SDDM_THEME_DIR/theme.conf"
  sudo sed -i 's|^BackgroundColor=.*|BackgroundColor="#000000"|'                "$SDDM_THEME_DIR/theme.conf"
  ok "Sugar Candy configured with a rice wallpaper, blur, and monochrome colors."
else
  warn "Sugar Candy's theme.conf or the wallpaper wasn't found — theme installed but left on defaults."
fi
sudo mkdir -p /etc/sddm.conf.d
sudo tee /etc/sddm.conf.d/theme.conf >/dev/null <<'SDDMEOF'
[Theme]
Current=Sugar-Candy
SDDMEOF
ok "SDDM will use Sugar-Candy on the next login screen."

# ---------------------------------------------------------------------------
# 13. Enable user audio services (from the repo's own install.sh -- this
#     part of it was correct, so it's kept as-is)
# ---------------------------------------------------------------------------
# ---------------------------------------------------------------------------
# 15. Write a plain-text keybind reference to ~/keybinds.txt
#     Regenerated from the actual ~/.config/hypr/config/binds.lua content
#     (the old list described Rofi/Wlogout/Waybar binds that no longer
#     exist in this Noctalia-based setup).
# ---------------------------------------------------------------------------
info "Writing keybind reference to $HOME/keybinds.txt..."
cat > "$HOME/keybinds.txt" <<'KEYBINDSEOF'
Keybind list for the Noctalia-based setup (mod = SUPER). Full source of
truth: ~/.config/hypr/config/binds.lua

Apps / launchers
Bind                    Action
SUPER + T               open terminal
SUPER + E               open file manager (Thunar)
SUPER + B               open browser (Brave)
SUPER + Return          open text editor (xed)
SUPER + C               open calculator
SUPER + D               app launcher (Noctalia panel)
SUPER + .               emoji picker (Noctalia launcher /emo)
CTRL + SHIFT + Escape   terminal with btop

Window management
Bind                                 Action
SUPER + Q                           close active window
SUPER + F                           toggle fullscreen
SUPER + J                           toggle split layout
SUPER + Space                       toggle floating + resize to 70%x70% + center
SUPER + Left/Right/Up/Down          move focus
SUPER + SHIFT + Left/Right/Up/Down  move window
SUPER + SHIFT + 1/2/3               move window to monitor 1/2/3
ALT + Tab                           cycle windows
SUPER + Tab                         Noctalia window switcher
Mouse: SUPER + mouse:272 drag       move window
Mouse: SUPER + mouse:273 drag       resize window
SUPER + Minus / Plus                zoom out / in

Workspaces
Bind                              Action
SUPER + 1-9, 0                    switch workspace (absolute)
SUPER + SHIFT + 1-9, 0            move window to workspace (relative to monitor)
SUPER + CTRL + Left/Right         adjacent workspace on current monitor
SUPER + CTRL + Down               next empty workspace
SUPER + mouse wheel               scroll through workspaces
SUPER + SHIFT + S                 move window to special workspace (scratchpad)
SUPER + S                         toggle special workspace

System / session
Bind              Action
SUPER + L         lock screen (Noctalia)
SUPER + Escape    exit Hyprland (hyprctl kill)
SUPER + Z         Noctalia settings toggle
SUPER + X         Noctalia control center
SUPER + A         Noctalia notifications
SUPER + ALT + C   Noctalia session/power menu
SUPER + O         switch window opacity (rofi-driven cycle, SEE NOTE below)

Screenshots
Bind             Action
Print            hyprpicker (color picker)
SUPER + P        region screenshot (Noctalia)
SUPER + Print    fullscreen screenshot (Noctalia)

Wallpaper / Clipboard
Bind                Action
SUPER + SHIFT + W   wallpaper picker (Noctalia panel)
SUPER + V           clipboard history (Noctalia panel)

Hardware keys (no mod)
Bind                                 Action
XF86AudioRaiseVolume/LowerVolume     volume via Noctalia
XF86AudioMute                       toggle mute via Noctalia
XF86AudioMicMute                    toggle mic mute via Noctalia
XF86AudioPlay/Pause/Next/Prev       media controls via Noctalia
XF86MonBrightnessUp/Down            brightness via Noctalia
XF86Calculator                      open calculator

NOTE on SUPER+O (opacity switcher): this still shells out to Rofi
(hypr/scripts/opacity.sh) to pick a percentage, then rewrites the FIRST
opacity rule in windowrules.lua. If you kept Brave fully opaque via this
setup script's prompt, that Brave-specific override rule sits AFTER the
blanket one in the file and is untouched by this toggle.

German layout note: kb_layout is set to "de" in config/inputs.lua. Since
Hyprland binds by keysym (the letter, not the physical key position), none
of the letters used above need remapping for QWERTZ -- same reasoning as
before, just against the new bind list.
KEYBINDSEOF
ok "Keybind reference written to $HOME/keybinds.txt"

info "Enabling PipeWire user services..."
systemctl --user enable --now pipewire.service 2>/dev/null || true
systemctl --user enable --now pipewire-pulse.service 2>/dev/null || true
systemctl --user enable --now wireplumber.service 2>/dev/null || true
ok "PipeWire configured."

# ---------------------------------------------------------------------------
# 14. Papirus folder color (from the repo's own install.sh)
# ---------------------------------------------------------------------------
info "Setting Papirus folder color to white..."
papirus-folders -C white 2>/dev/null || warn "papirus-folders failed — run manually: papirus-folders -C white"

cat <<'EOF'

=====================================================================
 Done. A few things that changed structurally vs. the old setup:
=====================================================================

- Noctalia is now the shell: app launcher (SUPER+D), wallpaper picker
  (SUPER+SHIFT+W), clipboard (SUPER+V), notifications (SUPER+A),
  settings (SUPER+Z), and session lock (SUPER+L) all go through it —
  there's no separate Waybar/wlogout/quickshell config anymore.
- No hyprlock.conf ships in this version of the repo (Noctalia handles
  the lock screen itself), so there's no German-layout-indicator fix
  to carry over there.
- Spicetify has Marketplace enabled but NO specific theme applied,
  since the repo dropped its old theme/config-xpui.ini. Pick one from
  the Marketplace (gear icon in Spotify) if you want the old look back.
- All keybinds live in ~/.config/hypr/config/binds.lua now.

KNOWN GAP: the old script synced whatever wallpaper you picked to the
SDDM login background by hooking quickshell's commands.sh (which ran
on every pick). Noctalia's wallpaper picker (SUPER+SHIFT+W) has no
equivalent scriptable hook I've verified yet, so that sync does NOT
carry over here -- the SDDM background stays whatever Sugar Candy was
set up with above. If Noctalia exposes a "wallpaper changed" event or
config file to watch, tell me and I'll wire it back up.

IF THE LOGIN SCREEN AT BOOT (SDDM) DOESN'T WORK
  - Blank/black screen, no greeter at all, or dropped to a blinking
    TTY cursor: almost always a GPU/KMS driver problem, not SDDM or
    Hyprland config. NVIDIA users need
    `nvidia_drm.modeset=1 nvidia_drm.fbdev=1` as kernel parameters
    (edit with `sudo nano /etc/kernel/cmdline` on CachyOS + Limine/
    systemd-boot, or your GRUB config) and `nvidia nvidia_modeset
    nvidia_uvm nvidia_drm` in the MODULES array of
    `/etc/mkinitcpio.conf`, then `sudo mkinitcpio -P`.
  - Greeter shows fine, but it kicks you back to SDDM right after you
    log in ("bounce loop"): check
    `journalctl -b -u sddm --no-pager | tail -80` and
    `journalctl -b --user --no-pager | tail -80` right after it
    happens — this shows exactly which session file was picked and
    why Hyprland/uwsm exited.
  - To see which session SDDM actually launched, check
    `cat /var/lib/sddm/state.conf` (remembers the last session) or
    watch the live log with `journalctl -fu sddm` in another TTY
    (Ctrl+Alt+F3) while you log in on the greeter.

Log out and back into Hyprland (or reboot) for everything to take effect.
=====================================================================
EOF
