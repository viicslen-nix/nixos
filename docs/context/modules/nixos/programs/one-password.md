# CONTEXT

## A browser 1Password doesn't know needs two settings

`allowedCustomBrowsers` only decides whether 1Password accepts a browser that
connects. The browser also needs a native-messaging manifest to find
1Password, and 1Password writes that only into the profiles of browsers it
knows. `nativeMessagingDirs` writes it for the others. The origin in it is the
stable 1Password extension.

Litura is the one user today. It looks in its own data directory,
`$XDG_DATA_HOME/litura/NativeMessagingHosts` (tested 2026-12-29 with a dummy
host).
