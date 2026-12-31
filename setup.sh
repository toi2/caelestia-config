#!/usr/bin/env bash
# Installs Nyxelia with Hyprland and the Caelestia dotfiles on CachyOS (or Arch Linux).
#
#   curl -fsSL https://raw.githubusercontent.com/toi2/caelestia-config/main/setup.sh | bash
#
# It asks for the sudo password once, then runs on its own. Running it again is safe: finished steps are skipped.
# Use --help for the options.

set -Eeuo pipefail

config_repo=https://github.com/toi2/caelestia-config.git
cli_repo=https://github.com/toi2/nyxelia-cli.git
shell_repo=https://github.com/toi2/nyxelia-shell.git

config_dir=${XDG_CONFIG_HOME:-$HOME/.config}
state_dir=${XDG_STATE_HOME:-$HOME/.local/state}
work_dir=${XDG_CACHE_HOME:-$HOME/.cache}/nyxelia-setup
backup_dir=$HOME/nyxelia-backup-$(date +%Y%m%d-%H%M%S)
log_file=$work_dir/setup.log

personal=false
name_only=false
warnings=()

step() { printf '\n\033[1;35m==>\033[0m \033[1m%s\033[0m\n' "$*"; }
info() { printf '    %s\n' "$*"; }
warn() {
    printf '\033[1;33m    Warning:\033[0m %s\n' "$*"
    warnings+=("$*")
}
die() {
    printf '\n\033[1;31mError:\033[0m %s\n' "$*" >&2
    exit 1
}

usage() {
    cat <<'USAGE'
Installs Nyxelia with Hyprland and the Caelestia dotfiles on CachyOS (or Arch Linux).

usage: setup.sh [--personal] [--name-only]

  --personal   also use toi2's own settings (monitors, keybinds, apps) instead of the defaults
  --name-only  only change the system name from CachyOS to Arch Linux, don't install anything
  -h, --help   show this help
USAGE
}

installed() { pacman -Qq "$1" 2>/dev/null | grep -qxF "$1"; }

