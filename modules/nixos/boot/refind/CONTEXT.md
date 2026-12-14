# CONTEXT

## rEFInd as a chooser in front of GRUB

Used on hosts that share an ESP with Windows and keep NixOS on btrfs inside
LVM (`asus-zephyrus-gu603`, `home-desktop`). The firmware boots
`\EFI\refind\refind_x64.efi`, which offers Windows and a "NixOS" entry that
chainloads GRUB; GRUB reads the kernels from LVM.

Why not nixpkgs' `boot.loader.refind`: rEFInd has no LVM driver, so it would
copy every kernel and initrd onto the ESP (~70 MB per generation, so only about
two generations fit on a 200–256 MB ESP), and it deletes anything under
`EFI/refind` it didn't write, theme included. So GRUB stays the loader and this
module uses `grub.extraInstallCommands` to write rEFInd's binary, drivers,
theme and `refind.conf` onto the ESP on every rebuild. `vars/`, `icons/` and
`tools_x64/` there are rEFInd's own and left alone.

The NixOS entry's loader is derived from GRUB's install: `\EFI\Boot\bootx64.efi`
with `efiInstallAsRemovable`, else `\EFI\<id>\grubx64.efi`, with `<id>` resolved
from the first `grub.mirroredBoots` entry the same way `grub.nix` does. The same
path goes into `dont_scan_files` so rEFInd doesn't list GRUB twice.

The module only writes files; it never creates the firmware boot entry for
rEFInd (these hosts run with `canTouchEfiVariables = false`). On a fresh
machine add it once with `efibootmgr`.

With `enable_mouse` rEFInd draws no selection highlight until a key is
pressed, so the default entry isn't marked on screen. Checked in QEMU: the
countdown still boots NixOS (`default_selection`), not the last-booted entry.

nixpkgs 27.05 removed `refind` (upstream unmaintained), so the binary is now
RefindPlus, the maintained fork: `pkgs.local.refind-plus`, its prebuilt GitHub
release (building it needs EDK2). It reads the same `refind.conf` and theme, and
is copied to `refind_x64.efi` so the firmware boot entry is unchanged. Its
drivers are renamed to rEFInd's `<fs>_x64.efi` so they overwrite the old copies
on the ESP instead of loading twice; it adds an NTFS driver. The release is
unsigned, so this breaks under Secure Boot.
