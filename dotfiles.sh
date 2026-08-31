#!/usr/bin/env bash
#
# Setup script for https://github.com/43PR/dotfiles on CachyOS / Hyprland
# - Installs required packages (official repos + AUR)
# - Clones the dotfiles repo
# - Backs up your existing ~/.config
# - Copies the dotfiles into place
# - Fixes hardcoded paths from the original author (username "rp34")
# - Sets keyboard layout to German (de) in hyprland.conf and hyprlock.conf
#
# Run as your normal user (NOT root). It will use sudo where needed.

set -euo pipefail

REPO_URL="https://github.com/43PR/dotfiles.git"
CLONE_DIR="$HOME/.local/src/43PR-dotfiles"
BACKUP_DIR="$HOME/.config-backup-$(date +%Y%m%d-%H%M%S)"

info()  { echo -e "\e[1;34m[*]\e[0m $*"; }
warn()  { echo -e "\e[1;33m[!]\e[0m $*"; }
ok()    { echo -e "\e[1;32m[+]\e[0m $*"; }

if [ "$EUID" -eq 0 ]; then
  echo "Please do not run this as root. Run as your normal user." >&2
  exit 1
fi

# ---------------------------------------------------------------------------
# 1. Detect AUR helper (CachyOS ships paru by default)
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
# ---------------------------------------------------------------------------
# Official repos (Arch/CachyOS "extra" — awww is here too, provides swww compat)
OFFICIAL_PKGS=(
  hyprland hyprlock waybar rofi kitty thunar dunst
  network-manager-applet polkit-kde-agent
  wl-clipboard cliphist grim slurp playerctl
  wireplumber pavucontrol btop cava jq
  awww nwg-look nm-connection-editor blueman
  ttf-cascadia-code-nerd xdg-desktop-portal-hyprland
  python pciutils spotify-launcher imagemagick
)

# AUR packages
AUR_PKGS=(
  brave-bin
  quickshell-git
  wlogout
  spicetify-cli
  nvtop
  uwsm
  sddm-theme-sugar-candy-git
  discord
)

info "Installing official repo packages..."
sudo pacman -S --needed --noconfirm "${OFFICIAL_PKGS[@]}"

info "Installing AUR packages (this can take a while)..."
"$AUR_HELPER" -S --needed --noconfirm "${AUR_PKGS[@]}"

# neofetch (used by .config/neofetch/config.conf) is upstream-archived and
# has been dropped from some repo mirrors — install it best-effort so a
# missing package doesn't abort the whole script.
info "Installing neofetch (best-effort, referenced by .config/neofetch)..."
sudo pacman -S --needed --noconfirm neofetch \
  || "$AUR_HELPER" -S --needed --noconfirm neofetch \
  || warn "neofetch not found in any repo — install it manually or swap to fastfetch."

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

# ---------------------------------------------------------------------------
# 4. Backup existing configs that would be overwritten
# ---------------------------------------------------------------------------
mkdir -p "$BACKUP_DIR"
for d in hypr waybar kitty rofi wlogout btop cava neofetch gtk-3.0 nwg-look quickshell spicetify; do
  if [ -e "$HOME/.config/$d" ]; then
    info "Backing up existing ~/.config/$d -> $BACKUP_DIR/$d"
    mv "$HOME/.config/$d" "$BACKUP_DIR/$d"
  fi
done
ok "Backups saved to $BACKUP_DIR"

# ---------------------------------------------------------------------------
# 5. Copy dotfiles into place
# ---------------------------------------------------------------------------
mkdir -p "$HOME/.config"
cp -r "$CLONE_DIR/.config/"* "$HOME/.config/"
mkdir -p "$HOME/Pictures"
cp -r "$CLONE_DIR/Wallpapers" "$HOME/Pictures/Wallpapers"
ok "Dotfiles copied to ~/.config, wallpapers copied to ~/Pictures/Wallpapers"

# NOTE on the SUPER+W wallpaper picker (quickshell hyprquickpaper):
#   ~/.config/quickshell/hyprquickpaper/config.json points wallpaper_path
#   at ~/Pictures/Wallpapers. Every time you press SUPER+W, its cache.sh
#   rescans that folder and auto-generates a thumbnail (via ImageMagick's
#   `convert`, installed above) for any image not cached yet — so adding
#   more backgrounds is just:
#       cp your-image.jpg ~/Pictures/Wallpapers/
#   Only .jpg/.jpeg/.png are picked up (no .webp/.gif/.bmp). No restart or
#   manual cache rebuild needed, just reopen the picker with SUPER+W.

