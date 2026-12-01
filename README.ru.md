# mikrotik-mycelium

[English](README.md) | **Русский** | [Українська](README.uk.md) | [Polski](README.pl.md)

Узел IPv6-оверлея [Mycelium](https://github.com/threefoldtech/mycelium) для
контейнеров MikroTik RouterOS 7. Архитектуры: arm64, arm (v7), x86 (amd64).

```
ghcr.io/kernelorg/mikrotik-mycelium:latest
```

Версия образа совпадает с версией Mycelium, новые релизы собираются автоматически.

## Установка из магазина приложений (RouterOS 7.22+)

```
/app/settings set app-store-urls="https://raw.githubusercontent.com/kernelorg/mikrotik-apps/main/apps.yaml"
```

Установите `mycelium`. Публичные узлы ThreeFold уже заданы в `MYCELIUM_PEERS`, поменять их:

```
/app/set mycelium environment="mycelium:MYCELIUM_PEERS=tcp://65.109.18.113:9651 quic://65.21.231.58:9651"
```

## Ручная установка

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

Без доступа к registry скачайте `mikrotik-mycelium-<версия>-<arch>.tar` из
[Releases](https://github.com/kernelorg/mikrotik-mycelium/releases) и укажите
`file=` вместо `remote-image=`.

```
/container/shell mycelium cmd="mycelium peers list"
/container/shell mycelium cmd="mycelium inspect --json"
```

Адрес узла (`4xx:…`) и подсеть (`4xx:…::/64`) выводятся в лог при старте.

## Доступ с роутера и из LAN

Маршрут `400::/7` в контейнер (при установке через `/app` интерфейс называется
`veth-app-mycelium` на мосту `internal`, IPv6-адрес на нём задаётся так же):

```
/ipv6/route/add dst-address=400::/7 gateway=fd19::2
```

Раздача подсети узла в отдельный VLAN только с IPv6 (здесь VLAN 8, вместо
`<subnet>` подставьте подсеть узла без `/64`):

```
/interface/vlan/add interface=bridge name=vlan8-myc vlan-id=8
/ipv6/address/add address=<subnet>1/64 interface=vlan8-myc advertise=yes
/ipv6/nd/add interface=vlan8-myc
/ipv6/firewall/filter/add chain=forward in-interface=vlan8-myc dst-address=400::/7 action=accept \
    place-before=[find comment="defconf: drop everything else not coming from LAN"]
/ipv6/firewall/filter/add chain=forward in-interface=vlan8-myc action=reject reject-with=icmp-no-route \
    place-before=[find comment="defconf: drop everything else not coming from LAN"]
```

Обратный трафик подсети контейнер отправляет на свой IPv6-шлюз (в логе:
`entrypoint: route <subnet>/64 via fd19::1`). Mycelium не firewall: любой узел
сети может достучаться до ваших адресов, держите входящие из `400::/7` закрытыми
в `/ipv6/firewall/filter`.

Пинг с роутера: `/ping <адрес 4xx> src-address=<subnet>1`.

## Настройка

| Переменная | По умолчанию | |
|------------|--------------|-|
| `MYCELIUM_PEERS` | — | пиры, например `tcp://65.109.18.113:9651 quic://65.21.231.58:9651`, через пробел или `;` (не через запятую) |
| `MYCELIUM_TCP_PORT` | `9651` | входящие TCP-пиры |
| `MYCELIUM_QUIC_PORT` | `9651` | входящие QUIC-пиры, `0` — QUIC выключен |
| `MYCELIUM_PEER_DISCOVERY` | `0` | поиск пиров в локальной сети (multicast) |
| `MYCELIUM_IPV6_FORWARDING` | `1` | IPv6 forwarding и обратный маршрут подсети |
| `MYCELIUM_TUN_NAME` | `mycelium` | TUN-интерфейс |
| `MYCELIUM_DEBUG` | `0` | отладочные логи |
| `MYCELIUM_ARGS` | — | дополнительные аргументы `mycelium` |

Остальные настройки — в `/var/lib/mycelium/mycelium.toml` (ключи как в
[config_example.toml](https://github.com/threefoldtech/mycelium/blob/main/config_example.toml));
переменные окружения важнее файла.

Том `/var/lib/mycelium` хранит ключ узла `priv_key.bin`, от него зависит адрес.

Публичные узлы: [список в README Mycelium](https://github.com/threefoldtech/mycelium#hosted-public-nodes-v06x).

## Лицензия

Файлы контейнера: [MIT](LICENSE). Mycelium распространяется под Apache License 2.0.
