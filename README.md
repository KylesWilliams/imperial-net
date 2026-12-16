# Imperial Net

[![CI](https://github.com/KylesWilliams/imperial-net/actions/workflows/tests.yml/badge.svg)](https://github.com/KylesWilliams/imperial-net/actions)

**v0.4.0 development preview · MIT · GLua**

Opt-in client-to-server JSON messages with flat typed fields, a 4096-byte payload limit, per-player global and per-channel token buckets and mandatory application authorization.

Copy to garrysmod/addons/imperial-net. Register on the server:

```lua
ImperialNet.register("example", {text={type="string",maxLength=64}},
    function(ply, payload) return ply:IsAdmin() end,
    function(ply, payload) print("Example received") end)
```

Call on an authorized client: `ImperialNet.send("example", {text="hello"})`.

All client payloads remain untrusted. The authorizer must enforce permissions, ownership and state constraints for every action. Only fixed developer-defined channels are supported. No compression, encryption or automatic trust is provided. Rate limits mitigate some application-level abuse but are not DDoS protection. Do not use this unverified preview for production-sensitive actions.

Run `lua5.1 tests/test_core.lua`. Tests cover pure validation and token buckets; engine net framing, malformed traffic and dedicated-server behavior still require game testing. CI configured. No private server files included.

## Schema hardening

Registration validates and copies schema definitions using `ImperialNet.compileSchema(schema)`. Schemas accept up to 64 identifier-style fields of type string, number or boolean; invalid option types, unknown options, contradictory ranges and non-finite bounds are rejected before registering a channel. Mutating the original schema later does not modify the registered channel. This is defensive validation, not an audit or proof of transport security. A bounded RPC helper is available below.

## Server-to-client unicast

Server:
```lua
local schema = {value={type="number",integer=true,min=0,max=100}}
ImperialNet.registerOutbound("progress", schema, function(ply, data)
    return ply:IsAdmin() -- Example only: enforce your own access rules.
end)
-- When ready, for one explicitly chosen player:
ImperialNet.sendTo("progress", ply, {value=25})
```
Client (register once before sending):
```lua
ImperialNet.listen("progress", {value={type="number",integer=true,min=0,max=100}},
    function(data) print(data.value) end)
```
The server validates payload and recipient permissions before sending, with a per-recipient token bucket (20/s, burst 30). No broadcast API is provided. Separate outbound network IDs reserve the prefix `s2c_` for transport internals; rename any older inbound channel using that prefix. Do not transmit confidential information or trust the client to enforce game-state changes. Mocked transport tests cover framing, direction, authorization and throttling; live engine testing remains required.

## Request/response (RPC preview)

Server-side trusted initialization:
```lua
local request = {x={type="number",min=0,max=100}}
local response = {y={type="number",min=0,max=200}}
ImperialNet.registerRPC("double", request, response,
    function(ply, data) return ply:IsAdmin() end,
    function(ply, data) return ply:IsAdmin() end,
    function(ply, data) return {y=data.x*2} end)
```

Client-side initialization and use:
```lua
local endpoint = ImperialNet.rpcClient("double",
    {x={type="number",min=0,max=100}},
    {y={type="number",min=0,max=200}})
local id, err = endpoint:request({x=20}, function(result, why)
    if result then print(result.y) else print(why) end
end, 5)
```

A client endpoint permits 32 pending requests, with 1–30 second timeouts, cancellation by ID and a pendingCount() method. Up to 64 client endpoints can be registered. Request IDs correlate replies only; they are not credentials or replay protection. Reserve names beginning with rpc_ for this helper and the imperial_rpc_id field for its envelope. Each body schema allows at most 63 fields. Handlers are synchronous, and invalid or unauthorized requests/responses may simply time out. Cancellation or timeout does not undo server operations; there are no automatic retries or exactly-once guarantees. Implement your own authorization, ownership, state validation and idempotency for any sensitive or mutating operation. Register once during initialization. The helper uses the existing bounded transport and recipient authorizer. Tests use mock APIs; real GLua integration is still unverified.