# ---------------------------------------------------------------------------
# 6. Fix hardcoded paths from the original author (username was "rp34")
# ---------------------------------------------------------------------------
info "Fixing hardcoded /home/rp34 paths -> $HOME ..."
grep -rl "rp34" "$HOME/.config" 2>/dev/null | while read -r f; do
  sed -i "s#/home/rp34#$HOME#g" "$f"
done
ok "Hardcoded paths fixed."

# ---------------------------------------------------------------------------
# 6b. Install Spotify via spotify-launcher + apply the spicetify theme
#     The AUR 'spotify' package regularly fails to build because Spotify
#     silently swaps the .deb binary under the same version number, and the
#     AUR maintainer's pinned sha512sum falls out of sync (a long-standing,
#     recurring problem — not something wrong on your end). spotify-launcher
#     (official repo, not AUR) avoids this entirely: it fetches the client
#     straight from Spotify's own update server instead of relying on a
#     pinned checksum, and installs into ~ instead of /opt (no chmod needed).
# ---------------------------------------------------------------------------
SPOTIFY_INSTALL_DIR="$HOME/.local/share/spotify-launcher/install/usr/share/spotify"
SPICETIFY_CONF="$HOME/.config/spicetify/config-xpui.ini"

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
  if [ -f "$SPICETIFY_CONF" ]; then
    info "Pointing spicetify's spotify_path at the spotify-launcher install..."
    sed -i "s#^spotify_path.*#spotify_path           = $SPOTIFY_INSTALL_DIR#" "$SPICETIFY_CONF"
    ok "spotify_path set in $SPICETIFY_CONF"

    info "Applying spicetify theme (backup apply)..."
    # The repo's shipped config-xpui.ini already contains a stale [Backup]
    # entry from the original author, so spicetify thinks a backup exists
    # even on a totally fresh machine (and on every re-run of this script).
    # 'restore' first resets that state cleanly -- harmless no-op if there's
    # genuinely nothing to restore -- so 'backup apply' works every time,
    # first run or the fifth.
    spicetify restore >/dev/null 2>&1 || true
    if spicetify backup apply; then
      ok "spicetify theme + Marketplace applied."
    else
      warn "spicetify backup apply failed — run it manually later: spicetify restore; spicetify backup apply"
    fi
  else
    warn "$SPICETIFY_CONF not found (dotfiles copy step may have skipped it) — skipping theme apply."
  fi
else
  warn "Spotify didn't finish downloading/installing within 60s (slow connection?) — run 'spotify-launcher' manually later, then 'spicetify backup apply'."
fi

# ---------------------------------------------------------------------------
# 7. Set German keyboard layout
# ---------------------------------------------------------------------------
info "Setting German keyboard layout (de) ..."
sed -i 's/kb_layout = us,latam/kb_layout = de/' "$HOME/.config/hypr/hyprland.conf"
sed -i 's/text = \$LAYOUT\[en,ru\]/text = $LAYOUT[de]/' "$HOME/.config/hypr/hyprlock.conf"
ok "Keyboard layout set to 'de' in hyprland.conf and hyprlock.conf."

# ---------------------------------------------------------------------------
# 7b. Run neofetch on every new terminal (the repo ships a neofetch config
#     but never actually wires it into shell startup)
# ---------------------------------------------------------------------------
info "Adding neofetch to shell startup..."
SHELL_NAME="$(basename "${SHELL:-bash}")"
case "$SHELL_NAME" in
  bash) RC_FILE="$HOME/.bashrc" ;;
  zsh)  RC_FILE="$HOME/.zshrc" ;;
  fish) RC_FILE="$HOME/.config/fish/config.fish"; mkdir -p "$HOME/.config/fish" ;;
  *)    RC_FILE="" ;;
esac

if [ -n "$RC_FILE" ]; then
  touch "$RC_FILE"
  if ! grep -qxF 'neofetch' "$RC_FILE"; then
    {
      echo ""
      echo "# Show system info on new terminal"
      echo "neofetch"
    } >> "$RC_FILE"
    ok "neofetch added to $RC_FILE"
  else
    ok "neofetch already present in $RC_FILE, skipping."
  fi
