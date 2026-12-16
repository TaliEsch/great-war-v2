import unittest
from integration import compare, prepare, FIELDS, CSV


def sample(names):
    return {CSV:('ID,English\r\n'+''.join(f'T_{n},{n}\r\n' for n in names)).encode('utf-16'),
            FIELDS:('<Instances>'+''.join(f'<Instance Name="{n}"/>' for n in names)+'</Instances>').encode(),
            **{k:k.encode() for k in names}}


class MergeTest(unittest.TestCase):
    def test_preserve_cards(self):
        first, second, all_three = sample('AB'), sample('C'), sample('ABC')
        compare(all_three, first, second)
        for row in [{CSV:sample('CAB')[CSV]}, {FIELDS:sample('CBA')[FIELDS]}, {'B':b'D'}, {'extra':b''}]:
            with self.assertRaises(ValueError):
                compare(all_three | row, first, second)
        with self.assertRaisesRegex(ValueError, 'not the reviewed'):
            prepare(all_three)
