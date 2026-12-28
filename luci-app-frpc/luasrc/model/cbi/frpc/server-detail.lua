-- Copyright 2019 Xingwang Liao <kuoruan@gmail.com> #modify by superzjg@gmail.com 20240810
-- Licensed to the public under the MIT License.

local dsp = require "luci.dispatcher"

local m, s, o

local sid = arg[1]

m = Map("frpc", "%s - %s" % { translate("Frpc"), translate("编辑服务端") })
m.redirect = dsp.build_url("admin/services/frpc/servers")

if m.uci:get("frpc", sid) ~= "server" then
	luci.http.redirect(m.redirect)
	return
end

s = m:section(NamedSection, sid, "server")
s.anonymous = true
s.addremove = false

o = s:option(Value, "alias", translate("别名"))

o = s:option(Value, "serverAddr", translate("服务端地址"), translate("地址或域名（支持IPv6）"))
o.placeholder = "0.0.0.0"

o = s:option(Value, "serverPort", translate("服务端端口"), translate("依据“通信协议“设定的类型进行填写，<font style='color:red'>例如：</font>协议tcp、kcp、quic分别对应frps的“bindPort”、“kcpBindPort”、“quicBindPort”"))
o.datatype = "port"
o.placeholder = "7000"

o = s:option(ListValue, "auth__method", translate("鉴权方式"), translate("留空默认 token。使用文件时优先读取文件，忽略手填令牌。"))
o:value("", translate("（空）"))
o:value("token")
o:value("oidc")

o = s:option(Value, "auth__token", translate("鉴权令牌"))
o.password = true
o:depends("auth__method", "")
o:depends("auth__method", "token")

o = s:option(Value, "auth__additionalScopes", translate("扩展鉴权范围（HeartBeats, NewWorkConns）"))

o = s:option(Value, "auth__tokenSource__file__path", translate("令牌文件（优先于手填令牌）"))
o.datatype = "file"
o:depends("auth__method", "")
o:depends("auth__method", "token")

o = s:option(Value, "auth__oidc__clientID", translate("OIDC 客户端 ID"))
o:depends("auth__method", "oidc")

o = s:option(Value, "auth__oidc__clientSecret", translate("OIDC 客户端密钥"))
o.password = true
o:depends("auth__method", "oidc")

o = s:option(Value, "auth__oidc__audience", translate("OIDC 受众"))
o:depends("auth__method", "oidc")

o = s:option(Value, "auth__oidc__scope", translate("OIDC 授权范围"))
o:depends("auth__method", "oidc")

o = s:option(Value, "auth__oidc__tokenEndpointURL", translate("OIDC 令牌端点 URL"))
o:depends("auth__method", "oidc")

o = s:option(Value, "auth__oidc__trustedCaFile", translate("OIDC CA 证书"))
o.datatype = "file"
o:depends("auth__method", "oidc")

o = s:option(Value, "auth__oidc__proxyURL", translate("OIDC 代理 URL"))
o:depends("auth__method", "oidc")


o = s:option(Flag, "transport__tcpMux", translate("关闭 TCP 复用"), translate("Frpc 默认开启 tcpMux。提示：frpc 和 frps 要作相同设置"))
o.enabled = "false"
o.disabled = ""

o = s:option(Value, "transport__tcpMuxKeepaliveInterval", translate("tcpMux心跳检查间隔秒数"))
o:depends("transport__tcpMux", "")
o.datatype = "uinteger"
o.placeholder = "30"

return m
