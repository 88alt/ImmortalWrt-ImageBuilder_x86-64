#!/bin/sh
# 旁路由 IPv4 + IPv6 预置（来自 V7.7，单 LAN 口）
[ -z "$(uci -q get network.wan.device)" ] || exit 0   # 有 WAN 口则不执行

# LAN：静态地址、网关、DNS
uci set network.lan.proto='static'
uci set network.lan.ipaddr='__SELF_IP__'
uci set network.lan.netmask='255.255.255.0'
uci set network.lan.gateway='192.168.2.1'
uci set network.lan.peerdns='0'
uci -q delete network.lan.dns
uci add_list network.lan.dns='223.5.5.5'
uci add_list network.lan.dns='119.29.29.29'
uci set network.lan.delegate='0'
uci -q delete network.lan.ip6assign
uci -q delete network.lan.ip6hint
uci -q delete network.globals.ula_prefix
uci -q delete network.wan6

# LAN6：只接收主路由的 IPv6
uci set network.lan6=interface
uci set network.lan6.proto='dhcpv6'
uci set network.lan6.device='br-lan'
uci set network.lan6.reqaddress='try'
uci set network.lan6.reqprefix='no'
uci set network.lan6.peerdns='0'

# 不下发 DHCP / RA
uci set dhcp.lan.ignore='1'
uci set dhcp.lan.ra='disabled'
uci set dhcp.lan.dhcpv6='disabled'
uci set dhcp.lan.ndp='disabled'
uci -q delete dhcp.lan.ra_flags
uci -q delete dhcp.lan.ra_management

# DNS
uci set dhcp.@dnsmasq[0].filter_aaaa='0'
uci -q delete dhcp.@dnsmasq[0].filter_v6aaaa
uci set dhcp.@dnsmasq[0].noresolv='1'
uci set dhcp.@dnsmasq[0].resolvfile='/dev/null'
uci -q delete dhcp.@dnsmasq[0].server
uci add_list dhcp.@dnsmasq[0].server='223.5.5.5'
uci add_list dhcp.@dnsmasq[0].server='119.29.29.29'

# 关闭流量卸载
uci set firewall.@defaults[0].flow_offloading='0'
uci set firewall.@defaults[0].flow_offloading_hw='0'

uci commit network
uci commit dhcp
uci commit firewall
exit 0
