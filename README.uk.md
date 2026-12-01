# mikrotik-mycelium

[English](README.md) | [Русский](README.ru.md) | **Українська** | [Polski](README.pl.md)

Вузол IPv6-оверлею [Mycelium](https://github.com/threefoldtech/mycelium) для
контейнерів MikroTik RouterOS 7. Архітектури: arm64, arm (v7), x86 (amd64).

```
ghcr.io/kernelorg/mikrotik-mycelium:latest
```

Версія образу збігається з версією Mycelium, нові релізи збираються автоматично.

## Встановлення з магазину застосунків (RouterOS 7.22+)

```
/app/settings set app-store-urls="https://raw.githubusercontent.com/kernelorg/mikrotik-apps/main/apps.yaml"
```

Встановіть `mycelium`. Публічні вузли ThreeFold уже задані в `MYCELIUM_PEERS`, змінити їх:

```
/app/set mycelium environment="mycelium:MYCELIUM_PEERS=tcp://65.109.18.113:9651 quic://65.21.231.58:9651"
```

## Встановлення вручну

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

Без доступу до registry завантажте `mikrotik-mycelium-<версія>-<arch>.tar` з
[Releases](https://github.com/kernelorg/mikrotik-mycelium/releases) і вкажіть
`file=` замість `remote-image=`.

```
/container/shell mycelium cmd="mycelium peers list"
/container/shell mycelium cmd="mycelium inspect --json"
```

Адреса вузла (`4xx:…`) і підмережа (`4xx:…::/64`) виводяться в лог під час запуску.

## Доступ із роутера та з LAN

Маршрут `400::/7` у контейнер (під час встановлення через `/app` інтерфейс
називається `veth-app-mycelium` на мосту `internal`, IPv6-адреса на ньому
задається так само):

```
/ipv6/route/add dst-address=400::/7 gateway=fd19::2
```

Роздача підмережі вузла в окремий VLAN лише з IPv6 (тут VLAN 8, замість
`<subnet>` підставте підмережу вузла без `/64`):

```
/interface/vlan/add interface=bridge name=vlan8-myc vlan-id=8
/ipv6/address/add address=<subnet>1/64 interface=vlan8-myc advertise=yes
/ipv6/nd/add interface=vlan8-myc
/ipv6/firewall/filter/add chain=forward in-interface=vlan8-myc dst-address=400::/7 action=accept \
    place-before=[find comment="defconf: drop everything else not coming from LAN"]
/ipv6/firewall/filter/add chain=forward in-interface=vlan8-myc action=reject reject-with=icmp-no-route \
    place-before=[find comment="defconf: drop everything else not coming from LAN"]
```

Зворотний трафік підмережі контейнер надсилає на свій IPv6-шлюз (у лозі:
`entrypoint: route <subnet>/64 via fd19::1`). Mycelium не є firewall: будь-який
вузол мережі може дістатися ваших адрес, тримайте вхідні з `400::/7` закритими в
`/ipv6/firewall/filter`.

Пінг із роутера: `/ping <адреса 4xx> src-address=<subnet>1`.

## Налаштування

| Змінна | За замовчуванням | |
|--------|------------------|-|
| `MYCELIUM_PEERS` | — | піри, наприклад `tcp://65.109.18.113:9651 quic://65.21.231.58:9651`, через пробіл або `;` (не через кому) |
| `MYCELIUM_TCP_PORT` | `9651` | вхідні TCP-піри |
| `MYCELIUM_QUIC_PORT` | `9651` | вхідні QUIC-піри, `0` — QUIC вимкнено |
| `MYCELIUM_PEER_DISCOVERY` | `0` | пошук пірів у локальній мережі (multicast) |
| `MYCELIUM_IPV6_FORWARDING` | `1` | IPv6 forwarding і зворотний маршрут підмережі |
| `MYCELIUM_TUN_NAME` | `mycelium` | TUN-інтерфейс |
| `MYCELIUM_DEBUG` | `0` | налагоджувальні логи |
| `MYCELIUM_ARGS` | — | додаткові аргументи `mycelium` |

Інші налаштування — у `/var/lib/mycelium/mycelium.toml` (ключі як у
[config_example.toml](https://github.com/threefoldtech/mycelium/blob/main/config_example.toml));
змінні оточення мають пріоритет над файлом.

Том `/var/lib/mycelium` зберігає ключ вузла `priv_key.bin`, від нього залежить адреса.

Публічні вузли: [список у README Mycelium](https://github.com/threefoldtech/mycelium#hosted-public-nodes-v06x).

## Ліцензія

Файли контейнера: [MIT](LICENSE). Mycelium поширюється під Apache License 2.0.
