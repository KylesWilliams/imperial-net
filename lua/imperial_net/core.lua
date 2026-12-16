local N={}
N.version="0.1.0"
function N.validate(schema, payload)
    if type(schema)~="table" or type(payload)~="table" then return false,"expected object" end
    for name in pairs(payload) do
        if schema[name]==nil then return false,"unknown field" end
    end
    for name,rule in pairs(schema) do
        local value=payload[name]
        if value==nil then
            if not rule.optional then return false,"missing field" end
        elseif type(value)~=rule.type then return false,"invalid field type"
        elseif rule.type=="string" then
            if #value>(rule.maxLength or 256) then return false,"string too long" end
        elseif rule.type=="number" then
            if value~=value or value==math.huge or value==-math.huge then return false,"non-finite number" end
            if rule.integer and value%1~=0 then return false,"expected integer" end
            if rule.min and value<rule.min then return false,"below minimum" end
            if rule.max and value>rule.max then return false,"above maximum" end
        elseif rule.type~="boolean" then return false,"unsupported type" end
    end
    return true
end
function N.limiter(rate, burst, clock)
    assert(type(rate)=="number" and rate>0 and type(burst)=="number" and burst>=1)
    clock=clock or os.clock
    local states={}
    local limiter={}
    function limiter:allow(key)
        local now=clock()
        local s=states[key] or {tokens=burst,last=now}
        s.tokens=math.min(burst,s.tokens+math.max(0,now-s.last)*rate)
        s.last=now
        states[key]=s
        if s.tokens<1 then return false end
        s.tokens=s.tokens-1
        return true
    end
    function limiter:forget(key) states[key]=nil end
    return limiter
end
return N
