-- Bounded synchronous-handler request/response helper over explicit channels.
local R={}
local idField="imperial_rpc_id"
local function schemas(N,schema)
    local body=N.compileSchema(schema)
    assert(body[idField]==nil,"reserved RPC field")
    local wire={}
    for k,v in pairs(body) do wire[k]=v end
    wire[idField]={type="number",integer=true,min=1,max=2147483647}
    return body,N.compileSchema(wire)
end
local function bodyOf(payload)
    local body={}
    for k,v in pairs(payload) do if k~=idField then body[k]=v end end
    return body
end
local function withID(payload,id)
    local wire={}
    for k,v in pairs(payload) do wire[k]=v end
    wire[idField]=id
    return wire
end
local function channel(name)
    assert(type(name)=="string" and #name<=44 and name:match("^[a-z][a-z0-9_]*$"),"invalid RPC name")
    return "rpc_"..name
end
function R.server(N,name,requestSchema,responseSchema,authorize,canReply,handler)
    assert(type(authorize)=="function" and type(canReply)=="function" and type(handler)=="function","RPC requires authorization, recipient authorization and handler")
    local id=channel(name)
    local _,requestWire=schemas(N,requestSchema)
    local responseBody,responseWire=schemas(N,responseSchema)
    N.registerOutbound(id,responseWire,function(ply,payload) return canReply(ply,bodyOf(payload))==true end)
    N.register(id,requestWire,function(ply,payload)
        return authorize(ply,bodyOf(payload))==true
    end,function(ply,payload)
        local result=handler(ply,bodyOf(payload))
        if not N.validate(responseBody,result) then return end
        N.sendTo(id,ply,withID(result,payload[idField]))
    end)
end
function R.client(N,name,requestSchema,responseSchema,clock,onError)
    assert(type(clock)=="function","clock required")
    local id=channel(name)
    local requestBody,_=schemas(N,requestSchema)
    local _,responseWire=schemas(N,responseSchema)
    local pending={}
    local count,sequence=0,0
    local endpoint={}
    local function finish(number,value,err)
        local entry=pending[number]
        if not entry then return false end
        pending[number]=nil
        count=count-1
        local ok=pcall(entry.callback,value,err)
        if not ok and onError then pcall(onError,"RPC callback failed") end
        return true
    end
    N.listen(id,responseWire,function(payload)
        local number=payload[idField]
        local entry=pending[number]
        if not entry then return end
        if clock()>=entry.deadline then finish(number,nil,"timeout"); return end
        finish(number,bodyOf(payload),nil)
    end)
    function endpoint:poll()
        local now=clock()
        local expired={}
        for number,entry in pairs(pending) do
            if now>=entry.deadline then expired[#expired+1]=number end
        end
        for _,number in ipairs(expired) do finish(number,nil,"timeout") end
    end
    function endpoint:request(payload,callback,timeout)
        assert(type(callback)=="function","callback required")
        timeout=timeout or 5
        assert(type(timeout)=="number" and timeout==timeout and timeout>=1 and timeout<=30,"timeout must be 1-30 seconds")
        local valid,why=N.validate(requestBody,payload)
        if not valid then return nil,why end
        if count>=32 then return nil,"too many pending requests" end
        -- Never recycle identifiers during an endpoint lifetime.
        if sequence>=2147483647 then return nil,"request ID exhausted" end
        sequence=sequence+1
        local number=sequence
        pending[number]={deadline=clock()+timeout,callback=callback}
        count=count+1
        local ok,sent,err=pcall(N.send,id,withID(payload,number))
        if not ok or not sent then
            if pending[number] then pending[number]=nil; count=count-1 end
            return nil,ok and (err or "send failed") or "send failed"
        end
        return number
    end
    function endpoint:cancel(number) return finish(number,nil,"cancelled") end
    function endpoint:pendingCount() return count end
    return endpoint
end
return R
