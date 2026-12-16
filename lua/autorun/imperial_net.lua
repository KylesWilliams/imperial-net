if SERVER then AddCSLuaFile("imperial_net/core.lua") end
ImperialNet=include("imperial_net/core.lua")
local N=ImperialNet
local maxBytes=4096
local function channel(name)
    assert(type(name)=="string" and #name<=48 and name:match("^[a-z][a-z0-9_]*$"),"invalid channel")
    return "imperial_net_"..name
end
if SERVER then
    local registered={}
    local limiters={}
    local global=N.limiter(12,20,SysTime)
    hook.Add("PlayerDisconnected","ImperialNet.Cleanup",function(ply)
        global:forget(ply)
        for _,limiter in ipairs(limiters) do limiter:forget(ply) end
    end)
    function N.register(name,schema,authorize,handler)
        assert(type(schema)=="table" and type(authorize)=="function" and type(handler)=="function","schema, authorizer and handler required")
        schema=N.compileSchema(schema)
        local id=channel(name)
        assert(not registered[id],"channel already registered")
        registered[id]=true
        local limiter=N.limiter(3,5,SysTime)
        limiters[#limiters+1]=limiter
        util.AddNetworkString(id)
        net.Receive(id,function(bits,ply)
            if not IsValid(ply) or not global:allow(ply) or not limiter:allow(ply) then return end
            if bits<16 or bits>16+maxBytes*8 then return end
            local count=net.ReadUInt(16)
            if count<1 or count>maxBytes or bits~=16+count*8 then return end
            local raw=net.ReadData(count)
            if type(raw)~="string" or #raw~=count then return end
            local ok,payload=pcall(util.JSONToTable,raw,true,true)
            if not ok or not N.validate(schema,payload) then return end
            local allowed,decision=pcall(authorize,ply,payload)
            if not allowed or decision~=true then return end
            local handled=pcall(handler,ply,payload)
            if not handled then ErrorNoHalt("[ImperialNet] Handler failed for "..id.."\n") end
        end)
    end
else
    function N.send(name,payload)
        local id=channel(name)
        if type(payload)~="table" then return false,"expected object" end
        if util.NetworkStringToID(id)==0 then return false,"unregistered channel" end
        local ok,raw=pcall(util.TableToJSON,payload)
        if not ok or type(raw)~="string" or #raw==0 or #raw>maxBytes then return false,"invalid or oversized payload" end
        net.Start(id)
        net.WriteUInt(#raw,16)
        net.WriteData(raw,#raw)
        net.SendToServer()
        return true
    end
end