else
  warn "Unrecognized shell '$SHELL_NAME' — add 'neofetch' to its startup file manually."
fi

# CachyOS ships its own fish greeting (cachyos-fish-config) that runs
# `fastfetch` on every new fish shell. Its config.fish does:
#   source /usr/share/cachyos-fish-config/cachyos-config.fish
# which defines fish_greeting (-> fastfetch). Overriding fish_greeting via
# the autoload functions/ directory does NOT reliably win here, because the
# explicit `source` call above runs at config.fish load time and redefines
# fish_greeting *after* autoload already ran. The only reliable fix is to
# redefine fish_greeting again, later in the same config.fish, after that
# source line — so it's the final definition in effect.
if [ "$SHELL_NAME" = "fish" ] && command -v fish >/dev/null 2>&1; then
  info "Disabling CachyOS's default fastfetch greeting so it doesn't duplicate neofetch..."
  if grep -q '^function fish_greeting$' "$RC_FILE" 2>/dev/null; then
    ok "fish_greeting already overridden in $RC_FILE, skipping."
  else
    {
      echo ""
      echo "# overwrite greeting (disable CachyOS default fastfetch, we use neofetch instead)"
      echo "function fish_greeting"
      echo "end"
    } >> "$RC_FILE"
    ok "fish_greeting overridden at the end of $RC_FILE — only neofetch will show on new terminals."
  fi
fi

# ---------------------------------------------------------------------------
# 7b2. Optional: keep or disable Brave's rice transparency
#      rules.conf sets 60% opacity for kitty/thunar/brave-browser/discord/
#      etc. Some people like the see-through look, others find it makes
#      Brave (or other apps) hard to read. Ask, default to keeping it if
#      the script is run non-interactively (e.g. curl | bash) or nothing is
#      typed within 30s.
# ---------------------------------------------------------------------------
RULES_CONF="$HOME/.config/hypr/rules.conf"
if [ -f "$RULES_CONF" ] && grep -q 'brave-browser' "$RULES_CONF"; then
  BRAVE_OPACITY_ANSWER="y"
  if [ -t 0 ]; then
    read -rp "Keep Brave's window transparency from the rice? [Y/n] " -t 30 BRAVE_OPACITY_ANSWER || BRAVE_OPACITY_ANSWER="y"
  fi
  case "$BRAVE_OPACITY_ANSWER" in
    [nN]*)
      sed -i 's/\^(kitty|xed|thunar|brave-browser|discord|codium|GeForceNOW|obsidian|Spotify|com.github.johnfactotum.Foliate)\$/^(kitty|xed|thunar|discord|codium|GeForceNOW|obsidian|Spotify|com.github.johnfactotum.Foliate)$/' "$RULES_CONF"
      ok "Removed brave-browser from the opacity rule — Brave renders fully opaque now."
      ;;
    *)
      ok "Keeping Brave's transparency (default rice look)."
      ;;
  esac
fi

# ---------------------------------------------------------------------------
# 7c. Write a plain-text keybind reference to ~/keybinds.txt
# ---------------------------------------------------------------------------
info "Writing keybind reference to $HOME/keybinds.txt..."
cat > "$HOME/keybinds.txt" <<'KEYBINDSEOF'
Here's the complete keybind list from ~/.config/hypr/keybinds.conf (mod = SUPER):

Apps / launchers
Bind	Action
SUPER + T	open terminal (kitty)
SUPER + D	open app launcher (rofi -show drun)
SUPER + E	open file manager (thunar)
SUPER + B	open browser (brave)
SUPER + W	open wallpaper picker (quickshell hyprquickpaper)

Window management
Bind	Action
SUPER + Q	close active window
SUPER + F	toggle fullscreen
SUPER + Space	toggle floating + resize to 70%×70% + center
SUPER + H / J / K / L	move focus left / down / up / right
SUPER + SHIFT + H / J / K / L	move window left / down / up / right
SUPER + CTRL + H / J / K / L	resize window (repeatable, ±40px)
Mouse: SUPER + left-click drag	move window
Mouse: SUPER + right-click drag	resize window

Workspaces
Bind	Action
SUPER + 1–9, 0	switch to workspace 1–10
SUPER + SHIFT + 1–9, 0	move active window to workspace 1–10

