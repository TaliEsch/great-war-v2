"""XML-grounded MG, mortar, sniper, and trench-gun combat rules for the tactical simulator.

Fixes the missing real-battlefield weapon physics when wrapping `sim.attack.BattlefieldWorld`:
- Machine guns: real firing arcs (120 deg spur with 180 deg connector flip, 120 deg turret
  MaxRotationAngle=60, 360 deg fort), flat EffectiveRangeFraction=1.0, AutoWeapons_1 (+25%),
  friendly spotting, smoke/prone/African cover, IsInBrush exclusion, and no invented MG suppression.
- Mortars: 360 deg indirect fire (500-5000 u German & Concrete / 500-4400 u Stokes), 8 s volley
  cycle, IndirectWeapon_2 (50/30x), IsInBrush exclusion, 6 s AoE suppression excluding HQ/Bunker,
  and `mortar_volley` trace events.
- Snipers: entrenched Elite infantry with `TECH_INFCOM_SniperTraining` (10000 u anti-infantry,
  4000 u anti-tank rifle, 10 s cycle, 2.5 s arming delay, 12 HP assault cap, InSmoke cover),
  smoke & terrain LOS, `sniper_shot` events.
- Trench guns: direct-fire fort/field cannons (2400 u / 4000 u, 360 deg / 140 deg arc) with
  `trench_gun_fire` trace events.
"""

from __future__ import annotations

import math
from typing import Any

if __package__:
    from . import earthworks, firing_arcs, sim_truth, tech_levels
else:
    import earthworks
    import firing_arcs
    import sim_truth
    import tech_levels

SNIPER_TECH = tech_levels.SNIPER_TECH
MASK_SUPPRESS_EPS_S = 1e-3

SPUR_MG_RANGE = 4000.0
SPUR_MG_DPS = 13.5
FORT_MG_DPS = 15.0
FORT_CANNON_RANGE = 2400.0
FORT_CANNON_DPS = 40.0
FIELD_CANNON_RANGE = 4000.0
FIELD_CANNON_DPS = 28.0
FORT_SELF_REVEAL_RANGE = 4800.0

SPUR_MG_HALF_ARC_DEG = 60.0  # Trench_Spur_MG_*.xml FireArcDegrees=120 / MaxRotationAngle=60
TURRET_MG_HALF_ARC_DEG = 60.0  # Turret_MG_*.xml MaxRotationAngle=60 (+/-60 deg = 120 deg sweep)
FIELD_CANNON_HALF_ARC_DEG = 70.0  # Light field / trench gun FireArcDegrees=140
FULL_CIRCLE_HALF_ARC_DEG = 180.0

MG_EVENT_INTERVAL_S = 4.0
AUTO_WEAPONS_1_TECH = "TECH_TWAR_AutoWeapons_1"
AUTO_WEAPONS_1_MULT = 1.25
INDIRECT_WEAPON_2_TECH = "TECH_TWAR_IndirectWeapon_2"
INDIRECT_WEAPON_2_MULT = 50.0 / 30.0
GAS_SPUR_MULT = 0.50

MORTAR_MIN_RANGE = 500.0
MORTAR_GERMAN_MAX_RANGE = 5000.0
MORTAR_STOKES_MAX_RANGE = 4400.0
MORTAR_BASE_DPS = 6.67
MORTAR_VOLLEY_CYCLE_S = 8.0
MORTAR_SUPPRESS_DURATION_S = 6.0
MORTAR_SUPPRESS_RADIUS = 300.0

SNIPER_INF_RANGE = 10000.0
SNIPER_INF_DAMAGE = 15.0
SNIPER_TANK_RANGE = 4000.0
SNIPER_TANK_DAMAGE = 30.0
SNIPER_PULSE_S = 10.0
SNIPER_ARM_DELAY_S = 2.5
SOLDIER_HP_ASSAULT = 12.0
SOLDIER_HP_ELITE = 6.0
SOLDIER_HP_CONSCRIPT = 3.0
SOLDIER_HP_REGULAR = 4.0
ASSAULT_INFANTRY_TOKENS = ("RAIDER", "GRENADIER", "FLAMETHROWER", "STORMTROOPER")

OVERRUN_ENEMY_RADIUS = 260.0
OVERRUN_FRIENDLY_RADIUS = 450.0
ELITE_QUOTA_PER_SIDE = 2
PREFERRED_RPS_THRESHOLD = 0.5

