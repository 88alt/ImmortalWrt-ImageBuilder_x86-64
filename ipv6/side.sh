#!/bin/sh
# 旁路由 IPv4 + IPv6 预置（对应 V7.7，单 LAN 口，首次开机执行）
SELF_IP='__SELF_IP__'
GW_IP='192.168.2.1'
LAN_DEV='br-lan'

# 记录首次开机的执行结果：登录欢迎信息可见，也可 cat /etc/ipv6-preset
note() {
    echo "IPv6 预置：$1" > /etc/ipv6-preset
    sed -i '/^IPv6 预置：/d' /etc/banner
    echo "IPv6 预置：$1" >> /etc/banner
}

# 有可用的 WAN 网卡则认定为主路由，不执行
WAN_DEV="$(uci -q get network.wan.device || uci -q get network.wan.ifname)"
if [ -n "$WAN_DEV" ] && [ -e "/sys/class/net/$WAN_DEV" ]; then
    note "旁路由设置已跳过（检测到 WAN 口 $WAN_DEV），请检查 LAN DHCP 是否需要关闭"
    exit 0
fi

# 锁定 resolv.conf.auto（对应第 9 步，开机后持续生效）
mkdir -p /etc/hotplug.d/iface
cat > /etc/hotplug.d/iface/99-lock-resolv <<'EOF'
case "$ACTION" in
    ifup|ifupdate) echo "# Disabled auto DNS" > /tmp/resolv.conf.d/resolv.conf.auto ;;
esac
EOF

# 已配置过（保留配置升级）则不覆盖现有设置
if uci -q get network.lan6 >/dev/null; then
    note "已有 lan6，保留原配置"
    exit 0
fi

# 1. 解除 IPv6 禁用
for f in /proc/sys/net/ipv6/conf/all/disable_ipv6 \
         /proc/sys/net/ipv6/conf/default/disable_ipv6 \
         "/proc/sys/net/ipv6/conf/${LAN_DEV}/disable_ipv6"; do
    [ -f "$f" ] && echo 0 > "$f"
done
uci show network 2>/dev/null | grep -E "\.ipv6='0'$" | cut -d= -f1 | while read -r k; do
    uci delete "$k"
done

# 2. LAN：静态地址、网关、国内 DNS，不委派前缀
NETMASK="$(uci -q get network.lan.netmask)"
[ -n "$NETMASK" ] || NETMASK='255.255.255.0'
uci set network.lan.proto='static'
uci set network.lan.ipaddr="$SELF_IP"
uci set network.lan.netmask="$NETMASK"
uci set network.lan.gateway="$GW_IP"
uci set network.lan.peerdns='0'
uci -q delete network.lan.dns
uci add_list network.lan.dns='223.5.5.5'
uci add_list network.lan.dns='119.29.29.29'
uci set network.lan.delegate='0'
uci -q delete network.lan.ip6assign
uci -q delete network.lan.ip6hint
uci -q delete network.globals.ula_prefix
uci -q delete network.wan6

# 2.2 同功能接口只保留 lan6
for n in $(uci show network 2>/dev/null | sed -n "s/^network\.\([^.]*\)\.proto='dhcpv6'$/\1/p"); do
    [ "$n" = "lan6" ] && continue
    case "$(uci -q get network."$n".device || uci -q get network."$n".ifname)" in
        "$LAN_DEV"|@lan) uci delete network."$n" ;;
    esac
done

# 3. lan6：只接收主路由的 IPv6
uci set network.lan6=interface
uci set network.lan6.proto='dhcpv6'
uci set network.lan6.device="$LAN_DEV"
uci set network.lan6.reqaddress='try'
uci set network.lan6.reqprefix='no'
uci set network.lan6.peerdns='0'

# 4. 不下发 DHCP / RA
uci set dhcp.lan.ignore='1'
uci set dhcp.lan.ra='disabled'
uci set dhcp.lan.dhcpv6='disabled'
uci set dhcp.lan.ndp='disabled'
uci -q delete dhcp.lan.ra_flags
uci -q delete dhcp.lan.ra_management

# 5. dnsmasq：恢复 AAAA，固化国内上游
DNS_ID="$(uci show dhcp 2>/dev/null | grep "=dnsmasq" | head -n1 | cut -d. -f2 | cut -d= -f1)"
[ -n "$DNS_ID" ] || DNS_ID='@dnsmasq[0]'
uci set dhcp."$DNS_ID".filter_aaaa='0'
uci -q delete dhcp."$DNS_ID".filter_v6aaaa
uci set dhcp."$DNS_ID".noresolv='1'
uci set dhcp."$DNS_ID".resolvfile='/dev/null'
uci -q delete dhcp."$DNS_ID".server
uci add_list dhcp."$DNS_ID".server='223.5.5.5'
uci add_list dhcp."$DNS_ID".server='119.29.29.29'

# 11. 关闭流量卸载
uci set firewall.@defaults[0].flow_offloading='0'
uci set firewall.@defaults[0].flow_offloading_hw='0'

if uci commit network && uci commit dhcp && uci commit firewall; then
    note "旁路由 $SELF_IP 首次开机设置已写入"
else
    note "旁路由设置保存失败，请检查配置"
fi
exit 0
