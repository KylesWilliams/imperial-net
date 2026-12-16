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