TURRET_MATCH = earthworks.TURRET_TOKENS
AA_MATCH = ("ANTIAIR", "ANTI_AIR", "SPUR_AA")


def is_sniper_elite(obj_type: str) -> bool:
    """Return True for Elite infantry companies carrying the sniper training ability."""
    kind = str(obj_type).upper()
    return "INFANTRY" in kind and "ELITE" in kind


def elite_type_for_company(obj_type: str, faction: str) -> str:
    """Map a regular infantry company type to its faction's matching Elite infantry company."""
    kind = str(obj_type).upper()
    if "GERMAN" in kind or faction == "Faction2":
        return "COMPANY_INFANTRY_GERMAN_ELITE"
    if "FRENCH" in kind:
        return "COMPANY_INFANTRY_FRENCH_ELITE"
    if "AMERICAN" in kind:
        return "COMPANY_INFANTRY_AMERICAN_ELITE"
    return "COMPANY_INFANTRY_BRITISH_ELITE"


def ensure_sniper_elites(
    world: Any,
    players: Any,
    *,
    quota: int = ELITE_QUOTA_PER_SIDE,
    promoted_counts: dict[int, int] | None = None,
) -> list[int]:
    """Promote up to `quota` regular infantry companies per sniper-unlocked side (never refilling losses)."""
    promoted: list[int] = []
    counts = promoted_counts if promoted_counts is not None else {}
    for player in players:
        if SNIPER_TECH not in getattr(player, "states", ()):
            continue
        comps = [
            o
            for o in world.objects.values()
            if o.valid
            and o.owner_id == player.id
            and o.classification == "Company"
            and not o.is_tank
            and not o.is_artillery
            and not o.is_aircraft
            and not o.is_stormtrooper
            and not o.is_pioneer
            and "INFANTRY" in o.obj_type.upper()
        ]
        existing = sum(1 for c in comps if is_sniper_elite(c.obj_type))
        used = max(existing, counts.get(player.id, 0))
        need = max(0, quota - used)
        if need <= 0:
            counts[player.id] = used
            continue
        regulars = [c for c in comps if not is_sniper_elite(c.obj_type)]
        regulars.sort(key=lambda c: (0 if c.occupied_trench_id is not None else 1, abs(c.y), c.id))
        for comp in regulars[:need]:
            comp.obj_type = elite_type_for_company(comp.obj_type, comp.faction)
            comp.states.add("AllowSniper")
            promoted.append(comp.id)
            used += 1
        counts[player.id] = used
    if promoted:
        sim_truth.invalidate_observer_cache(world)
    return promoted


def ensure_trench_guns(world: Any, players: Any, hqs: Any) -> list[int]:
    """Explicit fort-map fixture helper adding one AT cannon per side when absent (unused on normal field maps)."""
    added: list[int] = []
    for player, hq in zip(players, hqs, strict=False):
        has_gun = any(
            o.valid
            and o.owner_id == player.id
            and (getattr(o, "is_at_turret", False) or "CANNON" in o.obj_type.upper())
            for o in world.objects.values()
        )
        if has_gun:
            continue
        flags = [
            o
            for o in world.objects.values()
            if o.valid and "CapturePoint" in o.states and o.capture_owning_team == player.team_id
        ]
        anchor = min(flags, key=lambda o: (abs(o.x), o.id)) if flags else hq
        direction = -1.0 if hq.y > 0.0 else 1.0
        facing = 270.0 if direction < 0.0 else 90.0
        kind = "TURRET_FORT_CANNON_ALLIES" if player.faction == "Faction1" else "TURRET_FORT_CANNON_GERMAN"
        gun = world.add_turret(
            name=f"{kind}_{player.id}",
            obj_type=kind,
            owner_id=player.id,
            x=anchor.x + 420.0,
            y=anchor.y + direction * 260.0,
        )
        gun.facing = facing
        gun.states.add("SuppressionImmune")
        added.append(gun.id)
    return added


def weapon_fire_bearing_deg(obj: Any) -> float:
    """Return the weapon's true centre-of-fire bearing in standard math degrees (0=+X, 90=+Y, 270=-Y).

    Stock `Trench_Spur_MG_*.xml` defines the connector at 0 deg and occupation/muzzle at -180 deg,
    so template `Facing` points into the trench and the gun fires along `(facing + 180) % 360`.
    """
    facing = float(getattr(obj, "facing", 0.0)) % 360.0
    if "SPUR_MG" in str(obj.obj_type).upper():
        return (facing + 180.0) % 360.0
    return facing