System / session
Bind	Action
SUPER + Tab	lock screen (hyprlock)
SUPER + Escape	open logout menu (wlogout)
SUPER + SHIFT + E	exit Hyprland session
SUPER + SHIFT + W	toggle waybar on/off
SUPER + Z	cycle keyboard layout (hyprctl switchxkblayout current next)

Screenshots
Bind	Action
SUPER + Delete	fullscreen screenshot → ~/Pictures/<timestamp>.png
Delete (no mod)	region screenshot (grim + slurp) → ~/Pictures/<timestamp>.png

Clipboard
Bind	Action
SUPER + V	clipboard history picker (cliphist + rofi)

Media keys (no mod, hardware keys)
Bind	Action
XF86AudioRaiseVolume / LowerVolume	volume ±5%
XF86AudioMute	toggle mute
XF86AudioPlay / Next / Prev	playerctl play-pause / next / previous

One note for your German layout: since setup-43pr-dotfiles.sh set kb_layout = de, and Hyprland binds by keysym (the letter, not the physical key position), T, D, E, B, H, J, K, L, Q, F, W, Z, V all sit on the same physical keys as on a US layout — QWERTZ only really differs from QWERTY on Y/Z and the punctuation/umlaut keys, none of which are bound here, so nothing needs remapping.
KEYBINDSEOF
ok "Keybind reference written to $HOME/keybinds.txt"

# ---------------------------------------------------------------------------
# 8. Fix monitor config — replace the author's hardcoded eDP-1/HDMI-A-1 setup
#    with a safe auto-detect line so nobody boots to a black screen.
# ---------------------------------------------------------------------------
info "Rewriting hardcoded monitor lines to a safe auto-detect default..."
HYPR_CONF="$HOME/.config/hypr/hyprland.conf"
python3 - "$HYPR_CONF" <<'PYEOF'
import re, sys
path = sys.argv[1]
with open(path) as f:
    content = f.read()

pattern = re.compile(
    r"^monitor = eDP-1,disable\n^monitor = HDMI-A-1,preferred,auto,1\n",
    re.MULTILINE,
)
replacement = "monitor = ,preferred,auto,1\n"
new_content, n = pattern.subn(replacement, content)
if n == 0:
    print("WARN: expected monitor lines not found, leaving hyprland.conf untouched")
else:
    with open(path, "w") as f:
        f.write(new_content)
    print(f"Replaced {n} block(s) with a safe auto-detect monitor line.")
PYEOF
ok "Monitors now auto-configure via 'monitor = ,preferred,auto,1'. Run 'hyprctl monitors' later if you want per-monitor tuning (resolution, position, scale)."

# ---------------------------------------------------------------------------
# 8b. Fix waybar not reserving exclusive screen space (exclusive: false)
#     The repo ships "exclusive": false, so Hyprland never reserves the top
#     30px for waybar — windows render fully underneath it edge-to-edge.
#     Waybar still intercepts clicks across its full configured area even
#     where its background is transparent, so anything a window renders in
#     that strip (browser tab close buttons, address bar, etc.) becomes
#     unclickable except for a tiny sliver poking out below it.
# ---------------------------------------------------------------------------
info "Fixing waybar's exclusive zone so windows don't render underneath it..."
if grep -q '"exclusive": true,' "$HOME/.config/waybar/config.jsonc" 2>/dev/null; then
  ok "exclusive already set to true, skipping."
else
  sed -i 's/"exclusive": false,/"exclusive": true,/' "$HOME/.config/waybar/config.jsonc"
  ok "exclusive set to true — windows will render below waybar instead of underneath it."
fi

# ---------------------------------------------------------------------------
# 9. Fix waybar GPU/CPU-temperature widgets for the actual hardware present
#    (uses a small brace-aware JSON-block remover so it doesn't break on the
#    "{usage}%"-style format strings that a naive regex/sed would trip over)
# ---------------------------------------------------------------------------
WAYBAR_CONF="$HOME/.config/waybar/config.jsonc"
WAYBAR_FIXER="$CLONE_DIR/.waybar-fix-helper.py"

cat > "$WAYBAR_FIXER" <<'PYEOF'
import sys, re

