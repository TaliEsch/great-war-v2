# W46 · private Lua tools · 16 Dec 2026
- Setup only: `tools/lint/install-lua "$TWWF_CHECK_ENV"` once before the offline gate. New leaf or owned physical 0700 directory; existing venv `bin/` OK. Requires Linux x86_64, curl, unzip, tar, zstd and flock.
- SHA-256 pins: npm StyLua 2.7.0 (`--syntax Lua51`), conda-forge selene 0.33.0, Open VSX LuaLS 3.19.4 server only. Cross-checked against npm SHA-512 and registry SHA-256 metadata.
- Focused local run (heavy claim): `bash /tmp/opencode/W46.M4BnuNE0/run` from repo root. Fresh and populated installs, version probes, clean sample, invalid Lua 5.1 syntax and undefined-global diagnostics. Unsafe paths, overwrite and wrong final digest rejected without publishing tools.
- Read-only tools for W47/W48: `/tmp/opencode/W46.M4BnuNE0/probe/bin`; set LuaLS `--logpath` and `--metapath` to private scratch. Retained pending lead confirmation.
- Tested on Ubuntu 26.04 x86_64, not hosted CI. Lead integrates setup and gate; no gameplay claim.
