# 🌐 Linode preset

Networking for [Linode](https://www.linode.com) instances. It applies to every
host that lists `linode` in its `presets`; there is no `enable` switch.

> [!NOTE]
> No host uses it yet. It is kept as the server template: a Linode host lists
> `base` + `linode`, plus `dev` if it should carry the coding tools.

## Usage

Add the preset to the host in `hosts/default.nix`, then optionally:

```nix
modules.presets.linode.useNetworkd = true;
```

## Options

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `modules.presets.linode.useNetworkd` | `bool` | `false` | Manage networking with `systemd-networkd` instead of scripted networking + dhcpcd |

## What it configures

**Always**

- `networking.useDHCP = false` and `usePredictableInterfaceNames = false`:
  Linode gives one interface, `eth0`
- `networking.interfaces.eth0` with `useDHCP = true`, `tempAddress = "disabled"`
- Linode support tooling in `environment.systemPackages`: `inetutils`, `mtr`,
  `sysstat`

**`useNetworkd = false`** (default)

- `networking.dhcpcd.IPv6rs = true`, so dhcpcd accepts IPv6 Router
  Advertisements and SLAAC assigns the global address

**`useNetworkd = true`**

- `networking.useNetworkd = true`, `systemd.network.enable = true`
- `systemd.network.networks."10-wired"` on `eth0`: `DHCP = "ipv4"`,
  `IPv6AcceptRA = true`, `IPv6PrivacyExtensions = false`,
  `RequiredForOnline = "routable"`

## Resources

- [Manual network configuration on a Compute Instance](https://techdocs.akamai.com/cloud-computing/docs/manual-network-configuration-on-a-compute-instance)