def remove_json_key_block(content, key):
    """Remove a '"key": { ... },' block, correctly handling braces that
    appear inside quoted string values (e.g. "format": "{usage}%")."""
    marker = f'"{key}":'
    idx = content.find(marker)
    if idx == -1:
        return content, False
    brace_start = content.find('{', idx)
    if brace_start == -1:
        return content, False
    i = brace_start
    depth = 0
    in_string = False
    escape = False
    while i < len(content):
        c = content[i]
        if in_string:
            if escape:
                escape = False
            elif c == '\\':
                escape = True
            elif c == '"':
                in_string = False
        else:
            if c == '"':
                in_string = True
            elif c == '{':
                depth += 1
            elif c == '}':
                depth -= 1
                if depth == 0:
                    break
        i += 1
    block_end = i + 1
    j = block_end
    while j < len(content) and content[j] in ' \t':
        j += 1
    if j < len(content) and content[j] == ',':
        j += 1
    line_start = content.rfind('\n', 0, idx) + 1
    return content[:line_start] + content[j:].lstrip('\n'), True

def remove_from_module_lists(content, module_name):
    pattern = re.compile(r'("modules-(?:left|center|right)"\s*:\s*\[)([^\]]*)(\])')
    def repl(m):
        items = [it.strip() for it in m.group(2).split(',')]
        items = [it for it in items if it and it.strip('"') != module_name]
        return m.group(1) + ", ".join(items) + m.group(3)
    return pattern.sub(repl, content)

def set_hwmon_path(content, new_path):
    return re.sub(
        r'("hwmon-path"\s*:\s*)"[^"]*"',
        lambda m: m.group(1) + f'"{new_path}"',
        content,
    )

if __name__ == "__main__":
    path, action = sys.argv[1], sys.argv[2]
    with open(path) as f:
        content = f.read()
    if action == "set-hwmon":
        content = set_hwmon_path(content, sys.argv[3])
    elif action == "remove-widget":
        key = sys.argv[3]
        content = remove_from_module_lists(content, key)
        content, _ = remove_json_key_block(content, key)
    with open(path, "w") as f:
        f.write(content)
PYEOF

info "Detecting CPU temperature sensor (hwmon)..."
CPU_HWMON_PATH=""
for hw in /sys/class/hwmon/hwmon*; do
  [ -e "$hw/name" ] || continue
  name="$(cat "$hw/name" 2>/dev/null || true)"
  case "$name" in
    k10temp|coretemp|zenpower|cpu_thermal)
      if [ -e "$hw/temp1_input" ]; then
        CPU_HWMON_PATH="$hw/temp1_input"
        break
      fi
      ;;
  esac
done

if [ -n "$CPU_HWMON_PATH" ]; then
  python3 "$WAYBAR_FIXER" "$WAYBAR_CONF" set-hwmon "$CPU_HWMON_PATH"
  ok "CPU temperature hwmon path set to: $CPU_HWMON_PATH"
else
  warn "No k10temp/coretemp/zenpower sensor found — removing the 'temperature' widget instead of pointing it at a wrong path."
  python3 "$WAYBAR_FIXER" "$WAYBAR_CONF" remove-widget temperature
fi

info "Detecting GPU vendor for the waybar GPU widget..."
GPU_VENDOR=""
if command -v lspci >/dev/null 2>&1; then
  if lspci | grep -qi nvidia; then
    GPU_VENDOR="nvidia"
  elif lspci | grep -Eqi 'amd/ati|advanced micro devices.*vga|advanced micro devices.*display'; then
    GPU_VENDOR="amd"
  elif lspci | grep -qi 'intel.*graphics\|intel.*vga'; then
    GPU_VENDOR="intel"
  fi
fi

if [ -n "$GPU_VENDOR" ] && command -v nvtop >/dev/null 2>&1; then
  ok "GPU vendor detected: $GPU_VENDOR. nvtop supports NVIDIA/AMD/Intel, leaving the 'custom/gpu' nvtop widget as-is."
else
  warn "No supported GPU found (or nvtop missing) — removing the 'custom/gpu' widget instead of leaving a broken one."
  python3 "$WAYBAR_FIXER" "$WAYBAR_CONF" remove-widget "custom/gpu"
fi

rm -f "$WAYBAR_FIXER"