# Always from the AUR: CachyOS's noctalia-qs also calls itself quickshell-git and would be installed instead
aur() {
    local pkg missing=()
    for pkg in "$@"; do installed "$pkg" || missing+=("aur/$pkg"); done
    ((${#missing[@]} == 0)) || paru -S --noconfirm --skipreview --asdeps "${missing[@]}" </dev/null
}

# Moves or copies something into the backup folder, keeping its path below $HOME
back_up() {
    local how=$1 path=$2 target
    [[ -e $path ]] || return 0
    target=$backup_dir/${path#"$HOME"/}
    mkdir -p "$(dirname "$target")"
    if [[ $how = move ]]; then mv "$path" "$target"; else cp -a "$path" "$target"; fi
    info "Backed up ${path/#"$HOME"/\~}"
}

check_system() {
    [[ $EUID -ne 0 ]] || die "Run this as your normal user, not as root or with sudo."
    command -v pacman >/dev/null || die "This only works on CachyOS and Arch Linux."
    command -v sudo >/dev/null || die "sudo is needed. Install it and allow your user to use it."
    [[ $(uname -m) = x86_64 ]] || die "Only x86_64 is supported."
    curl -fsI --max-time 20 https://github.com >/dev/null || die "Can't reach github.com. Check your internet connection."

    local free
    free=$(df --output=avail -BG "$HOME" | tail -1 | tr -dc 0-9)
    ((free >= 10)) || die "At least 10 GB of free space is needed, but there is only $free GB."
}

# Asks for the password once and keeps sudo usable while packages are being built
start_sudo() {
    step "Your password is needed to install packages"
    sudo -v || die "Couldn't get sudo rights."
    (while sleep 50 && kill -0 $$ 2>/dev/null; do sudo -n true 2>/dev/null || exit; done) &
    sudo_pid=$!
}

update_system() {
    step "Updating the system"
    sudo pacman -Syu --needed --noconfirm base-devel git curl

    command -v paru >/dev/null && return
    step "Installing paru"
    if pacman -Si paru >/dev/null 2>&1; then # CachyOS has it in its repos
        sudo pacman -S --needed --noconfirm paru
    else
        build https://aur.archlinux.org/paru.git paru .
    fi
}

# build <git url> <name> <folder of the PKGBUILD>
build() {
    rm -rf "${work_dir:?}/$2"
    git clone --depth 1 "$1" "$work_dir/$2"
    cd "$work_dir/$2/$3"

    # Not "makepkg -si", because that asks for the password again every time
    local deps files
    mapfile -t deps < <(makepkg --printsrcinfo | sed -nE 's/^[[:space:]]*(make)?depends = //p')
    mapfile -t deps < <(pacman -T "${deps[@]}" || true)
    ((${#deps[@]} == 0)) || sudo pacman -S --needed --noconfirm --asdeps "${deps[@]}"
    makepkg -f --noconfirm </dev/null
    mapfile -t files < <(makepkg --packagelist | grep -v -- '-debug-')
    sudo pacman -U --needed --noconfirm "${files[@]}"

    cd "$HOME"
    rm -rf "${work_dir:?}/$2"
}

# pacman answers "no" to conflicts when nobody is there to ask, so these have to go first
remove_conflicts() {
    step "Removing packages that Nyxelia replaces"
    local pkg
    # Only Noctalia's own packages depend on its Quickshell fork
    for pkg in noctalia-qs noctalia-qs-git; do
        if installed "$pkg"; then sudo pacman -Rc --noconfirm "$pkg"; fi
    done
    # The replacements provide these again
    for pkg in quickshell caelestia-shell caelestia-shell-git caelestia-cli caelestia-cli-git \
        midnight-shell midnight-shell-git midnight-cli midnight-cli-git midnight-cli-fix-git \
        dim-caelestia-shell-git dim-caelestia-cli-git polkit-gnome; do
        if installed "$pkg"; then sudo pacman -Rdd --noconfirm "$pkg"; fi
    done

    # Swap jack2 and PulseAudio for their PipeWire versions (--ask 4 answers "yes" to replacing them)
    sudo pacman -S --needed --noconfirm --ask 4 pipewire-jack pipewire-pulse
}

install_nyxelia() {
    step "Installing the dependencies from the AUR (this can take a while)"
    aur caelestia-lib quickshell-git libcava qt6-m3shapes-git ttf-rubik-vf

    if installed nyxelia-cli; then
        info "nyxelia-cli is already installed"
    else
        step "Building the Nyxelia CLI"
        build "$cli_repo" nyxelia-cli packaging
    fi
    if installed nyxelia-shell; then
        info "nyxelia-shell is already installed"
    else
        step "Building the Nyxelia shell"
        build "$shell_repo" nyxelia-shell packaging
    fi
}

personal_config() {
    step "Installing toi2's settings"
    if [[ $(git -C "$config_dir/caelestia" remote get-url origin 2>/dev/null) = *toi2/caelestia-config* ]]; then
        info "Already there"
        return
    fi
    back_up move "$config_dir/caelestia"
    git clone "$config_repo" "$config_dir/caelestia"

    # The programs these settings start or open with a shortcut
    sudo pacman -S --needed --noconfirm kitty pavucontrol swaybg hyprshot kdeconnect ||
        warn "Couldn't install kitty, pavucontrol, swaybg, hyprshot and kdeconnect."
    paru -S --needed --noconfirm --skipreview brave-bin </dev/null || warn "Couldn't install Brave."
    warn "toi2's settings also expect Spotify, Equibop, Heroic, Notion Calendar and their login screen theme."
}

# The dotfiles always use the US layout, so carry over the one chosen in the CachyOS installer
keyboard_layout() {
    local file=$config_dir/caelestia/hypr-user.lua conf=/etc/X11/xorg.conf.d/00-keyboard.conf layout variant options
    [[ ! -s $file && -r $conf ]] || return 0
    xkb() { sed -nE "s/^[[:space:]]*Option[[:space:]]+\"$1\"[[:space:]]+\"([A-Za-z0-9_,:-]*)\".*/\1/p" "$conf" | head -1; }
    layout=$(xkb XkbLayout)
    variant=$(xkb XkbVariant)
    options=$(xkb XkbOptions)
    [[ -n $layout && $layout$variant$options != us ]] || return 0

    info "Keyboard layout: $layout${variant:+ ($variant)}"
    mkdir -p "$(dirname "$file")"
    cat >"$file" <<LUA
-- Your own Hyprland settings go here

hl.config({
    input = {
        kb_layout = "$layout",
        kb_variant = "$variant",
        kb_options = "$options",
    },
})
LUA
}

install_dotfiles() {
    step "Installing Hyprland and the dotfiles"
    # The file also exists after a failed install, but without a revision
    if grep -qsE '"applied_?[rR]ev": *"[^"]+"' "$state_dir/caelestia/dots-state.json"; then
        info "Already installed. Use 'nyxelia update' to update them."
        return
    fi

    back_up move "$config_dir/hypr"
    local name
    for name in fish foot fastfetch btop micro Thunar starship.toml; do
        back_up copy "$config_dir/$name"
    done
    $personal || keyboard_layout

    # Start with the Nyx wallpaper and its colours, otherwise the dotfiles pick Caelestia's
    if [[ ! -f $state_dir/caelestia/scheme.json ]]; then
        nyxelia wallpaper set /etc/xdg/quickshell/caelestia/assets/wallpaper.webp &&
            nyxelia scheme set -n dynamic || warn "Couldn't set the default wallpaper."
    fi

    nyxelia install --noconfirm --no-upgrade --no-backup </dev/null
    # The installer sets its own default apps
    if $personal; then git -C "$config_dir/caelestia" checkout -q -- config.json; fi
}

# Only the name changes. The CachyOS kernel, repos, pacman and packages stay.
arch_name() {
    step "Changing the system name to Arch Linux"
    local script=/usr/local/lib/nyxelia/arch-name hook=/etc/pacman.d/hooks/zz-nyxelia-arch-name.hook
    sudo install -d "$(dirname "$script")" "$(dirname "$hook")"

    sudo tee "$script" >/dev/null <<'SCRIPT'
#!/usr/bin/env bash
# Makes CachyOS call itself Arch Linux. Installed by the Nyxelia setup script.
# To undo: delete this file and /etc/pacman.d/hooks/zz-nyxelia-arch-name.hook, then run
# /usr/share/libalpm/scripts/cachyos-branding
set -eu

# Replaces the file in one go, and also when it is a link to /usr/lib
write() {
    cat >"$1.new"
    chmod 644 "$1.new"
    mv -f "$1.new" "$1"
}

write /etc/os-release <<'EOF'
NAME="Arch Linux"
PRETTY_NAME="Arch Linux"
ID=arch
BUILD_ID=rolling
ANSI_COLOR="38;2;23;147;209"
HOME_URL="https://archlinux.org/"
DOCUMENTATION_URL="https://wiki.archlinux.org/"
SUPPORT_URL="https://bbs.archlinux.org/"
BUG_REPORT_URL="https://gitlab.archlinux.org/groups/archlinux/-/issues"
PRIVACY_POLICY_URL="https://terms.archlinux.org/docs/privacy-policy/"
LOGO=archlinux-logo
EOF

# Only if the lsb-release package is there, because pacman refuses to install over a file it doesn't know
if [ -f /etc/lsb-release ]; then
    write /etc/lsb-release <<'EOF'
DISTRIB_ID="Arch"
DISTRIB_RELEASE="rolling"
DISTRIB_DESCRIPTION="Arch Linux"
EOF
fi

for file in /etc/issue /usr/share/factory/etc/issue; do
    if [ -f "$file" ]; then sed -i 's/CachyOS Linux/Arch Linux/g; s/CachyOS/Arch Linux/g' "$file"; fi
done

# The name in the GRUB menu, used the next time the menu is generated
if [ -f /etc/default/grub ]; then
    sed -i -E "s/^GRUB_DISTRIBUTOR=.*/GRUB_DISTRIBUTOR=\"Arch\"/" /etc/default/grub
fi
SCRIPT
    sudo chmod 755 "$script"

    # CachyOS writes its name back when these are updated. Hooks run in alphabetical order, so this one comes last.
    sudo tee "$hook" >/dev/null <<HOOK
[Trigger]
Operation = Install
Operation = Upgrade
Type = Package
Target = cachyos-hooks
Target = filesystem
Target = lsb-release

[Action]
Description = Keeping the system name as Arch Linux...
When = PostTransaction
Exec = $script
HOOK

    sudo "$script"
    info "The system now calls itself: $(. /etc/os-release && echo "$PRETTY_NAME")"
}

enable_services() {
    step "Enabling services"
    local unit
    for unit in NetworkManager bluetooth; do
        sudo systemctl enable "$unit.service" || warn "Couldn't enable $unit."
    done

    # Keep the login screen if there is one
    if [[ ! -e /etc/systemd/system/display-manager.service ]]; then
        sudo pacman -S --needed --noconfirm sddm
        sudo systemctl enable sddm.service
        sudo systemctl set-default graphical.target
    fi

    # Preselect Hyprland on the login screen
    if [[ $(readlink /etc/systemd/system/display-manager.service) = */sddm.service ]]; then
        sudo install -d -o sddm -g sddm -m 750 /var/lib/sddm
        printf '[Last]\nSession=/usr/share/wayland-sessions/hyprland.desktop\nUser=%s\n' "$USER" |
            sudo tee /var/lib/sddm/state.conf >/dev/null
        sudo chown sddm:sddm /var/lib/sddm/state.conf
    else
        warn "Choose \"Hyprland\" as the session on the login screen."
    fi
}

finish() {
    step "Nyxelia is installed"
    [[ -d $backup_dir ]] && info "Your old settings are in ${backup_dir/#"$HOME"/\~}"
    local text
    for text in "${warnings[@]}"; do info "Note: $text"; done
    info "Restart the computer and log in: systemctl reboot"
    info "Super opens the launcher, Super+T a terminal. Update everything with: nyxelia update"
}

main() {
    while (($#)); do
        case $1 in
            --personal) personal=true ;;
            --name-only) name_only=true ;;
            -h | --help)
                usage
                exit
                ;;
            *)
                usage >&2
                exit 2
                ;;
        esac
        shift
    done

    if $name_only; then
        [[ $EUID -ne 0 ]] || die "Run this as your normal user, not as root or with sudo."
        command -v pacman >/dev/null || die "This only works on CachyOS and Arch Linux."
        arch_name
        return
    fi

    check_system
    mkdir -p "$work_dir"
    exec > >(tee "$log_file") 2>&1
    trap 'printf "\n\033[1;31mSetup stopped\033[0m at line %s: %s\nThe full log is in %s. You can run it again to continue.\n" "$LINENO" "$BASH_COMMAND" "$log_file" >&2' ERR
    trap '[[ -z ${sudo_pid:-} ]] || kill "$sudo_pid" 2>/dev/null' EXIT

    start_sudo
    update_system
    remove_conflicts
    install_nyxelia
    if $personal; then personal_config; fi
    install_dotfiles
    arch_name
    enable_services
    finish
}

# Everything is in functions, so a download that breaks off halfway doesn't run anything
main "$@"
