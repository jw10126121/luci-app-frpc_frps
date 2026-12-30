-- Copyright 2019 Xingwang Liao <kuoruan@gmail.com>
-- Licensed to the public under the MIT License.

local http = require "luci.http"
local uci = require "luci.model.uci".cursor()
local sys = require "luci.sys"

-- 查看配置文件所需
local e=require"nixio.fs"
local t=require"luci.sys"
local a=require"luci.template"
local t=require"luci.i18n"

module("luci.controller.frpc", package.seeall)

function index()
	if not nixio.fs.access("/etc/config/frpc") then
		return
	end

	entry({"admin", "services", "frpc"},
		firstchild(), _("Frpc")).dependent = false

	entry({"admin", "services", "frpc", "common"},
		cbi("frpc/common"), _("设置"), 1)

	entry({"admin", "services", "frpc", "rules"},
		arcombine(cbi("frpc/rules"), cbi("frpc/rule-detail")),
		_("规则"), 2).leaf = true

	entry({"admin", "services", "frpc", "servers"},
		arcombine(cbi("frpc/servers"), cbi("frpc/server-detail")),
		_("服务器"), 3).leaf = true

	entry({"admin", "services", "frpc", "status"}, call("action_status"))
	
	entry({"admin", "services", "frpc", "configuration"}, call("view_conf"), _("查看配置"), 5).leaf = true
	
	entry({"admin", "services", "frpc", "get_log"}, call("get_log")).leaf = true
	entry({"admin", "services", "frpc", "clear_log"}, call("clear_log")).leaf = true
	entry({"admin", "services", "frpc", "log"}, cbi("frpc/log"), _("查看日志"), 8).leaf = true
	entry({"admin", "services", "frpc", "check_update"}, post("action_check_update"))
	entry({"admin", "services", "frpc", "install_update"}, post("action_install_update"))
	entry({"admin", "services", "frpc", "install_core"}, post("action_install_core"))
	entry({"admin", "services", "frpc", "decide_core"}, post("action_decide_core"))
	entry({"admin", "services", "frpc", "update_status"}, post("action_update_status"))
end

local function run_update(action)
	http.prepare_content("application/json")
	if require("luci.dispatcher").context.authuser ~= "root" then
		return http.write_json({ ok = false, message = "请使用 root 管理员账号操作。" })
	end

	local command = "/usr/libexec/luci-app-frpc-update "
	if action == "decide" then
		local id, decision = http.formvalue("id"), http.formvalue("decision")
		if type(id) ~= "string" or #id > 32 or not id:match("^%w+$") or (decision ~= "confirm" and decision ~= "cancel") then
			return http.write_json({ ok = false, message = "确认请求无效。" })
		end
		command = command .. decision .. " " .. id
	elseif action == "start" or action == "start_core" then
		local version = http.formvalue("version")
		if type(version) ~= "string" or #version > 64 or not version:match("^%d+%.%d+%.%d+%-r%d+$") then
			return http.write_json({ ok = false, message = "目标版本无效，请重新检查更新。" })
		end
		command = command .. action .. " " .. version
	else
		command = command .. action
	end

	local valid, result = pcall(require("luci.jsonc").parse, sys.exec(command .. " 2>/dev/null"))
	if not valid or type(result) ~= "table" or type(result.ok) ~= "boolean" then
		result = { ok = false, message = "更新工具未返回有效结果，请检查软件包状态。" }
	end
	if action == "check" then
		local file = uci:get("frpc", "main", "client_file")
		if type(file) == "string" and file:sub(1, 1) == "/" then
			result.path = file
			if e.access(file, "x") then
				local output = sys.exec(require("luci.util").shellquote(file) .. " -v 2>/dev/null")
				result.program = output:match("^v?(%d+%.%d+%.%d+[%w%.%-+]*)")
			end
		end
	end
	http.write_json(result)
end

function action_check_update()
	run_update("check")
end

function action_update_status()
	run_update("status")
end

function action_decide_core()
	run_update("decide")
end

function action_install_core()
	run_update("start_core")
end

function action_install_update()
	run_update("start")
end

function action_status()
	local running = false

	local client = uci:get("frpc", "main", "client_file")
	if client and client ~= "" then
		local file_name = client:match(".*/([^/]+)$") or ""
		if file_name ~= "" then
			running = sys.call("pidof %s >/dev/null" % file_name) == 0
		end
	end

	http.prepare_content("application/json")
	http.write_json({
		running = running,
		validation = (e.readfile("/var/etc/frpc/frpc.main.toml.error") or ""):sub(1, 2048)
	})
end

function view_conf()
local e=e.readfile("/var/etc/frpc/frpc.main.toml")or""
a.render("frpc/file_viewer",
{title=t.translate("Frpc - 查看配置文件"),content=e})
end

function get_log()
	luci.http.write(luci.sys.exec("cat /tmp/frpc_log_link.txt"))
end
function clear_log()
	luci.sys.call("true > /tmp/frpc_log_link.txt")
end