# ---------------------------------------------------------------------------
# 10. Fix hyprlock so it actually locks/unlocks
#     Two well-documented, common root causes on Arch/CachyOS:
#     a) The distro's /etc/pam.d/hyprlock is sometimes missing the
#        account/session stack. This makes pam_end() crash right after you
#        type your password (or on start), so the lockscreen just "doesn't
#        work" — see https://github.com/hyprwm/hyprlock/issues/953
#     b) The keybind execs `hyprlock` directly with no running-instance
#        guard. A double press (SUPER+Tab twice) spawns a second instance
#        that fights the first one, which looks broken/frozen.
# ---------------------------------------------------------------------------
info "Writing a complete PAM stack for hyprlock (auth+account+session)..."
sudo tee /etc/pam.d/hyprlock >/dev/null <<'PAMEOF'
#%PAM-1.0
auth      include   system-login
account   include   system-login
session   optional  pam_keyinit.so force revoke
session   include   system-login
PAMEOF
ok "Wrote /etc/pam.d/hyprlock with the full auth/account/session stack."

info "Making the lock keybind resistant to double-instance races..."
sed -i 's#bind = SUPER, Tab, exec, hyprlock#bind = SUPER, Tab, exec, pidof hyprlock || hyprlock#' \
  "$HOME/.config/hypr/keybinds.conf"
ok "SUPER+Tab now uses 'pidof hyprlock || hyprlock' instead of a bare exec."

# ---------------------------------------------------------------------------
# 11. Login: make sure Hyprland can actually be started
#     The official Arch/CachyOS 'hyprland' package already ships BOTH
#     /usr/share/wayland-sessions/hyprland.desktop and hyprland-uwsm.desktop
#     — no need to hand-write a session file (an earlier version of this
#     script did, with a broken self-referencing Exec= line; this section
#     now also repairs that if it's still on disk).
# ---------------------------------------------------------------------------
BAD_SESSION_FILE="/usr/share/wayland-sessions/hyprland-uwsm.desktop"
if [ -e "$BAD_SESSION_FILE" ] && grep -q "Exec=uwsm start hyprland-uwsm.desktop" "$BAD_SESSION_FILE" 2>/dev/null; then
  warn "Found a broken, self-referencing hyprland-uwsm.desktop (from an earlier run) — restoring the correct one shipped by the 'hyprland' package."
  sudo rm -f "$BAD_SESSION_FILE"
  # Reinstall (without --needed, so it's forced even if already at the
  # latest version) to restore every file the package owns, including the
  # correct hyprland.desktop / hyprland-uwsm.desktop pair.
  sudo pacman -S --noconfirm hyprland
  ok "Restored the package-provided session files."
fi

info "Checking for an existing enabled display manager..."
DM_ENABLED=""
for dm in sddm gdm lightdm greetd lxdm; do
  if systemctl is-enabled "$dm.service" >/dev/null 2>&1; then
    DM_ENABLED="$dm"
    break
  fi
done

if [ -n "$DM_ENABLED" ]; then
  ok "Display manager '$DM_ENABLED' is already enabled — nothing to do."
else
  info "No display manager enabled. Installing and enabling SDDM..."
  sudo pacman -S --needed --noconfirm sddm
  sudo systemctl enable sddm.service
  ok "SDDM installed and enabled. Pick 'Hyprland' or 'Hyprland (uwsm-managed)' at the login screen after reboot — both session files come from the hyprland package itself."
fi