def weapon_half_arc_deg(obj: Any) -> float:
    """Return XML half-arc in degrees for fixed MG spurs, turrets, mortars, and trench cannons."""
    kind = str(obj.obj_type).upper()
    if "SPUR_MORTAR" in kind or "TURRET_FORT_" in kind:
        return FULL_CIRCLE_HALF_ARC_DEG
    if "SPUR_MG" in kind:
        return SPUR_MG_HALF_ARC_DEG
    if "TURRET_MG" in kind:
        return TURRET_MG_HALF_ARC_DEG
    if "CANNON" in kind or "FIELD_GUN" in kind:
        return FIELD_CANNON_HALF_ARC_DEG
    return FULL_CIRCLE_HALF_ARC_DEG


def in_firing_arc(obj: Any, target_x: float, target_y: float) -> bool:
    """Check whether `(target_x, target_y)` lies inside `obj`'s real firing arc."""
    half_arc = weapon_half_arc_deg(obj)
    if half_arc >= FULL_CIRCLE_HALF_ARC_DEG:
        return True
    dx = float(target_x) - float(obj.x)
    dy = float(target_y) - float(obj.y)
    if dx * dx + dy * dy <= 1.0:
        return True
    bearing = math.degrees(math.atan2(dy, dx)) % 360.0
    centre = weapon_fire_bearing_deg(obj)
    delta = abs(((bearing - centre + 180.0) % 360.0) - 180.0)
    return delta <= half_arc + 1e-6


def is_turret_object(obj: Any) -> bool:
    kind = str(obj.obj_type).upper()
    if not obj.valid or getattr(obj, "is_mortar_spur", False) or getattr(obj, "is_aa_spur", False):
        return False
    if any(tok in kind for tok in AA_MATCH):
        return False
    return bool(getattr(obj, "is_turret", False) or any(tok in kind for tok in TURRET_MATCH))


def is_mortar_object(obj: Any) -> bool:
    return bool(obj.valid and (getattr(obj, "is_mortar_spur", False) or "SPUR_MORTAR" in str(obj.obj_type).upper()))


def is_spur_crewed(obj: Any, companies: list[Any]) -> bool:
    """Return False when enemy infantry overrun a spur with no nearby friendly defenders."""
    r_enemy2 = OVERRUN_ENEMY_RADIUS * OVERRUN_ENEMY_RADIUS
    r_friend2 = OVERRUN_FRIENDLY_RADIUS * OVERRUN_FRIENDLY_RADIUS
    enemy_near = False
    friend_near = False
    for comp in companies:
        if not comp.valid or comp.is_artillery or comp.is_aircraft:
            continue
        d2 = (comp.x - obj.x) ** 2 + (comp.y - obj.y) ** 2
        if comp.team_id != obj.team_id and not comp.is_tank and d2 <= r_enemy2:
            enemy_near = True
        elif comp.team_id == obj.team_id and d2 <= r_friend2:
            friend_near = True
    overrun = enemy_near and not friend_near
    if overrun:
        obj.states.add("SpurOverrun")
    else:
        obj.states.discard("SpurOverrun")
    return not overrun


def _has_direct_los(world: Any, los_fn: Any, src: Any, tgt: Any) -> bool:
    smoke_fn = getattr(world, "_smoke_los_raw", world.is_los_blocked_by_smoke)
    if getattr(world, "_smoke_zones", None) and smoke_fn(src.x, src.y, tgt.x, tgt.y):
        return False
    return los_fn is None or bool(los_fn(src, tgt))


def _can_spot_target(world: Any, src: Any, tgt: Any, *, self_reveal: float = 0.0) -> bool:
    if getattr(world, "always_visible", False):
        return True
    if self_reveal > 0.0:
        d2 = (tgt.x - src.x) ** 2 + (tgt.y - src.y) ** 2
        if d2 <= self_reveal * self_reveal:
            return True
    if src.owner_id is None:
        return True
    return bool(world.can_see_position(src.owner_id, tgt.x, tgt.y))


def _in_bunker_or_hq(comp: Any, objects: dict[int, Any]) -> bool:
    tid = getattr(comp, "occupied_trench_id", None)
    if tid is None:
        return False
    tr = objects.get(tid)
    if tr is None:
        return False
    return "HQ" in tr.states or "BUNKER" in str(tr.obj_type).upper()


