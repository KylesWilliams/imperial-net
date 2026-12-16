# Imperial Net

[![CI](https://github.com/KylesWilliams/imperial-net/actions/workflows/tests.yml/badge.svg)](https://github.com/KylesWilliams/imperial-net/actions)

**v0.2.0 development preview · MIT · GLua**

Opt-in client-to-server JSON messages with flat typed fields, a 4096-byte payload limit, per-player global and per-channel token buckets and mandatory application authorization.

Copy to garrysmod/addons/imperial-net. Register on the server:

```lua
ImperialNet.register("example", {text={type="string",maxLength=64}},
    function(ply, payload) return ply:IsAdmin() end,
    function(ply, payload) print("Example received") end)
```

Call on an authorized client: `ImperialNet.send("example", {text="hello"})`.

All client payloads remain untrusted. The authorizer must enforce permissions, ownership and state constraints for every action. Only fixed developer-defined channels are supported. No RPC, server-to-client transport, compression, encryption or automatic trust is provided. Rate limits mitigate some application-level abuse but are not DDoS protection. Do not use this unverified preview for production-sensitive actions.

Run `lua5.1 tests/test_core.lua`. Tests cover pure validation and token buckets; engine net framing, malformed traffic and dedicated-server behavior still require game testing. CI configured. No private server files included.

## Schema hardening

Registration validates and copies schema definitions using `ImperialNet.compileSchema(schema)`. Schemas accept up to 64 identifier-style fields of type string, number or boolean; invalid option types, unknown options, contradictory ranges and non-finite bounds are rejected before registering a channel. Mutating the original schema later does not modify the registered channel. This is defensive validation, not an audit or proof of transport security. RPC and server-to-client transport remain future work.