# ---------------------------------------------------------------------------
# 11b. Theme the SDDM login screen
#      43PR/dotfiles ships NO sddm theme at all — that's why the login
#      screen stays on SDDM's plain default look no matter what else is
#      configured. We install "Sugar Candy" (AUR) and point it at one of
#      the repo's own wallpapers with a blur, echoing hyprlock's look
#      (background: screenshot, blur_passes = 2), and use a monochrome
#      white/grey palette to match the rest of this rice (no accent color
#      anywhere else in the dotfiles).
# ---------------------------------------------------------------------------
if command -v sddm >/dev/null 2>&1; then
  info "Installing the Sugar Candy SDDM theme..."
  "$AUR_HELPER" -S --needed --noconfirm sddm-theme-sugar-candy-git

  SDDM_THEME_DIR="/usr/share/sddm/themes/Sugar-Candy"
  SDDM_BG_SOURCE="$HOME/Pictures/Wallpapers/w2.jpg"

  if [ -f "$SDDM_THEME_DIR/theme.conf" ] && [ -f "$SDDM_BG_SOURCE" ]; then
    info "Copying a rice wallpaper into the theme and matching its colors to the rest of the setup..."
    sudo mkdir -p "$SDDM_THEME_DIR/Backgrounds"
    sudo cp "$SDDM_BG_SOURCE" "$SDDM_THEME_DIR/Backgrounds/rice-background.jpg"
    # '|' as sed delimiter throughout, since the hex colors contain '#'
    sudo sed -i 's|^Background=.*|Background="Backgrounds/rice-background.jpg"|'  "$SDDM_THEME_DIR/theme.conf"
    sudo sed -i 's|^DimBackgroundImage=.*|DimBackgroundImage="0.25"|'              "$SDDM_THEME_DIR/theme.conf"
    sudo sed -i 's|^PartialBlur=.*|PartialBlur="true"|'                           "$SDDM_THEME_DIR/theme.conf"
    sudo sed -i 's|^BlurRadius=.*|BlurRadius="60"|'                               "$SDDM_THEME_DIR/theme.conf"
    sudo sed -i 's|^MainColor=.*|MainColor="white"|'                              "$SDDM_THEME_DIR/theme.conf"
    sudo sed -i 's|^AccentColor=.*|AccentColor="#9b9b9b"|'                        "$SDDM_THEME_DIR/theme.conf"
    sudo sed -i 's|^BackgroundColor=.*|BackgroundColor="#000000"|'                "$SDDM_THEME_DIR/theme.conf"
    ok "Sugar Candy configured with a rice wallpaper, blur, and monochrome colors."
  else
    warn "Sugar Candy's theme.conf or the wallpaper wasn't found — theme is installed but left on its defaults."
  fi

  info "Setting Sugar Candy as the active SDDM theme..."
  sudo mkdir -p /etc/sddm.conf.d
  sudo tee /etc/sddm.conf.d/theme.conf >/dev/null <<'SDDMEOF'
[Theme]
Current=Sugar-Candy
SDDMEOF
  ok "SDDM will use Sugar-Candy on the next login screen. Reboot to see it (or test live without logging out: sddm-greeter --test-mode --theme $SDDM_THEME_DIR)."

  # -------------------------------------------------------------------------
  # 11c. Sync the SUPER+W wallpaper picker to the SDDM login background
  #      Whatever image you pick in quickshell's hyprquickpaper should also
  #      become the SDDM background — hook its commands.sh (which runs
  #      `awww img "$1" ...` on selection) to also copy that same image into
  #      the theme. Copying into /usr/share needs root, so this installs a
  #      tiny root-owned helper plus a NOPASSWD sudo rule scoped to exactly
  #      that one script (not blanket sudo access).
  # -------------------------------------------------------------------------
  info "Wiring the SUPER+W wallpaper picker to also update the SDDM background..."
  sudo tee /usr/local/bin/sync-sddm-wallpaper >/dev/null <<'SCRIPT'
#!/usr/bin/env bash
set -euo pipefail
SRC="$1"
DEST_DIR="/usr/share/sddm/themes/Sugar-Candy/Backgrounds"
mkdir -p "$DEST_DIR"
cp -f "$SRC" "$DEST_DIR/rice-background.jpg"
SCRIPT
  sudo chmod 755 /usr/local/bin/sync-sddm-wallpaper

  echo "$USER ALL=(ALL) NOPASSWD: /usr/local/bin/sync-sddm-wallpaper" \
    | sudo tee /etc/sudoers.d/sddm-wallpaper-sync >/dev/null
  sudo chmod 440 /etc/sudoers.d/sddm-wallpaper-sync
  if sudo visudo -cf /etc/sudoers.d/sddm-wallpaper-sync; then
    ok "sudoers rule installed and validated (scoped to sync-sddm-wallpaper only)."
  else
    warn "Sudoers file failed validation — removing it to avoid breaking sudo."
    sudo rm -f /etc/sudoers.d/sddm-wallpaper-sync
  fi

  CMDS="$HOME/.config/quickshell/hyprquickpaper/commands.sh"
  if [ -f "$CMDS" ]; then
    if ! grep -qF 'sync-sddm-wallpaper' "$CMDS"; then
      {
        echo ""
        echo "# Also sync the picked wallpaper to the SDDM login background"
        echo 'sudo -n /usr/local/bin/sync-sddm-wallpaper "$1" 2>/dev/null || true'
      } >> "$CMDS"
      ok "Hook added to $CMDS — SUPER+W picks now also update the login screen."
    else
      ok "Hook already present in $CMDS, skipping."
    fi
  else
    warn "$CMDS not found — wallpaper picker sync skipped."
  fi