def _rps(world: Any, damage_type: str, damage_group: str) -> float:
    fn = getattr(world, "_rps", None)
    return float(fn(damage_type, damage_group)) if callable(fn) else 1.0


def _dmult(world: Any, owner_a: Any, owner_b: Any) -> float:
    fn = getattr(world, "_combat_damage_mult", None)
    return float(fn(owner_a, owner_b)) if callable(fn) else 1.0


def _apply_damage(world: Any, damage_buffer: dict[int, float], attackers: dict[int, int]) -> None:
    for tid, dmg in damage_buffer.items():
        if dmg <= 0.0:
            continue
        tgt = world.objects.get(tid)
        if tgt is None or not tgt.valid:
            continue
        old_hp = tgt.health
        tgt.health = max(0.0, tgt.health - dmg)
        tgt.morale = max(0.0, tgt.morale - dmg * getattr(tgt, "morale_per_hp", 0.5))
        tgt.last_combat_time = world.now
        if world.on_health_changed is not None:
            world.on_health_changed(tid, old_hp, tgt.health, attackers.get(tid), None)
        if tgt.health <= 0.0:
            world.kill_object(tid, count_as_loss=True)


def _turret_can_target(world: Any, obj: Any, tgt: Any, *, is_at: bool, is_fort: bool) -> bool:
    if not tgt.valid or tgt.team_id == obj.team_id or tgt.is_artillery or tgt.is_aircraft:
        return False
    if "WalkingThroughCommunicationTrench" in tgt.states or "InMeleeCombat" in tgt.states:
        return False
    if not is_fort and "IsInBrush" in tgt.states:
        return False
    if bool(getattr(world, "enforce_trench_target_filters", False)):
        in_firing = sim_truth.is_in_firing_trench(tgt, world.objects)
        if (not is_at and in_firing) or (is_at and not tgt.is_tank and in_firing):
            return False
    return True


def _select_turret_target(
    world: Any, obj: Any, companies: list[Any], tur_range: float, los_fn: Any
) -> tuple[Any, float]:
    tur_r2 = tur_range * tur_range
    kind = str(obj.obj_type).upper()
    is_at = bool(getattr(obj, "is_at_turret", False) or "CANNON" in kind)
    is_fort = "TURRET_FORT_" in kind
    self_reveal = FORT_SELF_REVEAL_RANGE if is_fort else 0.0
    best_tgt = None
    best_score = (2, tur_r2 + 1.0)
    for tgt in companies:
        if not _turret_can_target(world, obj, tgt, is_at=is_at, is_fort=is_fort):
            continue
        d2 = (tgt.x - obj.x) ** 2 + (tgt.y - obj.y) ** 2
        if d2 > tur_r2 or not in_firing_arc(obj, tgt.x, tgt.y):
            continue
        dmg_type = "Damage_Cannon" if is_at else "Damage_MachineGun"
        rps_val = _rps(world, dmg_type, tgt.damage_group)
        preferred = (
            (tgt.is_tank or rps_val >= PREFERRED_RPS_THRESHOLD) if is_at else (rps_val >= PREFERRED_RPS_THRESHOLD)
        )
        cand = (0 if preferred else 1, d2)
        if cand >= best_score:
            continue
        if not _can_spot_target(world, obj, tgt, self_reveal=self_reveal):
            continue
        if not _has_direct_los(world, los_fn, obj, tgt):
            continue
        best_score = cand
        best_tgt = tgt
    return best_tgt, best_score[1]


