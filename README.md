# mikrotik-mycelium

[Mycelium](https://github.com/threefoldtech/mycelium) в контейнере для MikroTik.
Это IPv6-оверлей от ThreeFold, похожий на Yggdrasil: у каждого узла есть адрес из
`400::/7` и своя подсеть `/64`, весь трафик между узлами шифруется. Работает на
RouterOS 7 с пакетом `container`, на arm64, arm и x86 (CHR).

```
ghcr.io/kernelorg/mikrotik-mycelium:latest
```

Версия образа совпадает с версией Mycelium. Новые релизы upstream собираются
автоматически. Upstream выпускает бинарники только для arm64 и x86_64, здесь
Mycelium собирается из исходников, поэтому есть и arm.

## Быстрый старт через /app

```
/app/settings set app-store-urls="https://raw.githubusercontent.com/kernelorg/mikrotik-apps/main/apps.yaml"
```

Найдите `mycelium` в списке приложений и запустите. Публичные узлы ThreeFold в
Европе уже прописаны в `MYCELIUM_PEERS`. Полный список есть в
[README Mycelium](https://github.com/threefoldtech/mycelium#hosted-public-nodes-v06x).

Проверить, что узел подключился:

```
/container/shell app-mycelium cmd="mycelium peers list"
/container/shell app-mycelium cmd="mycelium inspect --json"
```

## Настройки

| Переменная | По умолчанию | |
|------------|--------------|-|
| `MYCELIUM_PEERS` | пусто | пиры, например `tcp://188.40.132.242:9651 quic://185.69.166.8:9651`, через пробел или `;` (не через запятую) |
| `MYCELIUM_TCP_PORT` | `9651` | порт для входящих TCP-пиров |
| `MYCELIUM_QUIC_PORT` | `9651` | порт для входящих QUIC-пиров, `0` выключает QUIC |
| `MYCELIUM_PEER_DISCOVERY` | `0` | поиск соседей в локальной сети; на мосту контейнеров соседей нет |
| `MYCELIUM_IPV6_FORWARDING` | `1` | маршрутизация подсети узла в LAN за роутером, см. ниже |
| `MYCELIUM_TUN_NAME` | `mycelium` | имя TUN-интерфейса |
| `MYCELIUM_DEBUG` | `0` | подробные логи |
| `MYCELIUM_ARGS` | пусто | дополнительные аргументы `mycelium` |

Том `/var/lib/mycelium` обязателен: там лежит ключ узла `priv_key.bin`, от него
зависит адрес.

## Доступ к Mycelium с роутера и из локальной сети

Схема та же, что для [mikrotik-yggdrasil](https://github.com/kernelorg/mikrotik-yggdrasil#доступ-к-yggdrasil-с-роутера-и-из-локальной-сети),
только сеть `400::/7` вместо `200::/7`. Адрес и подсеть узла видны в логе контейнера при старте.

```
/interface/veth/set veth-app-mycelium address=<IPv4 контейнера>/24,fd19::2/64 gateway6=fd19::1
/ipv6/address/add address=fd19::1/64 interface=internal advertise=no
/ipv6/route/add dst-address=400::/7 gateway=fd19::2
```

Подсеть узла `/64` можно раздать в отдельный VLAN, как это сделано для Yggdrasil.
Контейнер сам направляет обратный трафик этой подсети к роутеру через свой IPv6-шлюз,
иначе ответы уходили бы обратно в TUN. В логе это видно как
`entrypoint: route <подсеть>/64 via fd19::1`.

Mycelium, как и Yggdrasil, не работает как firewall: любой узел сети может
достучаться до ваших адресов. Входящие соединения из `400::/7` закрывайте в
`/ipv6/firewall/filter`.

## Сборка

GitHub Actions раз в сутки проверяет релизы
[threefoldtech/mycelium](https://github.com/threefoldtech/mycelium/releases) и собирает
новые версии. Mycelium компилируется под каждую архитектуру через `cargo-zigbuild`
в статический musl-бинарник, рабочий образ — `busybox:musl` с этим бинарником.
К релизу прикладываются tar-архивы образа для `/container add file=` и сам бинарник.

## Лицензия

Mycelium распространяется под Apache License 2.0.
