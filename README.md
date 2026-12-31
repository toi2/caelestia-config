# caelestia-config

My settings for [Nyxelia](https://github.com/toi2/nyxelia-shell), and a script that sets up Nyxelia on CachyOS.

---

## Install Nyxelia on CachyOS

You need CachyOS (any edition), an internet connection and about 10 GB of free space. Run this as your normal user:

```bash
curl -fsSL https://raw.githubusercontent.com/toi2/caelestia-config/main/setup.sh | bash
```

It asks for your password once and does the rest by itself. It takes 10 minutes or more, because some packages are built
on your computer. When it's done, restart and log in to **Hyprland**.

To read the script first:

```bash
git clone https://github.com/toi2/caelestia-config.git
less caelestia-config/setup.sh
bash caelestia-config/setup.sh
```

It should also work on Arch Linux, but it's only tested on CachyOS.

### What it does

1. Updates the system and installs `paru`.
2. Removes packages that can't be installed next to Nyxelia: `noctalia-qs`, `quickshell`, `polkit-gnome` and the
   Caelestia or MiDNight packages. `jack2` and PulseAudio are replaced by their PipeWire versions.
3. Builds and installs Nyxelia.
4. Installs Hyprland and the [Caelestia dotfiles](https://github.com/caelestia-dots/caelestia), and keeps your keyboard
   layout.
5. Changes the system name from CachyOS to Arch Linux, and keeps it that way after updates. Only the name changes.
6. Turns on networking, Bluetooth and the login screen. SDDM is only installed if there is no login screen yet.

The CachyOS kernel, repos and pacman stay as they are, and so do your other desktops. Settings that get replaced are moved to
`~/nyxelia-backup-<date>` first.

If something fails, run the same command again and it continues where it stopped. The log is in
`~/.cache/nyxelia-setup/setup.log`.

### Only change the name

This makes CachyOS call itself Arch Linux, without installing anything:

```bash
curl -fsSL https://raw.githubusercontent.com/toi2/caelestia-config/main/setup.sh | bash -s -- --name-only
```

To undo it:

```bash
sudo rm /usr/local/lib/nyxelia/arch-name /etc/pacman.d/hooks/zz-nyxelia-arch-name.hook
sudo /usr/share/libalpm/scripts/cachyos-branding
```

### With my settings

This also installs the settings in this repo. They are made for my own computers, so you probably don't want this:

```bash
curl -fsSL https://raw.githubusercontent.com/toi2/caelestia-config/main/setup.sh | bash -s -- --personal
```

---

## Updating

```bash
nyxelia update
```

This updates the system, Nyxelia and the dotfiles.

---

## File Structure

* `config.json` & `shell.json`: Main layout, module configuration, and behavioral settings for the shell.
* `user-config.fish`: Custom aliases, functions, and environment variables for the Fish shell.
* `hypr-user.lua` & `hypr-vars.lua`: Lua scripts bridging desktop shell environment variables with Hyprland.
* `monitors/`: Saved display layouts, refresh rates, and multi-monitor positioning profiles.
