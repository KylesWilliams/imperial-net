local N=dofile("lua/imperial_net/core.lua")
local R=dofile("lua/imperial_net/rpc.lua")
local requests,replies={},{}
local now=0
local client,server={},{}
client.compileSchema=N.compileSchema; client.validate=N.validate
server.compileSchema=N.compileSchema; server.validate=N.validate
local allowed=true
server.register=function(name,schema,authorize,handler)
    requests[name]={schema=schema,authorize=authorize,handler=handler}
end
server.registerOutbound=function(name,schema,authorize)
    replies[name]={schema=schema,authorize=authorize}
end
local listeners={}
client.listen=function(name,schema,handler) listeners[name]={schema=schema,handler=handler} end
local player={}
local drop=false
local last
client.send=function(name,data)
    local request=requests[name]
    assert(N.validate(request.schema,data))
    last=data
    if not drop and request.authorize(player,data) then request.handler(player,data) end
    return true
end
server.sendTo=function(name,ply,data)
    assert(ply==player and N.validate(replies[name].schema,data))
    if replies[name].authorize(ply,data) then listeners[name].handler(data) end
end
local request={x={type="number"}}
local response={y={type="number"}}
R.server(server,"double",request,response,function(_,p)
    assert(p.imperial_rpc_id==nil)
    return allowed
end,function() return allowed end,function(_,p) return {y=p.x*2} end)
local endpoint=R.client(client,"double",request,response,function() return now end)
local value,err,calls
calls=0
local function callback(result,why) calls=calls+1; value=result; err=why end
assert(endpoint:request({x=4},callback))
assert(calls==1 and value.y==8 and value.imperial_rpc_id==nil and err==nil)
assert(endpoint:pendingCount()==0)
listeners.rpc_double.handler({imperial_rpc_id=last.imperial_rpc_id,y=99})
assert(calls==1)
assert(not endpoint:request({x="bad"},callback))
allowed=false
assert(endpoint:request({x=5},callback,2))
now=3; endpoint:poll()
assert(calls==2 and value==nil and err=="timeout")
local id=assert(endpoint:request({x=6},callback))
assert(endpoint:cancel(id) and err=="cancelled" and not endpoint:cancel(id))
drop=true
for i=1,32 do assert(endpoint:request({x=i},function() end)) end
assert(not endpoint:request({x=1},callback))
now=40; endpoint:poll()
assert(endpoint:pendingCount()==0)
local original=client.send
client.send=function() return false,"offline" end
local requestID,why=endpoint:request({x=1},callback)
assert(requestID==nil and why=="offline" and endpoint:pendingCount()==0)
client.send=original
assert(not pcall(function() R.client(client,"bad",{imperial_rpc_id={type="number"}},response,function() return now end) end))
print("Mocked RPC correlation, authorization, timeout, cancel and capacity tests passed")
