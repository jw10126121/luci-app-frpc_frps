-- Exercise both package managers with simulated device state and release metadata.
local json = require 'cjson'
local function test(app, format, fault, old, tag, localBuild, small)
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
    local stopped, removals, waits, simulations = false, 0, 0, 0
    local function size(file)
        if file:find('/usr/bin/',1,true) then return file:find('/new/') and 19437058 or 19267746 end
        if file:find(app .. '[-_]0%.7') then return file:find('0%.73') and 7114875 or 7058869 end
        return 123
    end
    local function asset(name, v, cpu, prefix)
        local file = apk and name .. '-' .. v .. '.apk' or name .. '_' .. v .. '_' .. cpu .. '.ipk'
        return {name=name, version=v, format=format, openwrt=series, arch=cpu, size=size(file), sha256=hash, file=prefix .. file}
    end
    local function manifest()
        local core = asset(app,prior and old or new,arch,arch .. '-')
        if fault == 'arch' then core.arch = 'other' end
        local index = {file='frp-packages.adb',size=123,sha256=hash}
        core.index = {file=arch .. '-' .. index.file,size=123,sha256=hash}
        local variant = {standardBinary=hash, localBinary=localHash, file='local-' .. rollbackFile,
            size=size(rollbackFile), sha256=hash}
        if fault == 'badFile' then variant.file = '../wrong.apk' end
        if fault == 'badPackage' then variant.sha256 = string.rep('c',64) end
        local variants
        if not prior and fault ~= 'legacy' then variants = {[rollbackFile]=variant} end
        return json.encode({schema=1, channel='stable', version=prior and tag or '3.3.3',
            rollbackApks=variants,
            frp=prior and '0.72.1' or '0.73.0', index=index, cores={core},
            rollback=fault == 'history' and {} or {['0.72.1-r1']='3.0.1', ['0.72.1-r2']='3.2.0'},
            packages=prior and {} or {asset(pkg,'3.3.3-r1',apk and 'noarch' or 'all','')}})
    end
    local fs = {readfile=function(file)
        if file == '/etc/openwrt_release' then return "DISTRIB_RELEASE='" .. series .. "' DISTRIB_ARCH='" .. arch .. "'" end
        if file == '/proc/mounts' then
            return 'ubi0_2 /overlay ubifs rw 0 0' .. string.char(10) ..
                'overlayfs:/overlay / overlay rw,lowerdir=/,upperdir=/overlay/upper,workdir=/overlay/work 0 0'
        end
        assert(file:find('/update.json',1,true)); return manifest()
    end, access=function() return true end, rename=function() return true end, stat=function(file,field)
        if field=='nlink' then return 1 end
        return size(file)
    end, readlink=function(file)
        assert(file == '/tmp/luci-frp.test/decision' and last.confirm.id == 'test' and last.active and not stopped)
        waits = waits + 1
        if fault=='timeout' then return nil end
        return fault=='cancel' and 'cancel' or 'confirm'
    end,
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
        if cmd:find('--simulate',1,true) or cmd:find('--noaction',1,true) then
            simulations = simulations + 1
            local line = apk and '(1/1) Purging ' .. app .. ' (' .. version .. ')' or 'Removing package ' .. app .. ' from root...'
            if fault=='deps' or (fault=='changedDeps' and waits>0) then line='other packages' end
            return line .. string.char(10) .. 'SIM_OK'
        end
        if cmd:find('^apk version') then return '>' end
        if cmd:find('^opkg status') or cmd:find('info %-ev') then
            local plugin = cmd:find(pkg,1,true)
            local v = plugin and '3.2.0-r1' or version
            if not v then return '' end
            return apk and (plugin and pkg or app) .. '-' .. v or 'Version: ' .. v .. ' Status: install ok installed'
        end
        if cmd:find('^uci %-q get') then return fault == 'custom' and '/opt/bin/frp' or '/usr/bin/' .. app end
        if cmd:find('^uci changes') then return '' end
        if cmd:find('^df ') then
            if fault=='space' then return '12' end
            if cmd:find('/tmp') then return '200000' end
            if not small then return '24000' end
            if cmd:find('/overlay') then return apk and '17888' or '32768' end
            if not version and fault~='short' then return apk and '16589' or '24800' end
            return fault=='low' and '1200' or '7996'
        end
        if cmd:find('^sha256sum') then
            if fault == 'mismatch' and cmd:find('/old/usr/bin/') then return 'bad' end
            if cmd:find('^sha256sum /usr/bin/') and version == old then
                if fault == 'unreadable' then return '' end
                if fault == 'unknown' then return string.rep('d',64) end
                if localBuild then return localHash end
            end
            if downloadedLocal and (cmd:find('/old/usr/bin/') or cmd:find('/overlay/upper/')) then return localHash end
            return hash
        end
        if cmd:find(' %-v ') then return (cmd:find('/new/') and new or version):match('^(.+)%-r') end
        if cmd:find('^ubus') then
            return json.encode({[app]={instances={main={running=not stopped and fault ~= 'stopped' and not (version==new and (fault=='health' or fault=='rollback'))}}}})
        end
        error(cmd)
    end
    local function run(cmd)
        if cmd:find('test %-f /overlay') then return fault~='rom' end
        if cmd:find('pidof ') then return fault=='busy' end
        if cmd:find(' stop%)') then stopped=true end
        if cmd:find(' restart%)') then stopped=false end
        if waits>0 and fault=='changed' and cmd:find('uci changes') then return false end
        if cmd:find(' del ' .. app) or cmd:find('opkg remove ' .. app) then
            assert((stopped or version==new) and waits>0 and simulations>=2)
            removals = removals + 1
            version = nil
            return true
        end
        if cmd:find('usign %-V') then return not (prior and fault=='signature') end
        if cmd:find(' verify %-c ') then return fault ~= 'config' end
        if cmd:find('opkg install') or cmd:find('add %-%-upgrade') then
            assert(not small or (not version and removals==1))
            installed=true
            if small and fault=='install' then return false end
            version=new; return fault ~= 'install'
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
    if small then
        assert(not last.confirm)
        if fault=='cancel' or fault=='timeout' then
            assert(last.cancelled and waits==(fault=='cancel' and 1 or 180) and not stopped and removals==0)
        elseif fault=='rom' or fault=='low' or fault=='deps' or fault=='changedDeps' or fault=='changed' then
            assert(waits==((fault=='changedDeps' or fault=='changed') and 1 or 0) and not stopped and removals==0)
        elseif fault=='short' or fault=='busy' then
            assert(not result.ok and last.recovered and version==old and not stopped and not installed)
            assert(rolled==(fault=='short'))
            return
        else
            assert(last.reinstall and waits==1 and removals==((fault=='health' or fault=='rollback') and 2 or 1),result.message)
        end
    end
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
-- Decisions must belong to a live core job. Two tabs cannot overwrite each other.
local function decisions(app)
    local pkg = 'luci-app-' .. app
    local path = pkg .. '/root/usr/libexec/' .. pkg .. '-update'
    local state = {job=9, active=true, coreJob=true, confirm={id='abc123'}}
    local alive, choice = true, nil
    local fs = {
        readfile=function(file)
            if file=='/proc/9/cmdline' then return alive and path or '' end
            assert(file=='/var/run/' .. pkg .. '-update.json')
            return json.encode(state)
        end,
        symlink=function(action, file)
            assert(file=='/tmp/luci-frp.abc123/decision')
            if choice then return false end
            choice=action
            return true
        end
    }
    local mods={['nixio.fs']=fs,['luci.jsonc']={parse=json.decode,stringify=json.encode},nixio={}}
    local function send(action, id)
        local result
        local env=setmetatable({arg={[0]=path,action,id},print=function(data) result=json.decode(data) end,
            require=function(name) return assert(mods[name]) end}, {__index=_G})
        setfenv(assert(loadfile(path)),env)()
        return result.ok
    end
    assert(not send('confirm','stale'))
    alive=false
    assert(not send('confirm','abc123'))
    alive=true
    state.coreJob=false
    assert(not send('confirm','abc123'))
    state.coreJob=true
    assert(send('cancel','abc123') and choice=='cancel')
    assert(not send('confirm','abc123') and choice=='cancel')
    choice=nil
    assert(send('confirm','abc123') and choice=='confirm')
end
for _,app in ipairs({'frpc','frps'}) do
    decisions(app)
    for _,format in ipairs({'ipk','apk'}) do
        for _,fault in ipairs({'success','stopped','arch','custom','history','space','signature','mismatch','config','install','health','rollback'}) do
            test(app,format,fault,'0.72.1-r1','3.0.1')
            test(app,format,fault,'0.72.1-r2','3.2.0')
        end
        for _,fault in ipairs({'success','cancel','timeout','rom','low','deps','changedDeps','changed','busy','short','install','health','rollback'}) do
            test(app,format,fault,'0.72.1-r1','3.0.1',format=='apk',true)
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