def _turret_step_damage(world: Any, obj: Any, tgt: Any, dt: float) -> tuple[float, bool]:
    kind = str(obj.obj_type).upper()
    is_at = bool(getattr(obj, "is_at_turret", False) or "CANNON" in kind)
    is_fort = "TURRET_FORT_" in kind
    cover_fn = getattr(world, "_trench_cover_mult", None)
    cover_mult = (
        float(cover_fn(tgt, is_artillery=False, is_mg=(not is_at), attacker_pos=(obj.x, obj.y)))
        if callable(cover_fn)
        else 1.0
    )
    smoke_mult = 1.0 if is_at else sim_truth.smoke_cover_mult(tgt)
    prone_mult = (
        1.0
        if is_at
        else (sim_truth.prone_or_cover_region_mult(tgt) if getattr(world, "enable_prone_cover", True) else 1.0)
    )
    af_mult = 1.0 if is_at else sim_truth.african_open_ground_mult(tgt)
    gas_mult = GAS_SPUR_MULT if "SpurGasAttack" in obj.states else 1.0
    owner = world.objects.get(obj.owner_id) if obj.owner_id is not None else None
    owner_states = owner.states if owner is not None else ()
    if is_at:
        base_dps = FORT_CANNON_DPS if is_fort else FIELD_CANNON_DPS
        rps_val = 1.0 if tgt.is_tank else _rps(world, "Damage_Cannon", tgt.damage_group)
    else:
        tech_mult = AUTO_WEAPONS_1_MULT if (not is_fort and AUTO_WEAPONS_1_TECH in owner_states) else 1.0
        base_dps = (FORT_MG_DPS if is_fort else SPUR_MG_DPS) * tech_mult
        rps_val = _rps(world, "Damage_MachineGun", tgt.damage_group)
    dmg = (
        base_dps
        * cover_mult
        * smoke_mult
        * prone_mult
        * af_mult
        * gas_mult
        * rps_val
        * _dmult(world, obj.owner_id, tgt.owner_id)
        * dt
    )
    return dmg, is_at


def step_turrets(world: Any, dt: float, companies: list[Any], turrets: list[Any], *, los_fn: Any = None) -> None:
    """Resolve MG spurs, MG turrets, and fort/trench cannons with XML arcs, flat ERF=1.0, LOS, and cover."""
    damage_buffer: dict[int, float] = {}
    attackers: dict[int, int] = {}
    allow_overrun = bool(getattr(world, "enable_spur_overrun", False))
    for obj in turrets:
        if not obj.valid or world.now < obj.suppressed_until or "UnderSuppression" in obj.states:
            continue
        if allow_overrun and not is_spur_crewed(obj, companies):
            continue
        kind = str(obj.obj_type).upper()
        is_at = bool(getattr(obj, "is_at_turret", False) or "CANNON" in kind)
        is_fort = "TURRET_FORT_" in kind
        tur_range = FORT_CANNON_RANGE if (is_at and is_fort) else (FIELD_CANNON_RANGE if is_at else SPUR_MG_RANGE)
        tgt, _d2 = _select_turret_target(world, obj, companies, tur_range, los_fn)
        if tgt is None:
            continue
        tgt.states.add("UnderFire")
        dmg, is_at_shot = _turret_step_damage(world, obj, tgt, dt)
        damage_buffer[tgt.id] = damage_buffer.get(tgt.id, 0.0) + dmg
        attackers.setdefault(tgt.id, obj.id)
        last_ev = getattr(obj, "_last_fire_event_t", -1e9)
        if world.now >= last_ev + MG_EVENT_INTERVAL_S:
            obj._last_fire_event_t = world.now
            ev_kind = "trench_gun_fire" if is_at_shot else "mg_fire"
            arc = firing_arcs.evaluate_work_arc(obj, tgt.x, tgt.y)
            world.record(
                ev_kind,
                source_id=obj.id,
                work_id=obj.id,
                work_type=str(obj.obj_type),
                target_id=tgt.id,
                owner_id=obj.owner_id,
                facing_deg=round(float(getattr(obj, "facing", 0.0)) % 360.0, 2),
                centre_deg=round(arc.centre_deg, 2),
                bearing_deg=round(arc.bearing_deg, 2),
                delta_deg=round(arc.delta_deg, 2),
                half_arc_deg=round(arc.half_arc_deg, 2),
                range_u=round(math.hypot(tgt.x - obj.x, tgt.y - obj.y), 1),
                x=round(obj.x, 1),
                y=round(obj.y, 1),
                tx=round(tgt.x, 1),
                ty=round(tgt.y, 1),
            )
    _apply_damage(world, damage_buffer, attackers)


def mortar_max_range(obj_type: str) -> float:
    return MORTAR_STOKES_MAX_RANGE if "STOKES" in str(obj_type).upper() else MORTAR_GERMAN_MAX_RANGE


def _suppress_radius(
    world: Any,
    team_id: int,
    center: tuple[float, float],
    targets: list[Any],
) -> None:
    cx, cy = center
    r2 = MORTAR_SUPPRESS_RADIUS * MORTAR_SUPPRESS_RADIUS
    for tgt in targets:
        if not tgt.valid or tgt.team_id == team_id or "SuppressionImmune" in tgt.states:
            continue
        if getattr(tgt, "is_tank", False) or getattr(tgt, "is_artillery", False):
            continue
        if _in_bunker_or_hq(tgt, world.objects):
            continue
        if (tgt.x - cx) ** 2 + (tgt.y - cy) ** 2 <= r2:
            tgt.suppressed_until = max(tgt.suppressed_until, world.now + MORTAR_SUPPRESS_DURATION_S)
            tgt.states.add("UnderSuppression")
            tgt.states.add("HitBySuppression")


