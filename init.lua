local obj = {name="MenuBarStats", version="2.8"}
local fmt = string.format
local function rate(n)
    if not n then return "—" end
    local i = 1
    while n >= 1000 and i < 4 do n, i = n/1000, i+1 end
    return fmt(n < 10 and "%.1f%s" or "%.0f%s", n, ({"B","K","M","G"})[i])
end

local function network(s, data, iface)
    local now = hs.timer.absoluteTime()/1e9
    local prev = s.previous
    s.previous, s.down, s.up = nil, nil, nil
    for line in data:gmatch("[^\n]+") do
        local fields = {}
        for word in line:gmatch("%S+") do fields[#fields+1] = word end
        local n = #fields
        if fields[1] == iface and (fields[3] or ""):match("^<Link") then
            -- Link addresses are optional, so count back from Coll.
            local rx, tx = tonumber(fields[n-4]), tonumber(fields[n-1])
            if not rx or not tx then return end
            s.previous = {iface=iface, rx=rx, tx=tx, time=now}
            if prev and prev.iface == iface and now > prev.time and rx >= prev.rx and tx >= prev.tx then
                s.down = (rx-prev.rx)/(now-prev.time)
                s.up = (tx-prev.tx)/(now-prev.time)
            end
            return
        end
    end
end

local function locate(s,pid,name)
    if s.locator then return end
    local path=hs.configdir.."/Spoons/MenuBarStats.spoon/locate.applescript"
    local task=hs.task.new("/usr/bin/osascript",function(code,out,err)
        s.locator=nil
        if code~=0 or tonumber(out)~=tonumber(pid) then
            hs.alert.show("Could not select "..name.." · PID "..pid,3)
            print("MenuBarStats: "..(err or "PID unavailable"))
        end
    end,{path,pid,name})
    if task and task:start() then s.locator=task else hs.alert.show("Cannot open Activity Monitor") end
end

local sortKey="MenuBarStats.topSort"

-- Run the native picker separately so sampling continues while it is open.
local function openSettings(s,current)
    if s.settingsTask then
        local app=hs.application.applicationForPID(s.settingsTask:pid())
        if app then app:activate() end
        return
    end
    local script=[[
        on run argv
            set currentSort to item 1 of argv
            activate
            set choice to choose from list {"CPU", "Memory"} with title "MenuBar Stats Settings" with prompt "Rank the top 5 processes by:" default items {currentSort} OK button name "Save" cancel button name "Cancel"
            if choice is not false then return item 1 of choice
            return ""
        end run
    ]]
    local task=hs.task.new("/usr/bin/osascript",function(code,out,err)
        s.settingsTask=nil
        if not s.bar then return end
        local value=(out or ""):match("^%s*(%a+)%s*$")
        if code~=0 then
            print("MenuBarStats settings: "..(err or ""))
            hs.alert.show("Could not open settings")
        elseif value=="CPU" or value=="Memory" then
            hs.settings.set(sortKey,value)
        end
    end,{"-e",script,current})
    if task and task:start() then s.settingsTask=task else hs.alert.show("Could not open settings") end
end

local function processes(s,sortBy)
    local top={}
    local memory=sortBy=="Memory"
    local command=memory and "/bin/ps -Amc -o pid=,rss=,comm=" or "/bin/ps -Arc -o pid=,pcpu=,comm="
    local data=hs.execute(command.." | /usr/bin/head -n 5")
    for line in data:gmatch("[^\n]+") do
        local pid,reading,name=line:match("^%s*(%d+)%s+([%d.]+)%s+(.+)$")
        if pid and tonumber(reading) then
            local value=reading.."%"
            if memory then
                -- macOS ps reports resident set size in KiB.
                local mb=tonumber(reading)*1024/1e6
                value=mb>=1000 and fmt("%.2f GB",mb/1000) or fmt("%.0f MB",mb)
            end
            local cut=utf8.offset(name,30)
            local short=cut and name:sub(1,cut-1).."…" or name
            top[#top+1]={title=short.."   "..value,
                tooltip=fmt("Activity Monitor · %s · PID %s",name,pid),
                fn=function() locate(s,pid,name) end}
        end
    end
    return top
end

local colors={
    [1]={red=0.12,green=0.76,blue=0.36},
    [2]={red=1,green=0.77,blue=0.02},
    [4]={red=1,green=0.22,blue=0.18}
}
local neutral={white=0.55}
local function cpuLevel(n) return n>=90 and 4 or n>=75 and 2 or 1 end

-- Two fixed tracks, one pixel of change per step at menu-bar scale.
local function draw(s,cpu,ram)
    local function length(n) return math.max(0,math.min(28,math.floor(n*0.28+0.5))) end
    local a,b=length(cpu),length(ram)
    local level=cpuLevel(cpu)
    local dark=hs.host.interfaceStyle()=="Dark"
    if a==s.a and b==s.b and level==s.level and s.pressure==s.lastPressure and dark==s.dark then return end
    local ink=dark and 1 or 0
    local elements={}
    local function track(letter,y,n,status)
        elements[#elements+1]={type="text",text=letter,textFont="HelveticaNeue-Bold",
            textSize=19,textColor={white=1},frame={x=0,y=y,w=22,h=25}}
        local function bar(width,opacity,color)
            elements[#elements+1]={type="rectangle",action="fill",
                roundedRectRadii={xRadius=3,yRadius=3},fillColor=color or {white=ink,alpha=opacity},
                frame={x=23,y=y+6,w=width,h=11}}
        end
        bar(56,0.25)
        if n>0 then bar(n*2,1,colors[status] or neutral) end
    end
    track("C",0,a,level)
    track("M",21,b,s.pressure)
    s.canvas:replaceElements(table.unpack(elements))
    s.bar:setIcon(s.canvas:imageFromCanvas():size({w=40,h=22}),false)
    s.a,s.b=a,b
    s.level,s.lastPressure,s.dark=level,s.pressure,dark
end

-- Refresh on a route change or when the menu is opened after five minutes.
local function outbound(s,key)
    if s.route~=key then
        s.route,s.addr,s.pending,s.checked=key,nil,nil,nil
    end
    if not key or s.pending then return end
    local now=hs.timer.secondsSinceEpoch()
    if s.checked and now-s.checked<(s.addr and 300 or 30) then return end
    local token={}
    s.pending=token
    hs.http.asyncGet("https://api.ipify.org",{["Cache-Control"]="no-cache"},function(code,body)
        if not s.bar or s.pending~=token then return end
        s.pending,s.checked=nil,hs.timer.secondsSinceEpoch()
        local addr=code==200 and (body or ""):match("^%s*(%d%d?%d?%.%d%d?%d?%.%d%d?%d?%.%d%d?%d?)%s*$")
        if addr then
            for part in addr:gmatch("%d+") do
                if tonumber(part)>255 then addr=nil break end
            end
        end
        s.addr=addr or nil
    end)
end

local function menu(s)
    local items={}
    local function copyItem(title,value)
        return {title=title,tooltip="Click to copy",fn=function()
            if hs.pasteboard.setContents(value) then hs.alert.show("Copied",0.7) end
        end}
    end
    -- Fixed tab stops keep values aligned without padding proportional type.
    local function text(t,size,strong,stops,color)
        return hs.styledtext.new(t,{
            font={name=strong and "HelveticaNeue-Bold" or "HelveticaNeue",size=size},
            paragraphStyle={tabStops=stops},color=color
        })
    end
    local right={location=207,tabStopType="right"}
    local function row(name,value,raw)
        items[#items+1]=copyItem(text(name.."\t"..value,13,false,{right}),raw or value)
    end
    -- Give the glyph its own column so circles and triangles share a centre.
    local stops={{location=73,tabStopType="center"},{location=84,tabStopType="left"},right}
    local function metric(name,level,status,value,raw)
        local alert=level==2 or level==4
        local mark=level==4 and "◆" or alert and "▲" or "●"
        local title=text(name.."\t",14,false,stops)
            ..text(mark,alert and 12 or 16,false,stops,colors[level] or neutral)
            ..text("\t"..status.."\t",13,false,stops)
            ..text(value,16,true,stops)
        items[#items+1]=copyItem(title,raw or value)
    end
    local function speed(n)
        if not n then return "-" end
        local v,u=rate(n):match("^(.-)(%a)$")
        return v.." "..(u=="B" and "" or u).."B/s"
    end
    local down,up=speed(s.down),speed(s.up)
    row("↓  "..down,"↑  "..up,"↓ "..down.."   ↑ "..up)
    local iface=hs.network.primaryInterfaces()
    local details=iface and hs.network.interfaceDetails(iface)
    local ip=details and details.IPv4 and (details.IPv4.Addresses or {})[1]
    if ip then row("Local IPv4",ip) else items[#items+1]={title="Local IPv4 unavailable",disabled=true} end
    outbound(s,ip and iface..":"..ip)
    if s.addr then
        row("Outbound IPv4",s.addr)
    else
        items[#items+1]={title=text("Outbound IPv4\t"..(s.pending and "Checking…" or "Unavailable"),13,false,{right}),disabled=true}
    end
    items[#items+1]={title="-"}
    local level=cpuLevel(s.cpu)
    metric("CPU",level,({[1]="Normal",[2]="High",[4]="Very high"})[level],s.CPUText)
    local pressure=({[1]="Normal",[2]="Warning",[4]="Critical"})[s.pressure] or "Unknown"
    metric("Memory",s.pressure,pressure,s.RAMText)
    row("RAM used",fmt("%.1f / %.1f GB",s.used/1e9,s.total/1e9))
    local sortBy=hs.settings.get(sortKey)=="Memory" and "Memory" or "CPU"
    local top=processes(s,sortBy)
    if #top>0 then items[#items+1]={title="Top 5 by "..sortBy,menu=top} end
    local disk=hs.host.volumeInformation(true)["/"] or {}
    local free,total=disk.NSURLVolumeAvailableCapacityKey,disk.NSURLVolumeTotalCapacityKey
    if free and total and total>0 then
        items[#items+1]={title="-"}
        local used=100*(1-free/total)
        local diskLevel=used>=95 and 4 or used>=90 and 2 or 1
        local space=fmt("%.0f GB free",free/1e9)
        local detail=fmt("%.1f / %.1f GB free · %.1f%% used",free/1e9,total/1e9,used)
        metric("Disk",diskLevel,space,fmt("%.0f%%",used),detail)
        items[#items].tooltip=detail.." · Click to copy"
    end
    items[#items+1]={title="-"}
    items[#items+1]={title="Settings…",fn=function() openSettings(s,sortBy) end}
    return items
end

local function sample(s)
    local t=hs.host.cpuUsageTicks().overall
    local a,b=t.active-s.ticks.active,t.idle-s.ticks.idle
    s.ticks=t
    local cpu=a+b>0 and 100*a/(a+b) or 0
    local m=hs.host.vmStat()
    s.used=(m.anonymousPages-m.pagesPurgeable+m.pagesWiredDown+m.pagesUsedByVMCompressor)*m.pageSize
    s.total=m.memSize
    local ram=100*s.used/s.total
    s.cpu,s.ram=cpu,ram
    s.CPUText,s.RAMText=fmt("%.0f%%",cpu),fmt("%.0f%%",ram)
    s.bar:setTooltip("CPU "..s.CPUText.."   Memory "..s.RAMText)
    draw(s,cpu,ram)
    if s.count%3==0 and not s.probe then
        local task=hs.task.new("/usr/sbin/sysctl",function(code,out)
            s.probe=nil
            if s.bar then s.pressure=code==0 and tonumber(out) or nil end
        end,{"-n","kern.memorystatus_vm_pressure_level"})
        if task and task:start() then s.probe=task end
    end
    if s.count%3==0 and not s.net then
        local v4,v6=hs.network.primaryInterfaces()
        local iface=v4 or v6
        local details=v4 and hs.network.interfaceDetails(v4)
        local ip=details and details.IPv4 and (details.IPv4.Addresses or {})[1]
        local route=ip and v4..":"..ip
        if route~=s.route then outbound(s,route) end
        if iface then
            local task=hs.task.new("/usr/sbin/netstat",function(code,out)
                s.net=nil
                if s.bar then network(s,code==0 and out or "",iface) end
            end,{"-ibn"})
            if task and task:start() then s.net=task end
        else network(s,"",nil) end
    end
    s.count=s.count+1
end

function obj:stop()
    local s=self.state
    if s then
        if s.timer then s.timer:stop() end
        if s.settingsTask then s.settingsTask:terminate() end
        if s.locator then s.locator:terminate() end
        s.bar:delete()
        s.bar=nil
        if s.net then s.net:terminate() end
        if s.probe then s.probe:terminate() end
        s.canvas:delete()
        self.state=nil
    end
    return self
end

function obj:start()
    self:stop()
    local s={count=0,ticks=hs.host.cpuUsageTicks().overall,
        bar=assert(hs.menubar.new(true,"MenuBarStats")),canvas=hs.canvas.new({x=0,y=0,w=80,h=44})}
    self.state=s
    sample(s)
    s.bar:setMenu(function() return menu(s) end)
    s.timer=hs.timer.doEvery(2,function() sample(s) end)
    return self
end
return obj
