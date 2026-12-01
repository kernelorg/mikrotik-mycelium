#!/bin/sh
# Entrypoint for the Mycelium container.
#
#   /var/lib/mycelium/priv_key.bin   node key (created on first start, keep it:
#                                    the key is what gives the node its address)
#
# Environment (all optional):
#   MYCELIUM_PEERS            peers, e.g. "tcp://188.40.132.242:9651 quic://185.69.166.8:9651",
#                             separated by spaces or ";" (not commas: RouterOS uses
#                             commas between environment variables)
#   MYCELIUM_TCP_PORT         TCP listen port (default 9651)
#   MYCELIUM_QUIC_PORT        QUIC listen port (default 9651), "0" disables QUIC
#   MYCELIUM_PEER_DISCOVERY   1 = multicast peer discovery on the local network
#                             (default 0: on the RouterOS container bridge there is
#                             nobody to find)
#   MYCELIUM_IPV6_FORWARDING  1 (default) sets net.ipv6.conf.all.forwarding=1 and
#                             routes the node's /64 to the container's IPv6 default
#                             gateway (the router), so the subnet can be handed out
#                             to a LAN behind the router; 0 = skip
#   MYCELIUM_TUN_NAME         TUN interface name (default mycelium)
#   MYCELIUM_DEBUG            1 = debug logging
#   MYCELIUM_ARGS             extra arguments for mycelium
# Extra container arguments are passed on to mycelium as well.
set -eu

DATA=/var/lib/mycelium
KEY="$DATA/priv_key.bin"

log() { echo "entrypoint: $*"; }

mkdir -p "$DATA"

if [ ! -s "$KEY" ]; then
    log "generating node key $KEY"
    mycelium --key-file "$KEY" generate-keys >/dev/null
fi

ADDRESS="$(mycelium --key-file "$KEY" inspect --json 2>/dev/null |
    sed -n 's/.*"address"[[:space:]]*:[[:space:]]*"\([0-9a-f:]*\)".*/\1/p')"
if [ -n "$ADDRESS" ]; then
    # The node subnet is the /64 of its address (expand "::" first).
    SUBNET="$(echo "$ADDRESS" | awk -F'::' '{
        full = $0
        if (NF == 2) {
            nl = ($1 == "") ? 0 : split($1, l, ":")
            nr = ($2 == "") ? 0 : split($2, r, ":")
            full = $1
            for (i = 0; i < 8 - nl - nr; i++) full = full (full == "" ? "" : ":") "0"
            if ($2 != "") full = full ":" $2
        }
        split(full, g, ":")
        printf "%s:%s:%s:%s::/64", g[1], g[2], g[3], g[4]
    }')"
    log "address $ADDRESS, subnet $SUBNET"
else
    SUBNET=
    log "warning: cannot read the node address from 'mycelium inspect'"
fi

# Optional /var/lib/mycelium/mycelium.toml with any mycelium settings (same keys
# as upstream config_example.toml). Values given through the environment below
# take precedence over the file.
if [ -f "$DATA/mycelium.toml" ]; then
    log "config file $DATA/mycelium.toml"
    set -- --config-file "$DATA/mycelium.toml" "$@"
fi

# logfmt: plain text without ANSI colours, readable in the RouterOS log.
set --  "$@" --key-file "$KEY" \
        --log-format "${MYCELIUM_LOG_FORMAT:-logfmt}" \
        --tun-name "${MYCELIUM_TUN_NAME:-mycelium}" \
        --tcp-listen-port "${MYCELIUM_TCP_PORT:-9651}"

case "${MYCELIUM_QUIC_PORT:-9651}" in
    0|"") set -- "$@" --disable-quic ;;
    *)    set -- "$@" --quic-listen-port "${MYCELIUM_QUIC_PORT:-9651}" ;;
esac

[ "${MYCELIUM_PEER_DISCOVERY:-0}" = 1 ] || set -- "$@" --disable-peer-discovery
[ "${MYCELIUM_DEBUG:-0}" = 1 ] && set -- "$@" --debug

peers="$(echo "${MYCELIUM_PEERS:-}" | tr ';' ' ')"
if [ -n "$(echo "$peers" | tr -d ' ')" ]; then
    # shellcheck disable=SC2086 # word splitting is intended
    set -- "$@" --peers $peers
    log "peers: $peers"
elif [ ! -f "$DATA/mycelium.toml" ]; then
    log "warning: MYCELIUM_PEERS is empty, the node will not connect anywhere"
fi

if [ "${MYCELIUM_IPV6_FORWARDING:-1}" = 1 ]; then
    if sysctl -w net.ipv6.conf.all.forwarding=1 >/dev/null 2>&1 ||
       [ "$(cat /proc/sys/net/ipv6/conf/all/forwarding 2>/dev/null)" = 1 ]; then
        log "IPv6 forwarding enabled"
    else
        log "warning: cannot enable IPv6 forwarding, the node subnet will not be routed"
    fi
    # mycelium routes all of 400::/7 into its TUN, which also covers the node's
    # own /64. When that /64 lives behind the router, its return traffic must go
    # back to the router instead.
    gw6="$(ip -6 route show default 2>/dev/null | awk '/^default/ { for (i = 1; i < NF; i++) if ($i == "via") { print $(i + 1); exit } }')"
    if [ -n "$SUBNET" ] && [ -n "$gw6" ]; then
        if ip -6 route replace "$SUBNET" via "$gw6" 2>/dev/null; then
            log "route $SUBNET via $gw6"
        else
            log "warning: cannot add route $SUBNET via $gw6"
        fi
    elif [ -n "$SUBNET" ]; then
        log "no IPv6 default gateway, $SUBNET is not routed back to the router"
    fi
fi

[ -c /dev/net/tun ] || log "warning: /dev/net/tun is missing, the TUN interface will fail"

# shellcheck disable=SC2086 # MYCELIUM_ARGS is split on purpose
exec mycelium "$@" ${MYCELIUM_ARGS:-}
