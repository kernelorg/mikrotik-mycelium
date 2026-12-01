# mikrotik-mycelium

**English** | [Русский](README.ru.md) | [Українська](README.uk.md) | [Polski](README.pl.md)

[Mycelium](https://github.com/threefoldtech/mycelium) IPv6 overlay node for MikroTik
RouterOS 7 containers. Architectures: arm64, arm (v7), x86 (amd64).

```
ghcr.io/kernelorg/mikrotik-mycelium:latest
```

Image versions follow Mycelium releases; new releases are built automatically.

## Install from the app store (RouterOS 7.22+)

```
/app/settings set app-store-urls="https://raw.githubusercontent.com/kernelorg/mikrotik-apps/main/apps.yaml"
```

Install `mycelium`. Public ThreeFold nodes are preset in `MYCELIUM_PEERS`; to change them:

```
/app/set mycelium environment="mycelium:MYCELIUM_PEERS=tcp://65.109.18.113:9651 quic://65.21.231.58:9651"
```

## Manual install

```
/interface/veth/add name=veth-myc address=172.17.0.5/24,fd19::2/64 gateway=172.17.0.1 gateway6=fd19::1
/interface/bridge/add name=containers
/ip/address/add address=172.17.0.1/24 interface=containers
/ipv6/address/add address=fd19::1/64 interface=containers advertise=no
/interface/bridge/port/add bridge=containers interface=veth-myc
/ip/firewall/nat/add chain=srcnat action=masquerade src-address=172.17.0.0/24

/container/mounts/add list=MYC src=disk1/mycelium dst=/var/lib/mycelium
/container/envs/add list=MYC key=MYCELIUM_PEERS value="tcp://65.109.18.113:9651 quic://65.21.231.58:9651"
/container/config/set registry-url=https://ghcr.io tmpdir=disk1/tmp
/container/add remote-image=kernelorg/mikrotik-mycelium:latest interface=veth-myc \
    root-dir=disk1/images/mycelium mountlists=MYC envlists=MYC name=mycelium \
    logging=yes start-on-boot=yes
/container/start mycelium
```

Without registry access, download `mikrotik-mycelium-<version>-<arch>.tar` from
[Releases](https://github.com/kernelorg/mikrotik-mycelium/releases) and use
`file=` instead of `remote-image=`.

```
/container/shell mycelium cmd="mycelium peers list"
/container/shell mycelium cmd="mycelium inspect --json"
```

The node address (`4xx:…`) and subnet (`4xx:…::/64`) are printed in the log at start.

## Access from the router and the LAN

Route `400::/7` to the container (with `/app` the interface is `veth-app-mycelium`
on bridge `internal`; set the IPv6 address on it the same way):

```
/ipv6/route/add dst-address=400::/7 gateway=fd19::2
```

Hand the node subnet to a separate IPv6-only VLAN (VLAN 8 here, replace
`<subnet>` with the node subnet without `/64`):

```
/interface/vlan/add interface=bridge name=vlan8-myc vlan-id=8
/ipv6/address/add address=<subnet>1/64 interface=vlan8-myc advertise=yes
/ipv6/nd/add interface=vlan8-myc
/ipv6/firewall/filter/add chain=forward in-interface=vlan8-myc dst-address=400::/7 action=accept \
    place-before=[find comment="defconf: drop everything else not coming from LAN"]
/ipv6/firewall/filter/add chain=forward in-interface=vlan8-myc action=reject reject-with=icmp-no-route \
    place-before=[find comment="defconf: drop everything else not coming from LAN"]
```

The container routes the subnet's return traffic back to its IPv6 gateway
(log: `entrypoint: route <subnet>/64 via fd19::1`). Mycelium is not a firewall:
any node can reach your addresses, so keep inbound `400::/7` closed in
`/ipv6/firewall/filter`.

Ping from the router: `/ping <4xx address> src-address=<subnet>1`.

## Configuration

| Variable | Default | |
|----------|---------|-|
| `MYCELIUM_PEERS` | — | peers, e.g. `tcp://65.109.18.113:9651 quic://65.21.231.58:9651`, separated by spaces or `;` (not commas) |
| `MYCELIUM_TCP_PORT` | `9651` | inbound TCP peers |
| `MYCELIUM_QUIC_PORT` | `9651` | inbound QUIC peers, `0` = QUIC off |
| `MYCELIUM_PEER_DISCOVERY` | `0` | local multicast peer discovery |
| `MYCELIUM_IPV6_FORWARDING` | `1` | IPv6 forwarding and the subnet return route |
| `MYCELIUM_TUN_NAME` | `mycelium` | TUN interface |
| `MYCELIUM_DEBUG` | `0` | debug logging |
| `MYCELIUM_ARGS` | — | extra `mycelium` arguments |

Any other setting goes into `/var/lib/mycelium/mycelium.toml` (keys as in upstream
[config_example.toml](https://github.com/threefoldtech/mycelium/blob/main/config_example.toml));
environment variables take precedence over the file.

The volume `/var/lib/mycelium` keeps the node key `priv_key.bin`, which defines
the address.

Public nodes: [list in the Mycelium README](https://github.com/threefoldtech/mycelium#hosted-public-nodes-v06x).

## License

Container files: [MIT](LICENSE). Mycelium is distributed under Apache License 2.0.
