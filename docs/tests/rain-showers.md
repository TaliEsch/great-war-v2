# Rain in showers · private skirmish trial

Will a player see a shower pass, the sky clear and rain return during a wet battle?
[Tali approved a trial](../../OWNER-DECISIONS.md#active-rules), not a change to aircraft or mud.

## What changes

[The builder](../../tools/twwf/rain_showers_test.py) checks the installed weather file against build
17044257. In the private copy it replaces only the phases of `Rain_Constant`. The seven phases come
from `Rain_Random`, in order, with lightning set to zero. The steady-rain emitter stays. The other
five scenarios, including `Rain_Constant_NoFog`, keep the same XML values. The archive contains
only the manager entry, tile, empty registration and `Data/XML/WeatherScenarios.xml`.
It does not change the normal player archive.

The phase durations are 10 seconds clear, 5 rising, 90 wet, 10 easing, 50 clear, 10 wet and
40 clear. These are settings, not a prediction of shutter times. The game may start the effect
before Begin, interpolate between phases or choose a different scenario.

## One visit

1. Seal `python3 -B -m tools.finish --TEST rain-showers` on the reviewed squash. Only after
   clearance, verify **V2_TEST rain-showers** alone and its Loaded state on the disposable copy.
2. Choose Spring on River and Fields, Late War, in a local stock skirmish. Show the lobby.
   In build 17044257 the field inherits the same weather script as the earlier war version.
   Running its `Check_Weather` with the [lobby controls](../../tools/lua/lobby.lua) gave rain and
   summer ground on all 16 Spring cases (`map_weather_index=0`) out of 64 cases. The script sets
   the rain penalties for both sides but does not identify the native scenario by name. The stock
   Late War field (`FAR_30x22_MAP_01_1918`) lists `Rain_Constant` as its only rain scenario.
   That is why we chose this field. It does not prove what the engine selected in the match.
3. At normal speed, keep one readable view over dark ground through a wet spell, a lull and a
   second shower. Record clock times and separate original pictures. Look for streaks against the
   same background, not fog, shadows or the rain icon. Stop after four minutes of observation.
4. Exit normally. On error follow the [stop rule](../../docs/rules/run-game-test.md), never click
   through it. Do not restart for a better draw.

## What counts

Check that the archive loaded without XML errors. Require visible rain, a clear lull and renewed
rain, with no observed flash. If precipitation is indistinct or stays steady, leave the result open.
Even a clear sequence shows only what the player saw. Unchanged `Rain_Random` can also produce
showers. Without a separate record of which scenario ran, do not credit the override for the change.
A pause in the rain is not proof that aircraft can fly again. Seasonal penalties still come from
the battle script. Snow and clear scenarios are checked offline, not by a second launch.

## P248a · River and Fields, 29 December

Rain was visible. The reviewers disagreed on whether it stopped. The four-file trial on
`4b749158` loaded alone. The game opened the weather override on a late-war Spring skirmish
with Allied and Central infantry. It reported no XML or Lua errors and closed normally.

From one fixed rear view at 1280×720, the dark barn roof gave the clearest contrast.
Gemini and Flags saw streaks in pair 02, none in pairs 03 and 04, then streaks again in
05–08. The Coordinator saw rain too, but did not find a sustained dry spell established.
The four quiet samples span 20.23 seconds, with a 16.77-second gap. None of the reviewers
saw lightning in the samples.

Both pictures in pair 03 already showed 18:42, before troops appeared near headquarters
in 04. The display stayed there while troops moved and the position fell. The game logged active play
and advancing simulation time. We do not know why the display stopped.
The four-minute window covers 20 live pictures, separate from deployment. Both pictures in
pair 10 fell outside it. The second showed the rout screen. Exclude both.

The field lists `Rain_Constant` as its only rain slot, but the game did not name the active
scenario. We cannot distinguish these showers from stock weather. No repeat or player change.
