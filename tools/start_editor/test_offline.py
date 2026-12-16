"""No private assets, save writes or editor."""
import unittest
from tools.bellicourt_start import check as gate
from tools.start_editor.clearance import distance
from tools.start_editor.join import join


class Offline(unittest.TestCase):
    def test_segment(self):
        self.assertEqual(distance((1, 1), (-1, 0), (2, 0)), 1)
        self.assertEqual(distance((0, -4), (3, 0), (6, 0)), 5)
        self.assertEqual(distance((0, -4), (6, 0), (3, 0)), 5)
        self.assertAlmostEqual(distance((2, 0), (0, 0), (2, 2)), 2**.5)

    def test_exact_joins(self):
        root = gate.parse(join())
        self.assertEqual(gate.normalized(root), gate.normalized(gate.expected(False)))
        self.assertEqual([x.text for x in root.iter('StartingObjectsSOB')], list(gate.SEATS))
        self.assertNotEqual(gate.normalized(root), gate.normalized(gate.expected(True)))


if __name__ == '__main__':
    unittest.main()
