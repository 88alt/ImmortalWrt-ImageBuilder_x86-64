#!/bin/sh
# 主路由 IPv6 预置（来自 V6.1，首次启动执行）
WAN_DEV="$(uci -q get network.wan.device)"
[ -n "$WAN_DEV" ] || exit 0          # 没有 WAN 口，不按主路由配置
[ "$(uci -q get network.wan.proto)" = "pppoe" ] && WAN_DEV="@wan"

# WAN6
uci set network.wan6=interface
uci set network.wan6.proto='dhcpv6'
uci set network.wan6.device="$WAN_DEV"
uci set network.wan6.sourcefilter='0'
uci set network.wan6.delegate='1'
uci set network.wan6.reqprefix='60'
uci set network.wan6.accept_ra='1'
uci set network.wan6.accept_ra_defrtr='1'
uci -q delete network.wan6.ip6assign

# LAN
uci set network.lan.delegate='0'
uci set network.lan.ip6ifaceid='eui64'
uci set network.lan.ip6assign='64'
uci -q delete network.lan.ip6hint
uci -q delete network.globals.ula_prefix

# DHCP / RA / DNS
uci set dhcp.lan.ra='server'
uci set dhcp.lan.dhcpv6='disabled'
uci set dhcp.lan.dns_service='0'
uci set dhcp.lan.ndp='disabled'
uci -q delete dhcp.lan.ra_flags
uci set dhcp.lan.ra_flags='none'
uci set dhcp.lan.ra_management='0'
uci set dhcp.@dnsmasq[0].filter_aaaa='0'

# 防火墙：wan6 归入 wan 区域
Z="$(uci show firewall | sed -n "s/^firewall\.\(.*\)\.name='wan'$/\1/p" | head -n1)"
if [ -n "$Z" ]; then
    uci -q del_list firewall."$Z".network='wan6'
    uci add_list firewall."$Z".network='wan6'
fi

uci commit network
uci commit dhcp
uci commit firewall
exit 0
