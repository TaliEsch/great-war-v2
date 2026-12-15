#!/bin/bash
# Run from repository root in one heavy claim, nice/taskset as documented.
set -eu
umask 077
d=tools/relief_alt/.private
[[ -d $d && ! -L $d && $(stat -c %a "$d") == 700 ]]
git check-ignore -q "$d/probe"
run() { python3 -B -m tools.relief_alt "$@"; }
case ${1-} in
  main)
    python3 -B -m unittest discover -s tools/relief_alt
    run traces > "$d/traces.json"
    for v in base slow deck event; do run screen 271828 "$v" > "$d/$v.json"; done
    run screen 314159 base > "$d/second.json"
    run screen 271828 base > "$d/repeat.json"
    run audit "$d"/{base,slow,deck,event,second,repeat}.json ;;
  confirm)
    run screen 161803 base > "$d/confirm.json"
    run audit "$d"/{base,second,confirm}.json ;;
  *) exit 2 ;;
esac
