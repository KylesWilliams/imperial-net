local N={}
N.version="0.2.0"
-- Validate and copy developer schemas once at registration.
function N.compileSchema(schema)
    assert(type(schema)=="table","schema must be a table")
    local copy,count={},0
    local function finite(v) return type(v)=="number" and v==v and math.abs(v)~=math.huge end
    local allowed={type=true,optional=true,maxLength=true,integer=true,min=true,max=true}
    for field,rule in pairs(schema) do
        count=count+1
        assert(count<=64 and type(field)=="string" and #field<=64 and field:match("^[%a_][%w_]*$"),"invalid schema field")
        assert(type(rule)=="table","invalid field rule")
        assert(rule.type=="string" or rule.type=="number" or rule.type=="boolean","unsupported field type")
        for k in pairs(rule) do assert(allowed[k],"unknown rule option") end
        assert(rule.optional==nil or type(rule.optional)=="boolean","invalid optional flag")
        if rule.maxLength~=nil then
            assert(rule.type=="string" and finite(rule.maxLength) and rule.maxLength>=0 and rule.maxLength<=4096 and rule.maxLength%1==0,"invalid string length")
        end
        if rule.integer~=nil then assert(rule.type=="number" and type(rule.integer)=="boolean","invalid integer flag") end
        if rule.min~=nil then assert(rule.type=="number" and finite(rule.min),"invalid minimum") end
        if rule.max~=nil then assert(rule.type=="number" and finite(rule.max),"invalid maximum") end
        assert(rule.min==nil or rule.max==nil or rule.min<=rule.max,"invalid numeric range")
        local item={}
        for k,v in pairs(rule) do item[k]=v end
        copy[field]=item
    end
    return copy
end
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
