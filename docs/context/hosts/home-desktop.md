# CONTEXT

The `home-desktop` workstation. Covers how its dev sites are opened from other
machines on the tailnet.

## Dev sites under `*.home.mylisterhub.test`

Every machine running the MyListerHub dev stack resolves `*.mylisterhub.test`
to its own loopback, so a link to a site here opened the viewer's own Traefik
and got `404 page not found`. Sites here live under `*.home.mylisterhub.test`
instead, the way `agents` uses `*.agents.mylisterhub.test`: the viewing machine
has a dnsmasq rule sending the zone to this host's tailnet IP
(`hosts/dostov-dev`), and mkcert adds a certificate for it, because a wildcard
covers one level only. All hosts share the mkcert CA, so nothing else needs
trusting. On this host the zone still resolves to `127.0.0.1` through the
Traefik module's `/.test/` rule.

T3 Code's `tailscale serve` sits on 8443, at
`https://home-desktop.tailb6b9b6.ts.net:8443`. On its default 443, tailscaled
answered every Tailnet connection to that port before Traefik saw it and
refused the dev hostnames with a TLS `internal error`. Testing from this host
hides that: its own connections to the Tailnet IP go straight to Traefik.

`agents` renamed Centrifugo and Soketi through their `host` option. Here they
get a second Traefik router instead, because `host` takes one name and the
existing worktrees' `.env` files still point the browser at `centrifugo.local`
and `soketi.local`.

`dostov-dev` mirrors all of this as `*.work.mylisterhub.test`, and this host has
the dnsmasq rules for that zone and for `agents`. Adding a zone always takes
both sides: the certificate and routers on the serving host, the rule on each
viewing host.

Each app's `.env` opts in, with the serving host's zone:

```bash
APP_DOMAIN=home.mylisterhub.test
APP_URL="https://${APP_HOST}"
VITE_SOKETI_HOST=soketi.home.mylisterhub.test
VITE_CENTRIFUGO_HOST=centrifugo.home.mylisterhub.test
```
