{
  pkgs,
  homeModules,
  ...
}: {
  imports = [homeModules.programs.kitty];

  # getDesktopFileName would fall back to `showtime.desktop`.
  modules.functionality.defaults.videoPlayer = pkgs.showtime // {desktopFileName = "org.gnome.Showtime";};

  # 1Password writes this file only for the browsers it knows.
  xdg.dataFile."litura/NativeMessagingHosts/com.1password.1password.json".text = builtins.toJSON {
    name = "com.1password.1password";
    description = "1Password BrowserSupport";
    path = "/run/wrappers/bin/1Password-BrowserSupport";
    type = "stdio";
    allowed_origins = ["chrome-extension://aeblfdkhhhdcdjpifhhbdiojplfjncoa/"];
  };

  home.packages = [
    pkgs.inputs.litura.default
    (pkgs.writers.writePython3Bin "keyring-unlock" {
        libraries = ps: [ps.dbus-python];
        flakeIgnore = ["E501"];
      } ''
        import getpass
        import os
        import sys

        import dbus

        os.environ.setdefault(
            "DBUS_SESSION_BUS_ADDRESS",
            f"unix:path=/run/user/{os.getuid()}/bus",
        )
        bus = dbus.SessionBus()
        path = "/org/freedesktop/secrets/collection/login"
        svc = bus.get_object("org.freedesktop.secrets", "/org/freedesktop/secrets")
        login = bus.get_object("org.freedesktop.secrets", path)


        def locked():
            return login.Get(
                "org.freedesktop.Secret.Collection", "Locked",
                dbus_interface="org.freedesktop.DBus.Properties",
            )


        if not locked():
            print("login keyring is already unlocked")
            sys.exit(0)
        _, session = svc.OpenSession(
            "plain", dbus.String("", variant_level=1),
            dbus_interface="org.freedesktop.Secret.Service",
        )
        password = getpass.getpass("Login keyring password: ").encode()
        secret = dbus.Struct(
            (session, dbus.ByteArray(b""), dbus.ByteArray(password), "text/plain"),
            signature="oayays",
        )
        svc.UnlockWithMasterPassword(
            dbus.ObjectPath(path), secret,
            dbus_interface="org.gnome.keyring.InternalUnsupportedGuiltRiddenInterface",
        )
        sys.exit("unlock failed" if locked() else 0)
      '')
  ];
}