def _pick_mortar_target(world: Any, obj: Any, companies: list[Any]) -> Any:
    min_r2 = MORTAR_MIN_RANGE * MORTAR_MIN_RANGE
    max_r = mortar_max_range(obj.obj_type)
    max_r2 = max_r * max_r
    best_tgt = None
    best_d2 = max_r2 + 1.0
    for tgt in companies:
        if not tgt.valid or tgt.team_id == obj.team_id or tgt.is_artillery or tgt.is_aircraft:
            continue
        if "InMeleeCombat" in tgt.states or "IsInBrush" in tgt.states or _in_bunker_or_hq(tgt, world.objects):
            continue
        d2 = (tgt.x - obj.x) ** 2 + (tgt.y - obj.y) ** 2
        if not (min_r2 <= d2 <= max_r2) or d2 >= best_d2:
            continue
        if not _can_spot_target(world, obj, tgt):
            continue
        best_d2 = d2
        best_tgt = tgt
    return best_tgt


def step_mortars(world: Any, dt: float, companies: list[Any], mortars: list[Any], turrets: list[Any]) -> None:
    """Resolve 360-deg indirect mortar spurs: HP damage on exposed/comm targets and 6 s suppression."""
    damage_buffer: dict[int, float] = {}
    attackers: dict[int, int] = {}
    suppressibles = companies + turrets + mortars
    allow_overrun = bool(getattr(world, "enable_spur_overrun", False))
    for obj in mortars:
        if not obj.valid or world.now < obj.suppressed_until or "UnderSuppression" in obj.states:
            continue
        if allow_overrun and not is_spur_crewed(obj, companies):
            continue
        best_tgt = _pick_mortar_target(world, obj, companies)
        if best_tgt is None:
            continue
        best_tgt.states.add("UnderFire")
        if not sim_truth.is_in_firing_trench(best_tgt, world.objects):
            cover_fn = getattr(world, "_trench_cover_mult", None)
            cover_mult = float(cover_fn(best_tgt, is_artillery=True)) if callable(cover_fn) else 1.0
            prone_mult = (
                sim_truth.prone_or_cover_region_mult(best_tgt) if getattr(world, "enable_prone_cover", True) else 1.0
            )
            af_mult = sim_truth.african_open_ground_mult(best_tgt)
            gas_mult = GAS_SPUR_MULT if "SpurGasAttack" in obj.states else 1.0
            owner = world.objects.get(obj.owner_id) if obj.owner_id is not None else None
            owner_states = owner.states if owner is not None else ()
            iw2_mult = INDIRECT_WEAPON_2_MULT if INDIRECT_WEAPON_2_TECH in owner_states else 1.0
            rps_val = _rps(world, "Damage_Mortar", best_tgt.damage_group)
            dmg = (
                MORTAR_BASE_DPS
                * iw2_mult
                * cover_mult
                * prone_mult
                * af_mult
                * gas_mult
                * rps_val
                * _dmult(world, obj.owner_id, best_tgt.owner_id)
                * dt
            )
            damage_buffer[best_tgt.id] = damage_buffer.get(best_tgt.id, 0.0) + dmg
            attackers.setdefault(best_tgt.id, obj.id)
        if world.now >= obj.next_mortar_volley_at - 1e-9:
            obj.next_mortar_volley_at = world.now + MORTAR_VOLLEY_CYCLE_S
            _suppress_radius(world, obj.team_id, (best_tgt.x, best_tgt.y), suppressibles)
            world.record(
                "mortar_volley",
                source_id=obj.id,
                target_id=best_tgt.id,
                owner_id=obj.owner_id,
                x=round(best_tgt.x, 1),
                y=round(best_tgt.y, 1),
                radius=MORTAR_SUPPRESS_RADIUS,
            )
    _apply_damage(world, damage_buffer, attackers)


