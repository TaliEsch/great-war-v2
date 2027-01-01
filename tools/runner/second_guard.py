"""Offline-only renderer. Copy 2 never starts or stops from this module."""

from pathlib import Path

from tools.runner.bridge_guard import splice
from tools.runner.guard_files import IDLE_SECONDS, PROBE_SECONDS, digest, require

CONTROL = "e1c19e90c947305e6ec7c01bdb088e1b62d43c8775ad252dd0116e0a08509916"
SERVICE = "e1c5925fa44c186a771604239fdf5cb6d42e164afd68eac2b95d144e41e5132b"

SETUP = r"""umask 077
D=$HOME/Tali/AI/GreatWar; W=$D/second_watch.py
state(){
  local s rc=0
  s=$(systemctl --user is-active "$U") || rc=$?
  case "$rc:$s" in
    0:active|0:reloading) echo OPEN;;
    3:inactive|3:failed|4:inactive|4:unknown) echo CLOSED;;
    3:activating) echo STARTING;;
    3:deactivating) echo DRAINING;;
    *) echo UNKNOWN; return 1;;
  esac
}
armed=
reject(){
  if [[ -n $armed ]]; then timeout -k 1 2 python3 -IB "$W" flush "$job" || echo 'STOP not confirmed' >&2; fi
  echo 'stop reason=operator need=current got=refusal' >&2; exit 75
}
[[ $1 = status ]] || {
  job=${!#}; [[ $job =~ ^P[1-9][0-9]*[a-z]?$ ]] || reject
}
permit(){
  local pid target
  current && up || reject
  pid=$(systemctl --user show -p MainPID --value copy2-watch.service) || reject
  [[ $pid =~ ^[1-9][0-9]*$ ]] || reject
  target=$(timeout -k 1 @PROBE@ python3 -IB "$W" screen "$job" "$pid") || {
    [[ $? = 76 ]] && exit 76
    reject
  }
  read -r d g <<<"$target" && [[ -n $d && -n $g ]] || reject
  armed=yes
}
ready(){
  local pid
  pid=$(systemctl --user show -p MainPID --value copy2-watch.service) || reject
  [[ $pid =~ ^[1-9][0-9]*$ ]] && timeout -k 1 2 python3 -IB "$W" permit "$job" "$pid" || reject
}
serial(){ exec 9<"$D/tester2" && flock -w 5 9 || reject; }
current(){
  local description
  description=$(systemctl --user show -p Description --value "$U") && [[ $description = "Copy2-$job" ]]
}
""".replace("@PROBE@", str(PROBE_SECONDS))

ARM = r"""[[ $# = 3 && $2 =~ ^(0|[1-9][0-9]?|1[01][0-9]|120)$ ]] || reject
  [[ ! -e $D/tester2/$job/operator.started && ! -L $D/tester2/$job/operator.started ]] || reject
  [[ $(state) = CLOSED ]] && timeout -k 1 @IDLE@ python3 -IB "$W" idle "$job" || reject
  serial
  [[ ! -e $D/tester2/$job/operator.started && ! -L $D/tester2/$job/operator.started ]] || reject
  [[ $(state) = CLOSED ]] && timeout -k 1 @IDLE@ python3 -IB "$W" idle "$job" locked || reject
  M=$2""".replace("@IDLE@", str(IDLE_SECONDS))

LAUNCH = r"""[[ ! -e $D/tester2/.operator.sock && ! -L $D/tester2/.operator.sock ]] || reject
  watch_limit=(); play_limit=(); notice='no play limit'
  if (( M )); then
    watch_limit=(-p RuntimeMaxSec=$((M*60+240)))
    play_limit=(-p RuntimeMaxSec=$((M*60+30)))
    notice="limit $M min"
  fi
  systemd-run --user -q --unit=copy2-watch --collect "${watch_limit[@]}" \
      -p "StandardOutput=append:$L" python3 -IB "$W" watch "$job" || reject
  for ((i=0; i<100; i++)); do
    [[ ! -S $D/tester2/.operator.sock ]] || break
    sleep .02
  done
  armed=yes; ready
  systemd-run --user -q --unit=${U%.service} --no-block --description="Copy2-$job" \
    -p BindsTo=copy2-watch.service -p After=copy2-watch.service"""

STOP = r"""[[ $# = 2 ]] || reject
  serial
  if [[ $(state) != CLOSED ]]; then
    current || reject
    case $(state) in CLOSED|DRAINING) ;; *) systemctl --user stop --no-block "$U" || reject;; esac
  fi
  exec 9>&-
  echo "stop requested; check status for drain"; exit;;"""

STATUS = r"""[[ $# = 1 ]] || reject
  state_now=$(state) || exit 75
  echo "$state_now"
  if [[ $state_now = CLOSED ]]; then
    timeout -k 1 @PROBE@ python3 -IB "$W" inventory || reject
    [[ $(state) = CLOSED ]] || reject
  else
    rc=0; n=$(pgrep -u "$UID" -fc 'gw-secon[d]|gamescop[e] |steam-link\.p[y]') || rc=$?
    [[ ( $rc = 0 && $n =~ ^[1-9][0-9]*$ ) || ( $rc = 1 && $n = 0 ) ]] || reject
    echo "programs left: $n"
  fi""".replace("@PROBE@", str(PROBE_SECONDS))

