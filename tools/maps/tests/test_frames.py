"""Compare deployed campaign frames with the actual survey, not the stock style name."""

import json
import subprocess
import unittest
from pathlib import Path

from tools.twwf import package, pilot
from tools.twwf.tests import registered

FRAMES = b"""
local _, _, fixture = dofile('tools/lua/harness.lua')
local _, cfg, _, lib = fixture.mechanic('depth')
lib('Mechanics/V2_CampaignFields')(cfg)
local frames = lib('Mechanics/scarsData').frames
for region, route in pairs(cfg.routes) do
    local nameOfFrame = route.frame or 'wide'
    local frame = assert(frames[nameOfFrame])
    for level, name in pairs(route.sites) do
        local site = assert(cfg.sites[name])
        if not site.parent and not site.stock then
            print(site.instance, region, level - 1, frame.half_x, frame.half_y, nameOfFrame)
        end
    end
end
"""


class CampaignFrames(unittest.TestCase):
    def test_deployed_bounds(self):
        surveys = {}
        for path in Path("maps").glob("*/*-d[0-9].json"):
            survey = json.loads(path.read_bytes())
            self.assertNotIn(survey["leaf"], surveys)
            surveys[survey["leaf"]] = survey
        lua, _ = pilot.replay_inputs(package.ROOT, None)
        rows = subprocess.check_output([lua, "-"], input=FRAMES).decode().splitlines()
        self.assertTrue(rows)
        # Predate published survey files. Never silently drop a new layout.
        legacy = {16: "compact", 19: "wide", 20: "standard", 32: "wide", 91: "standard"}
        for row in rows:
            leaf, region, depth, x, y, frame = row.split()
            with self.subTest(leaf=leaf):
                if int(region) in legacy and leaf not in surveys:
                    self.assertEqual(frame, legacy[int(region)])
                    continue
                data = surveys[leaf]
                self.assertEqual(data["region"]["region_id"], int(region))
                self.assertEqual(data["depth"], int(depth))
                self.assertEqual(data["grid"]["playable_bounds_xy"], [[-int(x), -int(y)], [int(x), int(y)]])


load_tests = registered(CampaignFrames)
