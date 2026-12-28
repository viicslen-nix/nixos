{device}: {
  # Holds agenix's ~/.ssh/agenix-pq identity; without it boot-time decryption fails.
  fileSystems."/home".neededForBoot = true;

  disko.devices = {
    disk.main = {
      inherit device;
      type = "disk";
      content = {
        type = "gpt";
        partitions = {
          root = {
            name = "root";
            size = "100%";
            content = {
              type = "lvm_pv";
              vg = "root_vg";
            };
          };
        };
      };
    };
    lvm_vg = {
      root_vg = {
        type = "lvm_vg";
        lvs = {
          root = {
            size = "100%FREE";
            content = {
              type = "btrfs";
              extraArgs = ["-f"];

              subvolumes = {
                "/root" = {
                  mountpoint = "/";
                };

                "/boot" = {
                  mountOptions = ["subvol=boot" "noatime"];
                  mountpoint = "/boot";
                };

                "/home" = {
                  mountOptions = ["subvol=home" "compress=zstd" "noatime"];
                  mountpoint = "/home";
                };

                "/nix" = {
                  mountOptions = ["subvol=nix" "noatime"];
                  mountpoint = "/nix";
                };
              };
            };
          };
        };
      };
    };
  };
}
