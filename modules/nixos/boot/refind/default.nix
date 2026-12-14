{
  flake.modules.nixos.refind = {
    config,
    lib,
    pkgs,
    ...
  }:
    with lib; let
      cfg = config.modules.boot.refind;
      inherit (config.boot.loader) efi grub;
      inherit (pkgs.local) refind-plus;

      # Same fallback chain as grub.nix's grubConfig, for the first mirror.
      mirror = head grub.mirroredBoots;
      grubId =
        if mirror.efiBootloaderId != null
        then mirror.efiBootloaderId
        else "${config.system.nixos.distroName}${replaceStrings ["/"] ["-"] (
          if mirror.efiSysMountPoint != null
          then mirror.efiSysMountPoint
          else mirror.path
        )}";

      loader =
        if grub.efiInstallAsRemovable
        then ''\EFI\Boot\bootx64.efi''
        else ''\EFI\${grubId}\grubx64.efi'';

      theme = pkgs.fetchFromGitHub {
        owner = "bobafetthotmail";
        repo = "refind-theme-regular";
        rev = "ed76f1e6d1bfe790ea7333fe5886fa7af126475d";
        hash = "sha256-Qo3/Y1ga1/+joasXilr56lBnc1WUjd1Kubv647pt/qQ=";
      };

      conf = pkgs.writeText "refind.conf" ''
        timeout 20
        use_nvram false
        uefi_deep_legacy_scan false
        enable_mouse

        # `+` appends; without it the default list (shim tools, bootmgr.efi) is replaced.
        dont_scan_files + ${loader}

        menuentry "NixOS" {
            icon \EFI\refind\themes\refind-theme-regular\icons\128-48\os_nixos.png
            loader ${loader}
        }

        default_selection "NixOS"

        include themes/refind-theme-regular/theme.conf

        # Must follow the include: the last occurrence of a token wins.
        banner themes/refind-theme-regular/icons/128-48/bg_dark.png
        selection_big themes/refind-theme-regular/icons/128-48/selection_dark-big.png
        selection_small themes/refind-theme-regular/icons/128-48/selection_dark-small.png
      '';
    in {
      options.modules.boot.refind.enable = mkEnableOption "rEFInd in front of GRUB";

      config = mkIf cfg.enable {
        boot.loader.grub.extraInstallCommands = ''
          PATH=${makeBinPath [pkgs.coreutils]}:$PATH
          dir="${efi.efiSysMountPoint}/EFI/refind"
          put() { cp "$1" "$2.tmp" && mv "$2.tmp" "$2"; }

          mkdir -p "$dir/drivers_x64" "$dir/themes"
          put ${refind-plus}/share/refind-plus/RefindPlus_x64.efi "$dir/refind_x64.efi"
          for f in ${refind-plus}/share/refind-plus/drivers_x64/*; do put "$f" "$dir/drivers_x64/$(basename "$f")"; done

          rm -rf "$dir/themes/refind-theme-regular.tmp"
          cp -r --no-preserve=mode ${theme} "$dir/themes/refind-theme-regular.tmp"
          rm -rf "$dir/themes/refind-theme-regular"
          mv "$dir/themes/refind-theme-regular.tmp" "$dir/themes/refind-theme-regular"

          put ${conf} "$dir/refind.conf"
          sync -f "$dir/refind.conf"
        '';
      };
    };
}