else
  warn "SDDM isn't installed (different display manager?) — Sugar Candy is SDDM-specific, skipping login screen theming."
fi

# ---------------------------------------------------------------------------
# 11d. Fix Discord's global keybinds (mute/deafen/push-to-talk not firing
#      while another window is focused). Discord's native Ozone-Wayland mode
#      can't hook system-wide hotkeys the way X11 apps can via XGrabKey, so
#      we force it onto XWayland by patching a user-local override of its
#      .desktop launcher (survives package updates, takes priority over the
#      system one). Inserts the flag right after the binary path rather than
#      trying to match a trailing %U/%u placeholder, since Discord's actual
#      .desktop uses lowercase %u with a "--url --" prefix before it.
# ---------------------------------------------------------------------------
info "Patching Discord's .desktop launcher to force XWayland (fixes global mute/deafen keybinds)..."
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
  warn "No Discord .desktop file found — skipping the XWayland keybind fix (install Discord first, then re-run this script)."
fi

# ---------------------------------------------------------------------------
# 12. Remaining notes that genuinely require a manual, one-time action
# ---------------------------------------------------------------------------
cat <<'EOF'

=====================================================================
 Everything above was fixed automatically. A few small things left:
=====================================================================

1) FONTS / ICONS
   The rice expects a Nerd Font ("CaskaydiaCove Nerd Font"). It was
   installed above (ttf-cascadia-code-nerd); if icons/glyphs still
   look broken, also install ttf-nerd-fonts-symbols.

2) SPICETIFY
   Spotify (via spotify-launcher) and the spicetify theme/Marketplace
   were installed and applied automatically above. If that step timed
   out (slow connection) or you ever need to reapply after a Spotify
   update, just run: spotify-launcher   then   spicetify restore; spicetify backup apply

3) IF HYPRLOCK STILL DOESN'T LOCK/UNLOCK (SUPER+Tab, manual lock)
   The PAM stack and keybind race were fixed automatically, but if it
   still misbehaves, get the real error instead of guessing:
     - From inside Hyprland, open kitty and run `hyprlock` directly —
       any PAM/render/config error prints straight to that terminal.
     - `journalctl -b --no-pager | grep -i hyprlock` shows crashes.
     - 3 failed unlock attempts trigger pam_faillock's 10-minute lockout
       by design — check `faillock --user $USER` if typing the correct
       password does nothing; reset with `faillock --user $USER --reset`.

4) IF THE LOGIN SCREEN AT BOOT (SDDM) DOESN'T WORK
   This script no longer hand-writes a session file — it uses (and, if
   needed, repairs) the hyprland.desktop / hyprland-uwsm.desktop files
   that the 'hyprland' package itself ships. If SDDM still fails:
     - Blank/black screen, no greeter at all, or dropped to a blinking
       TTY cursor: almost always a GPU/KMS driver problem, not SDDM or
       Hyprland config. NVIDIA users need
       `nvidia_drm.modeset=1 nvidia_drm.fbdev=1` as kernel parameters
       (edit with `sudo nano /etc/kernel/cmdline` on CachyOS + Limine/
       systemd-boot, or your GRUB config) and `nvidia nvidia_modeset
       nvidia_uvm nvidia_drm` in the MODULES array of
       `/etc/mkinitcpio.conf`, then `sudo mkinitcpio -P`.
     - Greeter shows fine, but it kicks you back to SDDM right after
       you log in ("bounce loop"): check
       `journalctl -b -u sddm --no-pager | tail -80` and
       `journalctl -b --user --no-pager | tail -80` right after it
       happens — this shows exactly which session file was picked and
       why Hyprland/uwsm exited.
     - To see which session SDDM actually launched, check
       `cat /var/lib/sddm/state.conf` (remembers the last session) or
       watch the live log with `journalctl -fu sddm` in another TTY
       (Ctrl+Alt+F3) while you log in on the greeter.

=====================================================================
EOF

ok "Done. Backups of anything overwritten are in: $BACKUP_DIR"
echo "Reboot now — you should land on SDDM (or your existing DM) with a working 'Hyprland' session, German keyboard layout, auto-detected monitors, and a waybar matched to your actual hardware."