ACTIONS = r"""case $1 in
shot)
  trap 'python3 -IB "$D/run_notes.py" "$job" || echo "Check board directly; notes unavailable" >&2' EXIT
  [[ $# = 3 ]] || reject
  f=$(realpath -m -- "$2") || reject
  [[ ${f%/*} = "$D/tester2/$job" && ${f##*/} =~ ^[A-Za-z0-9_-]+\.png$ ]] || reject
  [[ ! -e $2 && ! -L $2 && ! -e $f && ! -L $f ]] || reject
  permit
  GAMESCOPE_WAYLAND_DISPLAY=$g timeout 15 /usr/games/gamescopectl screenshot "$f" >/dev/null 2>&1 || reject
  for i in 1 2 3 4 5 6; do
    sleep .7
    [[ -s $f && -f $f && ! -L $f ]] && { echo "$f"; exit; }
  done
  reject;;
move|click|rclick|zoom-in|zoom-out)
  [[ $# = 4 && $2 =~ ^[0-9]{1,4}$ && $3 =~ ^[0-9]{1,3}$ ]] && ((10#$2 < 1280 && 10#$3 < 720)) || reject
  permit
  DISPLAY=$d timeout -k 1 3 xdotool mousemove "$2" "$3" || reject
  [[ $1 != move ]] || exit 0
  sleep .4 || reject
  case $1 in click) button=1;; rclick) button=3;; zoom-in) button=4;; zoom-out) button=5;; esac
  permit
  DISPLAY=$d timeout -k 1 3 xdotool click "$button" || reject;;
key)
  [[ $# = 3 && $2 =~ ^[a-zA-Z0-9_]+$ ]] || reject
  permit
  DISPLAY=$d timeout -k 1 3 xdotool key "$2" || reject;;
*) reject;; esac
"""


def controls(data):
    require(digest(data) == CONTROL)
    lines = data.decode().splitlines(keepends=True)
    launch = "systemd-run --user -q --unit=${U%.service}"
    changes = [
        (
            lines[1],
            "# Copy 2: append RUN to start MINUTES, stop, shot, move, click, rclick, zoom-in/out and key.\n",
        ),
        (lines[3], lines[3] + SETUP),
        ("M=${2:-15}", ARM),
        ("M >= 1 && M <= 120", "M >= 0 && M <= 120"),
        ("minutes 1 to 120", "minutes 0 to 120"),
        (" -p RuntimeMaxSec=$((M*60+30)) bash", ' "${play_limit[@]}" bash'),
        ("started, limit $M min", "started, $notice"),
        (launch, LAUNCH),
        ("copy2-run.sh $M", 'copy2-run.sh "$M" "$job" && exec 9>&-'),
        ('echo "start failed, try once more"; exit 1;', "reject;"),
        (lines[7], "stop) " + STOP + "\n"),
        (lines[8].split("; free -m")[0], "status) " + STATUS),
        (lines[9], "current && up || reject\n"),
        (lines[10], ""),
        ("".join(lines[11:]), ACTIONS),
    ]
    return splice(data.decode(), changes).encode()


def guarded_service(service):
    require(digest(service) == SERVICE)
    lines = service.decode().splitlines(keepends=True)
    # Keep the risk diagnostic. In play the independent monitor times heat continuously, not by sample count.
    before = """watching(){
  local pid
  pid=$(systemctl --user show -p MainPID --value copy2-watch.service) || exit 75
  [[ $pid =~ ^[1-9][0-9]*$ ]] || exit 75
  timeout -k 1 2 python3 -IB "$HOME/Tali/AI/GreatWar/second_watch.py" permit "$2" "$pid" || exit 75
}
watching "$@"
"""
    changes = [
        (
            lines[1],
            "# Copy 2 only. Monitor owns thermal limits; keep memory and explicit positive time caps here.\n",
        ),
        (
            "  elif (( m < 700 ));",
            '  else memory_risk "$m" "$s" "$p"; fi; }\nmemory_risk() { local m=$1 s=$2 p=$3; if (( m < 700 ));',
        ),
        ("LIM=${1:-15}", before + "LIM=${1:-15}"),
        ("rm -f ~/setup/gw-second.env;", "umask 077; rm -f ~/setup/gw-second.env || exit 75;"),
        (lines[12].split("read -r m s")[0], '  watching "$@"; '),
        ('w=$(risk "$t" "$m" "$s" "$p")', 'w=$(memory_risk "$m" "$s" "$p")'),
        ("(( $(date +%s) - t0 > LIM*60 ))", "(( LIM && $(date +%s) - t0 > LIM*60 ))"),
        (lines[15], "  # Five consecutive memory readings. A brief dip does not stop play.\n"),
    ]
    return splice(service.decode(), changes).encode()


def render(control, service):
    return {
        "copy2-run.sh": guarded_service(service),
        "copy2.sh": controls(control),
        "second_watch.py": Path(__file__).with_name("second_watch.py").read_bytes(),
    }
