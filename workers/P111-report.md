# P111 · 20 Dec 2026 · ordinary autosave control

- One isolated RESUMED offline 30-minute `--mod` launch, build 17044257, [original token seal](P111-contract.md) checked 45/45 (43 mod), no link or fixture.
- Runner 18–28: client #1 17:39:54 UTC front yes, 17:40:00 no. I stopped immediately at +6 rather than allowing the remaining four seconds for a startup transition. Recovery unknown.
- No input or game frames. Notice and Loaded state unobserved; no activation, restart, setup or server watch arming. No normal exit. Operator STOP acknowledged, shutdown 75, client exited 17:40:02 (31).
- Runner 91–101: drain, 77.125°C peak, removal and restoration confirmed. Manifest exact 66/66, UTC 17:39:46.018–17:41:06.624.
- InstanceServerLog_Client0:199714 and LogFile_0:91 token startup 17:39:56.374/.690; both Mod logs 47/74 catalogued Lua/XML, server 200145 read XML 17:39:57.300. Not script execution.
- InstanceServerErrorLog_Client0:1082–83 two APFINFO misses 17:39:57.304/.315; client zero, InstanceErrorLog_16000 no current entries. No ClickScript, Lua error or runtime assertion observed.
- Archive-add diagnostics server 30/client 31 (incl. Patch_SFX at 416); offline both, client API success 188, no current missing texture records. Display and controls unobserved.
- No Allied start, AI or token Lua open, P107 receipts, save request, server Save, completion or disconnect observed. Autosave remains untested; allow the agreed passive startup window in any separately released control.
