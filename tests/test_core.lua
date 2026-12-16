local N=dofile("lua/imperial_net/core.lua")
local schema={name={type="string",maxLength=5},count={type="number",integer=true,min=1,max=5},flag={type="boolean",optional=true}}
assert(N.validate(schema,{name="hello",count=2,flag=false}))
for _,bad in ipairs({{}, {name="longer",count=1},{name="x",count=0/0},{name="x",count=2.5},{name="x",count=8},{name="x",count=1,extra=true}}) do
    assert(not N.validate(schema,bad))
end
local now=0
local l=N.limiter(2,2,function() return now end)
assert(l:allow("p") and l:allow("p") and not l:allow("p"))
assert(l:allow("other"))
now=0.5
assert(l:allow("p") and not l:allow("p"))
l:forget("p")
assert(l:allow("p") and l:allow("p"))
print("Networking core tests passed")

local copy=N.compileSchema(schema)
schema.name.maxLength=1
assert(N.validate(copy,{name="hello",count=2}))
assert(not N.validate(schema,{name="hello",count=2}))
for _,bad in ipairs({
    {a={type="table"}}, {a={type="string",maxLength=-1}},
    {a={type="number",min=5,max=1}}, {a={type="number",max=math.huge}},
    {a={type="boolean",integer=true}}, {a={type="string",optional=1}},
    {["bad key"]={type="string"}}, {a={type="string",typo=true}}
}) do
    assert(not pcall(function() N.compileSchema(bad) end))
end
print("Schema compilation tests passed")