def _soldier_hp_cap(obj_type: str, owner_states: Any) -> float:
    kind = str(obj_type).upper()
    if any(tok in kind for tok in ASSAULT_INFANTRY_TOKENS):
        return SOLDIER_HP_ASSAULT
    if "ELITE" in kind:
        base = SOLDIER_HP_ELITE
    elif "CONSCRIPT" in kind:
        base = SOLDIER_HP_CONSCRIPT
    else:
        base = SOLDIER_HP_REGULAR
    return base + (1.0 if "TECH_INFCOM_Rifleman_1" in owner_states else 0.0)


def _sniper_ready(src: Any, objects: dict[int, Any], now: float) -> bool:
    if not src.valid or not is_sniper_elite(src.obj_type):
        return False
    owner = objects.get(src.owner_id) if src.owner_id is not None else None
    p_states = owner.states if owner is not None else ()
    if SNIPER_TECH not in p_states and "AllowSniper" not in src.states:
        return False
    blocked = (
        src.occupied_trench_id is None
        or ("ManningTrench" not in src.states and "InTrench" not in src.states)
        or now < src.suppressed_until
        or "UnderSuppression" in src.states
        or "HitBySuppression" in src.states
        or "InMeleeCombat" in src.states
        or "WalkingThroughCommunicationTrench" in src.states
        or _in_bunker_or_hq(src, objects)
    )
    return not blocked


def _pick_sniper_target(world: Any, src: Any, companies: list[Any], *, anti_tank: bool, los_fn: Any) -> Any:
    max_r = SNIPER_TANK_RANGE if anti_tank else SNIPER_INF_RANGE
    max_r2 = max_r * max_r
    best = None
    best_d2 = max_r2 + 1.0
    for tgt in companies:
        if not tgt.valid or tgt.team_id == src.team_id or tgt.is_artillery or tgt.is_aircraft:
            continue
        if anti_tank and not tgt.is_tank:
            continue
        if not anti_tank:
            if tgt.is_tank or tgt.occupied_trench_id is not None:
                continue
            if any(st in tgt.states for st in ("InMeleeCombat", "InfantryProne", "IsInBrush")):
                continue
        d2 = (tgt.x - src.x) ** 2 + (tgt.y - src.y) ** 2
        if d2 > max_r2 or d2 >= best_d2:
            continue
        if not _can_spot_target(world, src, tgt):
            continue
        if not _has_direct_los(world, los_fn, src, tgt):
            continue
        best_d2 = d2
        best = tgt
    return best


def step_snipers(world: Any, companies: list[Any], *, los_fn: Any = None) -> None:
    """Resolve entrenched Elite sniper and anti-tank rifle pulses with smoke & terrain LOS and trace events."""
    damage_buffer: dict[int, float] = {}
    attackers: dict[int, int] = {}
    for src in companies:
        if not _sniper_ready(src, world.objects, world.now):
            src.next_sniper_inf_at = -1.0
            src.next_sniper_tank_at = -1.0
            continue
        if src.next_sniper_inf_at < 0.0:
            src.next_sniper_inf_at = world.now + SNIPER_ARM_DELAY_S
        if src.next_sniper_tank_at < 0.0:
            src.next_sniper_tank_at = world.now + SNIPER_ARM_DELAY_S
        if world.now >= src.next_sniper_inf_at - 1e-9:
            tgt = _pick_sniper_target(world, src, companies, anti_tank=False, los_fn=los_fn)
            if tgt is not None:
                tgt_owner = world.objects.get(tgt.owner_id) if tgt.owner_id is not None else None
                raw = SNIPER_INF_DAMAGE * _rps(world, "Damage_Infantry_Rifle", tgt.damage_group)
                cap = _soldier_hp_cap(tgt.obj_type, tgt_owner.states if tgt_owner is not None else ())
                dmg = min(raw, cap) * sim_truth.smoke_cover_mult(tgt) * _dmult(world, src.owner_id, tgt.owner_id)
                damage_buffer[tgt.id] = damage_buffer.get(tgt.id, 0.0) + dmg
                attackers.setdefault(tgt.id, src.id)
                src.next_sniper_inf_at = world.now + SNIPER_PULSE_S
                world.record(
                    "sniper_shot",
                    source_id=src.id,
                    target_id=tgt.id,
                    owner_id=src.owner_id,
                    shot_kind="infantry",
                    x=round(src.x, 1),
                    y=round(src.y, 1),
                    tx=round(tgt.x, 1),
                    ty=round(tgt.y, 1),
                    damage=round(dmg, 2),
                )
        if world.now >= src.next_sniper_tank_at - 1e-9:
            tank = _pick_sniper_target(world, src, companies, anti_tank=True, los_fn=los_fn)
            if tank is not None:
                dmg = (
                    SNIPER_TANK_DAMAGE
                    * _rps(world, "Damage_Cannon", tank.damage_group)
                    * _dmult(world, src.owner_id, tank.owner_id)
                )
                damage_buffer[tank.id] = damage_buffer.get(tank.id, 0.0) + dmg
                attackers.setdefault(tank.id, src.id)
                src.next_sniper_tank_at = world.now + SNIPER_PULSE_S
                world.record(
                    "sniper_shot",
                    source_id=src.id,
                    target_id=tank.id,
                    owner_id=src.owner_id,
                    shot_kind="anti_tank",
                    x=round(src.x, 1),
                    y=round(src.y, 1),
                    tx=round(tank.x, 1),
                    ty=round(tank.y, 1),
                    damage=round(dmg, 2),
                )
    _apply_damage(world, damage_buffer, attackers)


