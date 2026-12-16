# Nightly mutation · report only

## Interface
- Lead setup from the reviewed master root, user session, fresh private destination, under a heavy claim. Never install from a PR or while running. The last line activates the timer **only when approved**.
```bash
set -euo pipefail; umask 077
app=$HOME/.local/lib/twwf-mutation; units=$HOME/.config/systemd/user
mkdir -p "$HOME/.local/lib" "$units"; mkdir "$app"
git archive refs/heads/master tools/lint/{nightly.py,mutation.py,mutation_scope.py,nightly-mutation.{service,timer}} tools/twwf/{__init__,thermal}.py | tar -xC "$app"
uv venv --python /usr/bin/python3 "$app/venv"
uv pip install --python "$app/venv/bin/python" mutmut==3.4.0 libcst==1.9.0 Pillow==12.1.1
install -m700 work/checks/usr/bin/lua5.1 "$app/venv/bin/"
install -m600 "$app"/tools/lint/nightly-mutation.{service,timer} "$units/"
systemd-analyze --user verify "$units"/nightly-mutation.{service,timer}
systemctl --user daemon-reload; systemctl --user enable --now nightly-mutation.timer
```
- Needs Linux user namespaces, seccomp, procfs, `pgrep`, `prlimit`, Git and the check environment's Lua. No system or runner changes.
- `tools.twwf.tests.test_mutation` uses only synthetic controls and stdlib; CI never imports mutmut or runs project mutations.

## Invariants
- User-manager startup catches interruptions. Persistent local 03:00 wake, 04:00 DST backup; duplicate wakes are inert. First launch seeds the latest due date. Each later date gets a queued JSON even while waiting; resume oldest first, including offline dates.
- Pin local master **at execution**. Read only named regular blobs; first run covers Core/Store/Util comparisons and validation/variant operator swaps (excluding `|` unions). Later runs only added/replaced lines since the last complete or no-change revision.
- Serial `front_memory.lua` and `test_variant` replays require clean baselines. Each gets 30 CPU seconds. A mutant hitting that limit counts as tested (`timed_out`, not a survivor); continue. Baseline or nightly timeout and other errors retain the watermark for retry.
- Observe `/proc/locks`, marker, game processes and Tctl. Wait or stop only the mutation group; resume after clearance. No morning deadline. Two monotonic active hours; crash restarts from scratch with remaining budget, conservatively reserving up to six seconds in flight.

## Side effects
- Network denied in service; private temporary export and home for replays. No checkout, game, editor, profile or shared cache writes.
- `$XDG_STATE_HOME/twwf-mutation/` (normally `~/.local/state/twwf-mutation/`): keep cursor and `YYYY-MM-DD.json` together. Inspect up to 20 survivor locations at `revision`; add discriminating assertions or explain equivalent edits. Not a score gate or game evidence.
