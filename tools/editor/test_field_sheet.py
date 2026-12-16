import unittest

from tools.editor.field_sheet import pairs, project


class ReferenceSheet(unittest.TestCase):
    def setUp(self):
        rows = ["return {"]
        for y in [8420, -1180, -9180]:
            for variant, cy, angle in [(1, y - 800, 329.055), (2, y + 800, 30.945)]:
                rows.append(
                    '    {ObjectType="FIRING_TRENCH_BASIC_0%d", Position={X=-4780, Y=%d}, Facing=%s},'
                    % (variant, cy, angle)
                )
        self.text = "\n".join(rows + ["}"])

    def test_north_up_full_frame(self):
        self.assertEqual(project(-13660, 16760), (43, 130))
        self.assertEqual(project(13660, -16760), (897, 1178))
        self.assertEqual(project(0, 0), (470, 654))
        result = pairs(self.text, True)
        self.assertEqual(result[0], [(-5260, 6820), (-4300, 8420), (-5260, 10020)])

    def test_no_reinterpretation(self):
        with self.assertRaises(ValueError):
            pairs(self.text, False)
        for bad in [
            self.text.replace("7620", "7660"),
            self.text.replace("329.055", "30.945"),
            self.text.replace('01"', '05"'),
            self.text + "\n}",
        ]:
            with self.assertRaises(ValueError):
                pairs(bad, True)
