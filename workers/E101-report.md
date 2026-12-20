# E101 · 20 Dec 2026

[P111 independent review](../docs/tests/E101.md) at report `11cf256`: **FAIL before measurement**. Startup focus changed at +6 s; operator stopped before the ten-second allowance elapsed. No campaign or normal exit.
Verified 66/66, STOP acknowledgement and cleanup. Save message registration is not a request or write. No server failure demonstrated, no storage or promotion credit.

[P111b independent review](../docs/tests/E101.md#p111b--server-crash-during-the-first-autosave) at `a7d7c78`: **FAIL during first autosave without the link**. Client event preceded server object saves, filesystem assertion and server access violation. No completed write demonstrated.
Watch caught the loss during Continue; replay halted before handoff. No post-stop input or frame. Verified 66/66 and guarded cleanup, not normal exit.
No conclusion about the payload, size limit or persistence. Isolate the payload before any further storage claim. No promotion.
