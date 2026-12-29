-- Lua 5.1 + lua-cjson + usign. All commands touching the device are simulated.
local json = require 'cjson'
local function read(path)
    local f = assert(io.open(path))
    local data = f:read('*a')
    f:close()
    return data
end
local function write(path, data)
    local f = assert(io.open(path, 'w'))
    assert(f:write(data))
    assert(f:close())
end
local pipe = assert(io.popen('mktemp -d /tmp/luci-frp.XXXXXX'))
local tmp = assert(pipe:read())
pipe:close()
assert(tmp:match('^/tmp/luci%-frp%.%w+$'))
local function shell(command)
    return os.execute('cd ' .. tmp .. ' && ' .. command) == 0
end
local function updater(app)
    return 'luci-app-' .. app .. '/root/usr/libexec/luci-app-' .. app .. '-update'
end
local function suite(app, format)
    local apk = format == 'apk'
    local pkg = 'luci-app-' .. app
    local series = apk and '25.12' or '24.10'
    local latest = '3.1.1-r1'
    local file = apk and pkg .. '-' .. latest .. '.apk' or pkg .. '_' .. latest .. '_all.ipk'
    local sha = string.rep('a',64)
    local entry = {name=pkg, format=format, openwrt=series, arch=apk and 'noarch' or 'all',
                   file=file, version=latest, sha256=sha, size=123}
    local manifest = {schema=1, channel='stable', version='3.1.1', frp='0.72.1', notes='更新说明',
                      packages={entry}, index={file='frp-packages.adb',size=123,sha256=sha}}
    local function sign()
        write(tmp .. '/update.json',json.encode(manifest))
        assert(shell('rm -f update.json.sig && usign -S -s key -m update.json'))
    end
    local function execute(fault, version)
        local installed = fault == 'older' and '3.2.0-r1' or '3.1.0-r1'
        local result, backed, restored, called, verified, fetched
        local fs = {
            readfile=function(path)
                if path == '/etc/openwrt_release' then return "DISTRIB_RELEASE='" .. series .. ".6'" end
                assert(verified and path == tmp .. '/update.json')
                return read(path)
            end,
            stat=function() return 123 end,
            writefile=function(_, data) return data == 'ndx ' .. tmp .. '/frp-packages.adb\n' end,
            access=function(path) return path == '/etc/' .. pkg .. '/update.pub' and fault ~= 'nokey' end
        }
        local mods = {['nixio.fs']=fs, ['luci.jsonc']={parse=json.decode,stringify=json.encode},
            nixio={open=function(path, flags, mode)
                assert(path == '/var/lock/luci-app-frp-update.lock' and flags == 'w')
                assert(mode == '0600', 'nixio.open requires an octal mode string')
                return {lock=function(_, op)
                    assert(op == 'tlock')
                    return fault ~= 'busy'
                end, close=function() end}
            end}}
        local function output(cmd)
            if cmd:find('^mktemp') then return tmp end
            if cmd:find('http_code') then return fault == 'missing' and '404failed' or fault == 'offline' and '000failed' or '200' end
            if cmd:find('^curl') then return 'https://github.com/fatedier/frp/releases/tag/v0.72.2' end
            if cmd:find('info %-ev') then return pkg .. '-' .. installed end
            if cmd:find('^opkg status') then return 'Version: ' .. installed .. '\nStatus: install ok installed' end
            if cmd:find('^apk version') then return latest > installed and '>' or '<' end
            if cmd:find('^sha256sum') then return fault == 'digest' and 'bad' or sha end
            if cmd:find('^uci changes') then return fault == 'dirty' and 'changed' or '' end
            error(cmd)
        end
        local function run(cmd)
            if cmd:find('^%(usign') then
                verified = shell('usign -V -p key.pub -m update.json >/dev/null 2>&1')
                return verified
            elseif cmd:find('^%(curl') then
                if cmd:find('/download/v3.1.1/',1,true) then
                    assert(verified)
                    if cmd:find(file,1,true) then fetched=true end
                end
            elseif cmd:find('opkg compare') then return latest > installed
            elseif cmd:find('umask 077') then backed=true; return fault ~= 'backup'
            elseif cmd:find('add %-%-upgrade') or cmd:find('opkg install') then
                assert(backed and fetched and cmd:find(pkg,1,true))
                called=true
                if fault == 'failed' then return false end
                installed=latest
            elseif cmd:find('cmp %-s') then return false
            elseif cmd:find('cp %-p') then restored=true
            elseif not (cmd:find('command %-v') or cmd:find('uci %-q') or cmd:find('rm %-rf')) then error(cmd) end
            return true
        end
        local env = setmetatable({arg={[0]=updater(app),version and 'install' or 'check',version},
            print=function(s) result=json.decode(s) end, require=function(name) return assert(mods[name]) end,
            io={popen=function(cmd) return {read=function() return output(cmd) end,close=function() end} end},
            os={execute=function(cmd) return run(cmd) and 0 or 1 end}}, {__index=_G})
        setfenv(assert(loadfile(updater(app))),env)()
        if version and (not fault or fault == 'failed') and version == latest then
            assert(called and restored and result.backup,result.message)
        else assert(not called) end
        return result
    end
    sign()
    local checked = execute()
    assert(checked.ok and checked.available and checked.latest==latest and checked.official=='0.72.2',checked.message)
    assert(execute('missing').reason == 'missing')
    assert(not execute('offline').ok)
    assert(not execute('older').available)
    assert(not execute(nil,'3.1.2-r1').ok)
    for _, fault in ipairs({'older','busy','nokey','dirty','digest','backup','failed'}) do
        assert(not execute(fault, latest).ok,fault)
    end
    assert(execute(nil,latest).ok)
    write(tmp .. '/update.json',read(tmp .. '/update.json') .. ' ')
    assert(execute('tamper',latest).message:find('签名'))
    manifest.channel='prerelease'; sign(); assert(not execute('beta',latest).ok)
    manifest.channel='stable'; entry.file='../wrong'; sign(); assert(not execute('file',latest).ok)
    print(pkg .. ' ' .. format .. ' OK')
end
local ok, err = pcall(function()
    assert(read(updater('frpc')) == read(updater('frps')))
    assert(shell('usign -G -s key -p key.pub'))
    for _,app in ipairs({'frpc','frps'}) do suite(app,'ipk'); suite(app,'apk') end
end)
os.execute('rm -rf ' .. tmp)
assert(ok,err)
