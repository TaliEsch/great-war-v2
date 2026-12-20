# W90 · load-only Deep Front check

[P103b](../docs/tests/E93.md) switched fields but lost the opponent. Before another change, check that only the intended server can load and release the module without changing play.

- [Step 0](../engine/README.md): 17 system forwards, exact 17044257 pin and private marker, one host/module ABI query and release, zero hooks.
- [Offline test](../tools/engine/README.md): strict C++ gate, PE checks, isolated headless Wine fake. Production rejected the fake; temporary test pin exercised both normal and uppercase requests and exact two-line evidence.
- Wrong process, directory, same-size digest mismatch and absent/malformed markers stayed silent. Missing libraries or wrong module API did not claim shutdown.
- Not game evidence. Lead still needs guard review, actual forwarding and activation, independent clean game exit and byte-identical restore evidence. PR held for lead.
