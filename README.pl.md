# mikrotik-mycelium

[English](README.md) | [Русский](README.ru.md) | [Українська](README.uk.md) | **Polski**

Węzeł nakładki IPv6 [Mycelium](https://github.com/threefoldtech/mycelium) dla
kontenerów MikroTik RouterOS 7. Architektury: arm64, arm (v7), x86 (amd64).

```
ghcr.io/kernelorg/mikrotik-mycelium:latest
```

Wersja obrazu odpowiada wersji Mycelium, nowe wydania są budowane automatycznie.

## Instalacja ze sklepu aplikacji (RouterOS 7.22+)

```
/app/settings set app-store-urls="https://raw.githubusercontent.com/kernelorg/mikrotik-apps/main/apps.yaml"
```

Zainstaluj `mycelium`. Publiczne węzły ThreeFold są już ustawione w `MYCELIUM_PEERS`, aby je zmienić:

```
/app/set mycelium environment="mycelium:MYCELIUM_PEERS=tcp://65.109.18.113:9651 quic://65.21.231.58:9651"
```

## Instalacja ręczna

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

Bez dostępu do rejestru pobierz `mikrotik-mycelium-<wersja>-<arch>.tar` z
[Releases](https://github.com/kernelorg/mikrotik-mycelium/releases) i użyj
`file=` zamiast `remote-image=`.

```
/container/shell mycelium cmd="mycelium peers list"
/container/shell mycelium cmd="mycelium inspect --json"
```

Adres węzła (`4xx:…`) i podsieć (`4xx:…::/64`) są wypisywane w logu przy starcie.

## Dostęp z routera i z LAN

Trasa `400::/7` do kontenera (przy instalacji przez `/app` interfejs nazywa się
`veth-app-mycelium` na moście `internal`, adres IPv6 ustawia się na nim tak samo):

```
/ipv6/route/add dst-address=400::/7 gateway=fd19::2
```

Przekazanie podsieci węzła do osobnego VLAN-u tylko z IPv6 (tutaj VLAN 8, zamiast
`<subnet>` wstaw podsieć węzła bez `/64`):

```
/interface/vlan/add interface=bridge name=vlan8-myc vlan-id=8
/ipv6/address/add address=<subnet>1/64 interface=vlan8-myc advertise=yes
/ipv6/nd/add interface=vlan8-myc
/ipv6/firewall/filter/add chain=forward in-interface=vlan8-myc dst-address=400::/7 action=accept \
    place-before=[find comment="defconf: drop everything else not coming from LAN"]
/ipv6/firewall/filter/add chain=forward in-interface=vlan8-myc action=reject reject-with=icmp-no-route \
    place-before=[find comment="defconf: drop everything else not coming from LAN"]
```

Ruch zwrotny podsieci kontener wysyła do swojej bramy IPv6 (w logu:
`entrypoint: route <subnet>/64 via fd19::1`). Mycelium nie jest firewallem: każdy
węzeł sieci może dotrzeć do twoich adresów, trzymaj ruch przychodzący z `400::/7`
zablokowany w `/ipv6/firewall/filter`.

Ping z routera: `/ping <adres 4xx> src-address=<subnet>1`.

## Konfiguracja

| Zmienna | Domyślnie | |
|---------|-----------|-|
| `MYCELIUM_PEERS` | — | peery, np. `tcp://65.109.18.113:9651 quic://65.21.231.58:9651`, oddzielone spacją lub `;` (nie przecinkiem) |
| `MYCELIUM_TCP_PORT` | `9651` | przychodzące peery TCP |
| `MYCELIUM_QUIC_PORT` | `9651` | przychodzące peery QUIC, `0` — QUIC wyłączony |
| `MYCELIUM_PEER_DISCOVERY` | `0` | wykrywanie peerów w sieci lokalnej (multicast) |
| `MYCELIUM_IPV6_FORWARDING` | `1` | przekazywanie IPv6 i trasa zwrotna podsieci |
| `MYCELIUM_TUN_NAME` | `mycelium` | interfejs TUN |
| `MYCELIUM_DEBUG` | `0` | logi debugowania |
| `MYCELIUM_ARGS` | — | dodatkowe argumenty `mycelium` |

Pozostałe ustawienia — w `/var/lib/mycelium/mycelium.toml` (klucze jak w
[config_example.toml](https://github.com/threefoldtech/mycelium/blob/main/config_example.toml));
zmienne środowiskowe mają pierwszeństwo przed plikiem.

Wolumen `/var/lib/mycelium` przechowuje klucz węzła `priv_key.bin`, od którego zależy adres.

Publiczne węzły: [lista w README Mycelium](https://github.com/threefoldtech/mycelium#hosted-public-nodes-v06x).

## Licencja

Pliki kontenera: [MIT](LICENSE). Mycelium jest rozpowszechniany na licencji Apache 2.0.
