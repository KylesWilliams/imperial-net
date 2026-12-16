-- Mock transport tests. No actual game or network traffic is used.
local handlers,registered,sent={}, {}, {}
local now=0
local current,wire,payload
local player={IsPlayer=function() return true end}
local other={IsPlayer=function() return true end}
SysTime=function() return now end
IsValid=function(p) return p==player or p==other end
AddCSLuaFile=function() end
include=function(p) return dofile("lua/"..p) end
hook={Add=function() end}
ErrorNoHalt=function() end
util={
    AddNetworkString=function(id) registered[id]=true end,
    NetworkStringToID=function(id) return registered[id] and 1 or 0 end,
    TableToJSON=function(value) payload=value; return "json" end,
    JSONToTable=function(raw) if raw=="json" then return payload end end
}
net={
    Receive=function(id,fn) handlers[id]=fn end,
    Start=function(id) current=id end,
    WriteUInt=function(n) wire=n end,
    WriteData=function(raw,n) assert(#raw==n and wire==n) end,
    Send=function(p) sent[#sent+1]={id=current,player=p} end,
    SendToServer=function() sent[#sent+1]={id=current} end,
    ReadUInt=function() return wire end,
    ReadData=function() return "json" end
}
local schema={value={type="number",integer=true,min=0,max=10}}
SERVER=true
dofile("lua/autorun/imperial_net.lua")
local server=ImperialNet
local received=0
server.register("demo",schema,function(p) return p==player end,function(_,data) received=data.value end)
server.registerOutbound("demo",schema,function(p) return p==player end)
assert(not pcall(function() server.register("s2c_demo",schema,function() return true end,function() end) end))
assert(not server.sendTo("unknown",player,{value=1}))
assert(not server.sendTo("demo",other,{value=1}))
assert(not server.sendTo("demo",player,{value=11}))
assert(not server.sendTo("demo",player,{value=1,extra=true}))
assert(#sent==0)
assert(server.sendTo("demo",player,{value=3}))
assert(sent[1].id=="imperial_net_s2c_demo" and sent[1].player==player)
local inbound=handlers["imperial_net_demo"]
SERVER=false
dofile("lua/autorun/imperial_net.lua")
local client=ImperialNet
local clientValue=0
client.listen("demo",schema,function(data) clientValue=data.value end)
local listener=handlers["imperial_net_s2c_demo"]
listener(48)
assert(clientValue==3)
payload={value=11}
listener(48)
assert(clientValue==3)
payload={value=4}
listener(47)
assert(clientValue==3)
assert(client.send("demo",{value=5}))
assert(sent[2].id=="imperial_net_demo")
inbound(48,other)
assert(received==0)
inbound(48,player)
assert(received==5)
assert(not client.send("s2c_demo",{value=5}))
-- Outbound budget is per recipient: 30 messages at the same timestamp.
for i=1,29 do assert(server.sendTo("demo",player,{value=1})) end
assert(not server.sendTo("demo",player,{value=1}))
now=1
assert(server.sendTo("demo",player,{value=1}))
print("Mocked transport direction, authorization, framing and rate-limit tests passed")
