if SERVER then
    AddCSLuaFile("imperial_net/core.lua")
    AddCSLuaFile("imperial_net/rpc.lua")
end
ImperialNet=include("imperial_net/core.lua")
local N=ImperialNet
local maxBytes=4096
local function channel(name, outbound)
    assert(type(name)=="string" and #name<=48 and name:match("^[a-z][a-z0-9_]*$"),"invalid channel")
    return (outbound and "imperial_net_s2c_" or "imperial_net_")..name
end
local function encode(payload)
    if type(payload)~="table" then return nil,"expected object" end
    local ok,raw=pcall(util.TableToJSON,payload)
    if not ok or type(raw)~="string" or #raw==0 or #raw>maxBytes then
        return nil,"invalid or oversized payload"
    end
    return raw
end
local function decode(bits,schema)
    if bits<16 or bits>16+maxBytes*8 then return nil end
    local count=net.ReadUInt(16)
    if count<1 or count>maxBytes or bits~=16+count*8 then return nil end
    local raw=net.ReadData(count)
    if type(raw)~="string" or #raw~=count then return nil end
    local ok,payload=pcall(util.JSONToTable,raw,true,true)
    if not ok or not N.validate(schema,payload) then return nil end
    return payload
end
local function write(id,raw)
    net.Start(id)
    net.WriteUInt(#raw,16)
    net.WriteData(raw,#raw)
end
if SERVER then
    local registered={}
    local outbound={}
    local limiters={}
    local global=N.limiter(12,20,SysTime)
    local outgoing=N.limiter(20,30,SysTime)
    hook.Add("PlayerDisconnected","ImperialNet.Cleanup",function(ply)
        global:forget(ply)
        outgoing:forget(ply)
        for _,limiter in ipairs(limiters) do limiter:forget(ply) end
    end)
    function N.register(name,schema,authorize,handler)
        assert(type(schema)=="table" and type(authorize)=="function" and type(handler)=="function","schema, authorizer and handler required")
        schema=N.compileSchema(schema)
        local id=channel(name,false)
        -- The reserved prefix prevents client-to-server collisions with outbound IDs.
        assert(name:sub(1,4)~="s2c_","reserved channel prefix")
        assert(not registered[id],"channel already registered")
        util.AddNetworkString(id)
        registered[id]=true
        local limiter=N.limiter(3,5,SysTime)
        limiters[#limiters+1]=limiter
        net.Receive(id,function(bits,ply)
            if not IsValid(ply) or not global:allow(ply) or not limiter:allow(ply) then return end
            local payload=decode(bits,schema)
            if not payload then return end
            local allowed,decision=pcall(authorize,ply,payload)
            if not allowed or decision~=true then return end
            local handled=pcall(handler,ply,payload)
            if not handled then ErrorNoHalt("[ImperialNet] Handler failed for "..id.."\n") end
        end)
    end
    -- Explicit unicast only. Authorization is checked against the recipient.
    function N.registerOutbound(name,schema,authorize)
        assert(type(authorize)=="function","recipient authorizer required")
        schema=N.compileSchema(schema)
        local id=channel(name,true)
        assert(not outbound[id],"outbound channel already registered")
        util.AddNetworkString(id)
        outbound[id]={schema=schema,authorize=authorize}
    end
    function N.sendTo(name,ply,payload)
        local id=channel(name,true)
        local entry=outbound[id]
        if not entry then return false,"unregistered outbound channel" end
        if not IsValid(ply) or not ply:IsPlayer() then return false,"invalid recipient" end
        local valid,why=N.validate(entry.schema,payload)
        if not valid then return false,why end
        local ok,allowed=pcall(entry.authorize,ply,payload)
        if not ok or allowed~=true then return false,"recipient not authorized" end
        local raw,err=encode(payload)
        if not raw then return false,err end
        if not outgoing:allow(ply) then return false,"outbound rate limit" end
        write(id,raw)
        net.Send(ply)
        return true
    end
else
    local incoming={}
    function N.send(name,payload)
        local id=channel(name,false)
        if name:sub(1,4)=="s2c_" then return false,"reserved channel prefix" end
        if util.NetworkStringToID(id)==0 then return false,"unregistered channel" end
        local raw,err=encode(payload)
        if not raw then return false,err end
        write(id,raw)
        net.SendToServer()
        return true
    end
    function N.listen(name,schema,handler)
        assert(type(handler)=="function","handler required")
        schema=N.compileSchema(schema)
        local id=channel(name,true)
        assert(not incoming[id],"outbound listener already registered")
        incoming[id]=true
        net.Receive(id,function(bits)
            local payload=decode(bits,schema)
            if not payload then return end
            local ok=pcall(handler,payload)
            if not ok then ErrorNoHalt("[ImperialNet] Client handler failed for "..id.."\n") end
        end)
    end
end

local RPC=include("imperial_net/rpc.lua")
if SERVER then
    function N.registerRPC(name,requestSchema,responseSchema,authorize,canReply,handler)
        return RPC.server(N,name,requestSchema,responseSchema,authorize,canReply,handler)
    end
else
    local endpoints={}
    local count=0
    function N.rpcClient(name,requestSchema,responseSchema)
        assert(count<64,"RPC endpoint limit")
        assert(not endpoints[name],"RPC endpoint already registered")
        local endpoint=RPC.client(N,name,requestSchema,responseSchema,SysTime,function()
            ErrorNoHalt("[ImperialNet] RPC callback failed\n")
        end)
        endpoints[name]=endpoint
        count=count+1
        return endpoint
    end
    hook.Add("Think","ImperialNet.RPCTimeouts",function()
        for _,endpoint in pairs(endpoints) do endpoint:poll() end
    end)
end
