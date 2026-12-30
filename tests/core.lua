-- Exercise both package managers with simulated device state and release metadata.
local json = require 'cjson'
local function test(app, format, fault, old, tag, localBuild)
    local apk = format == 'apk'
    local arch = apk and 'aarch64_generic' or 'x86_64'
    local series = apk and '25.12' or '24.10'
    local pkg = 'luci-app-' .. app
    local path = pkg .. '/root/usr/libexec/' .. pkg .. '-update'
    local new = '0.73.0-r1'
    local version, prior, installed, rolled, result, last = old, false, false, false
    local hash = string.rep('a',64)
    local localHash = string.rep('b',64)
    local rollbackFile = arch .. '-' .. app .. '-0.72.1-r1.apk'
    local downloadedLocal = false
    local function asset(name, v, cpu, prefix)
        local file = apk and name .. '-' .. v .. '.apk' or name .. '_' .. v .. '_' .. cpu .. '.ipk'
        return {name=name, version=v, format=format, openwrt=series, arch=cpu, size=123, sha256=hash, file=prefix .. file}
    end
    local function manifest()
        local core = asset(app,prior and old or new,arch,arch .. '-')
        if fault == 'arch' then core.arch = 'other' end
        local index = {file='frp-packages.adb',size=123,sha256=hash}
        core.index = {file=arch .. '-' .. index.file,size=123,sha256=hash}
        local variant = {standardBinary=hash, localBinary=localHash, file='local-' .. rollbackFile,
            size=123, sha256=hash}
        if fault == 'badFile' then variant.file = '../wrong.apk' end
        if fault == 'badPackage' then variant.sha256 = string.rep('c',64) end
        local variants
        if not prior and fault ~= 'legacy' then variants = {[rollbackFile]=variant} end
        return json.encode({schema=1, channel='stable', version=prior and tag or '3.3.2',
            rollbackApks=variants,
            frp=prior and '0.72.1' or '0.73.0', index=index, cores={core},
            rollback=fault == 'history' and {} or {['0.72.1-r1']='3.0.1', ['0.72.1-r2']='3.2.0'},
            packages=prior and {} or {asset(pkg,'3.3.2-r1',apk and 'noarch' or 'all','')}})
    end
    local fs = {readfile=function(file)
        if file == '/etc/openwrt_release' then return "DISTRIB_RELEASE='" .. series .. "' DISTRIB_ARCH='" .. arch .. "'" end
        assert(file:find('/update.json',1,true)); return manifest()
    end, access=function() return true end, rename=function() return true end, stat=function() return 123 end,
    writefile=function(file,data)
        if file:find('json.new',1,true) then last=json.decode(data) end
        return true
    end}
    local mods={['nixio.fs']=fs,['luci.jsonc']={parse=json.decode,stringify=json.encode},
        nixio={getpid=function() return 9 end,nanosleep=function() end,
            open=function() return {lock=function() return true end,close=function() end} end}}
    local function output(cmd)
        if cmd:find('^mktemp') then return '/tmp/luci-frp.test' end
        if cmd:find('^curl') then
            prior = cmd:find('/download/v' .. tag .. '/', 1, true) ~= nil
            if cmd:find('/local-' .. rollbackFile, 1, true) then
                assert(prior)
                downloadedLocal = true
            end
            return '200:0'
        end
        if cmd:find('^apk version') then return '>' end
        if cmd:find('^opkg status') or cmd:find('info %-ev') then
            local plugin = cmd:find(pkg,1,true)
            local v = plugin and '3.2.0-r1' or version
            return apk and (plugin and pkg or app) .. '-' .. v or 'Version: ' .. v .. ' Status: install ok installed'
        end
        if cmd:find('^uci %-q get') then return fault == 'custom' and '/opt/bin/frp' or '/usr/bin/' .. app end
        if cmd:find('^uci changes') then return '' end
        if cmd:find('^df ') then return fault == 'space' and '12' or '200000' end
        if cmd:find('^sha256sum') then
            if fault == 'mismatch' and cmd:find('/old/usr/bin/') then return 'bad' end
            if cmd:find('^sha256sum /usr/bin/') and version == old then
                if fault == 'unreadable' then return '' end
                if fault == 'unknown' then return string.rep('d',64) end
                if localBuild then return localHash end
            end
            if downloadedLocal and cmd:find('/old/usr/bin/') then return localHash end
            return hash
        end
        if cmd:find(' %-v ') then return (cmd:find('/new/') and new or version):match('^(.+)%-r') end
        if cmd:find('^ubus') then
            return json.encode({[app]={instances={main={running=fault ~= 'stopped' and not (version==new and (fault=='health' or fault=='rollback'))}}}})
        end
        error(cmd)
    end
    local function run(cmd)
        if cmd:find('usign %-V') then return not (prior and fault=='signature') end
        if cmd:find(' verify %-c ') then return fault ~= 'config' end
        if cmd:find('opkg install') or cmd:find('add %-%-upgrade') then
            installed=true; version=new; return fault ~= 'install'
        end
        if cmd:find('force%-downgrade') or cmd:find('/dev/null add ') then
            rolled=true; if fault=='rollback' then return false end
            version=old
        end
        if fault=='stopped' and cmd:find(' restart') then error('unexpected restart') end
        return true
    end
    local env=setmetatable({arg={[0]=path,'core',new},print=function(data) result=json.decode(data) end,
        require=function(name) return assert(mods[name]) end,
        io={popen=function(cmd) return {read=function() return output(cmd) end,close=function() end} end},
        os={execute=function(cmd) return run(cmd) and 0 or 1 end}}, {__index=_G})
    setfenv(assert(loadfile(path)),env)()
    assert(last.coreJob and not last.active and result.ok==last.ok)
    if fault == 'unknown' or fault == 'unreadable' or fault == 'badFile' then
        assert(not result.core.available and not downloadedLocal and not installed)
    end
    if fault=='success' or fault=='stopped' or fault=='legacy' then
        assert(result.ok and installed and version==new and not rolled, result.message)
        assert(downloadedLocal == (localBuild == true))
    elseif fault=='health' or fault=='install' or fault=='rollback' then
        assert(not result.ok and installed and rolled,result.message)
        assert(last.failedStep == (fault=='install' and 6 or 7) and last.recovered == (fault~='rollback'))
        if fault=='rollback' then assert(result.backup) else assert(version==old) end
    else assert(not result.ok and not installed and not rolled, fault) end
end
for _,app in ipairs({'frpc','frps'}) do
    for _,format in ipairs({'ipk','apk'}) do
        for _,fault in ipairs({'success','stopped','arch','custom','history','space','signature','mismatch','config','install','health','rollback'}) do
            test(app,format,fault,'0.72.1-r1','3.0.1')
            test(app,format,fault,'0.72.1-r2','3.2.0')
        end
        if format == 'apk' then
            test(app,format,'legacy','0.72.1-r1','3.0.1')
            for _,fault in ipairs({'success','unknown','unreadable','badFile','badPackage','mismatch','health','install','rollback'}) do
                test(app,format,fault,'0.72.1-r1','3.0.1',true)
            end
        end
        print(app .. ' ' .. format .. ' core OK')
    end
end