def _mask_base_weapons(world: Any, spurs: list[Any]) -> tuple[float, list[Any], list[Any], list[Any], dict[int, Any]]:
    mask_until = world.now + MASK_SUPPRESS_EPS_S
    saved_spurs: list[tuple[Any, float, bool]] = []
    for spur in spurs:
        was_sup = "UnderSuppression" in spur.states
        saved_spurs.append((spur, float(spur.suppressed_until), was_sup))
        if not was_sup:
            spur.states.add("UnderSuppression")
        if spur.suppressed_until <= world.now:
            spur.suppressed_until = mask_until
    masked_players = [o for o in world.objects.values() if o.classification == "Player" and SNIPER_TECH in o.states]
    for pl in masked_players:
        pl.states.discard(SNIPER_TECH)
    masked_elites = [o for o in world.objects.values() if o.classification == "Company" and "AllowSniper" in o.states]
    saved_timers = {
        o.id: (o.next_sniper_inf_at, o.next_sniper_tank_at)
        for o in world.objects.values()
        if o.classification == "Company" and is_sniper_elite(o.obj_type)
    }
    for comp in masked_elites:
        comp.states.discard("AllowSniper")
    return mask_until, saved_spurs, masked_players, masked_elites, saved_timers


def _restore_base_weapons(
    world: Any, mask_state: tuple[float, list[Any], list[Any], list[Any], dict[int, Any]]
) -> None:
    mask_until, saved_spurs, masked_players, masked_elites, saved_timers = mask_state
    for spur, orig_until, _was_sup in saved_spurs:
        if spur.suppressed_until <= mask_until + 1e-9:
            spur.suppressed_until = orig_until
        if world.now >= spur.suppressed_until:
            spur.states.discard("UnderSuppression")
            spur.states.discard("HitBySuppression")
    for pl in masked_players:
        pl.states.add(SNIPER_TECH)
    for comp in masked_elites:
        comp.states.add("AllowSniper")
    for oid, (t_inf, t_tank) in saved_timers.items():
        comp = world.objects.get(oid)
        if comp is not None:
            comp.next_sniper_inf_at = t_inf
            comp.next_sniper_tank_at = t_tank


def install_weapons(world: Any, *, los_fn: Any = None, promoted_counts: dict[int, int] | None = None) -> None:
    """Replace base turret/mortar/sniper resolution on `world` with arc-, LOS-, and suppression-aware rules."""
    base_step = world._step_combat_and_capture
    counts = promoted_counts if promoted_counts is not None else {}

    def wrapped_step(dt: float) -> None:
        turrets = [o for o in world.objects.values() if is_turret_object(o)]
        mortars = [o for o in world.objects.values() if is_mortar_object(o)]
        mask_state = _mask_base_weapons(world, turrets + mortars)
        try:
            base_step(dt)
        finally:
            _restore_base_weapons(world, mask_state)

        players = [o for o in world.objects.values() if o.valid and o.classification == "Player"]
        ensure_sniper_elites(world, players, promoted_counts=counts)
        companies = [
            o for o in world.objects.values() if o.valid and o.classification == "Company" and not o.is_aircraft
        ]
        live_turrets = [o for o in turrets if o.valid]
        live_mortars = [o for o in mortars if o.valid]
        step_turrets(world, dt, companies, live_turrets, los_fn=los_fn)
        step_mortars(world, dt, companies, live_mortars, live_turrets)
        step_snipers(world, companies, los_fn=los_fn)

    world._step_combat_and_capture = wrapped_step
