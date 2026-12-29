#!/bin/sh
# 在 BusyBox ash 或 Bash 下执行，参数为包含 frpc、frps 的目录。
set -e
bin=$(cd "$1" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
printf '%s\n' sample >"$work/token"
section=main
_err() { printf '%s\n' "$*" >&2; }
uci_validate_section() { [ "$invalid_rule" != 1 ]; }
config_load() { :; }
config_get_bool() { rule_enabled=$enabled; }
config_foreach() { "$1" example "$3"; }
config_list_foreach() {
	case "$2" in
		requestHeaders|responseHeaders) "$3" 'X-Test=one=two' "$4" "$5" ;;
		com_extra_options|extra_setting) if [ -n "$extra" ]; then "$3" "$extra" "$4"; fi ;;
	esac
}
check() {
	create_config_file "$out" || { cat "$out.error"; exit 1; }
	[ ! -e "$out.error" ]
	"$client_file" verify -c "$out" >/dev/null
}
reject() {
	cp "$out" "$work/last"
	if create_config_file "$out"; then echo 'Expected rejection' >&2; exit 1; fi
	cmp "$work/last" "$out"
	[ -s "$out.error" ]
}
for app in frpc frps; do (
	pkg="luci-app-$app"
	version=$(sed -n 's/^PKG_VERSION:=//p' "$pkg/Makefile")
	revision=$(sed -n 's/^PKG_RELEASE:=//p' "$pkg/Makefile")
	grep -Fq ">$version-r$revision</b>" "$pkg/luasrc/view/$app/status_header.htm"
	grep -Fq 'id="frp-check"' "$pkg/luasrc/view/$app/status_header.htm"
	! grep -Fq '"update"}, template' "$pkg/luasrc/controller/$app.lua" || exit 1
	test -x "$pkg/root/usr/libexec/$pkg-update"
	. "./luci-app-$app/root/etc/init.d/$app"
	_log() { :; }
	CONFIG_FOLDER=$work
	client_file=$bin/$app
	out=$work/$app.toml
	client_file_validate "$client_file"
	if [ "$app" = frpc ]; then
		serverAddr=127.0.0.1 serverPort=7000 enabled=1 name=example type=tcp
		localIP=127.0.0.1 localPort=22 remotePort=6000
		check
		grep -q '^remotePort = 6000' "$out"
		(type=udp; check)
		(type=http; customDomains=example.org; check
		 grep -q '^requestHeaders.set.X-Test = "one=two"' "$out"
		 grep -q '^responseHeaders.set.X-Test = "one=two"' "$out"
		 if grep -q remotePort "$out"; then exit 1; fi)
		(type=https; customDomains=example.org; check)
		(type=tcpmux; multiplexer=httpconnect; customDomains=example.org; check)
		(type=stcp; secretKey=test; allowUsers='*'; check; grep -Fq '["*"]' "$out")
		(type=xtcp; visitor=1; bindPort=9000; serverName=test; protocol=quic; fallbackTo=other; fallbackTimeoutMs=500; check)
		(PlUgIn_type=socks5; check; grep -q '^type = "socks5"' "$out")
		(invalid_rule=1; reject)
		(enabled=0; invalid_rule=1; check)
		transport__wireProtocol=v2 transport__connectServerLocalIP=127.0.0.1
		transport__dialServerTimeout=10 transport__dialServerKeepalive=20
		(auth__method=oidc; auth__oidc__clientID=demo; auth__oidc__tokenEndpointURL=https://example.org/token; check)
	else
		bindPort=7000
		check
		allowPorts='6000,8000-8010' tcpmuxHTTPConnectPort=1337 quicBindPort=7000
		transport__quic__maxIncomingStreams=100 tcpmuxPassthrough=false
		(auth__method=oidc; auth__oidc__issuer=https://example.org; check)
	fi
	auth__token='a"b\c
换行'
	auth__additionalScopes='HeartBeats, NewWorkConns'
	metricsServer__addr=127.0.0.1 metricsServer__port=9900 udpPacketSize=1500
	check
	grep -Fq 'auth.token = "a\"b\\c\n换行"' "$out"
	(extra='unknownSetting = true'; reject; grep -q unknownSetting "$out.error")
	auth__tokenSource__file__path=$work/token
	check
	grep -q '^auth.tokenSource.type = "file"' "$out"
	if grep -q '^auth.token =' "$out"; then exit 1; fi
	cp "$out" "$work/live"
	(client_file=/usr/bin/$app; check_core "$work/check.toml")
	"$client_file" verify -c "$work/check.toml" >/dev/null
	cmp "$work/live" "$out"
	if (client_file=/opt/custom; check_core "$work/check.toml"); then exit 1; fi
	echo "$app $("$client_file" -v) OK"
); done
