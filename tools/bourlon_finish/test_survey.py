"""Offline controls on the W16 overlay; not a W18 measurement."""
import os
import unittest
import numpy as np

class Models(unittest.TestCase):
    def test_seams(self):
        os.environ.setdefault('VARIANT','sparse')
        from clearances import check
        a=np.zeros((385,312),bool)
        for x,y in [(156,190),(177,190),(128,191),(81,151),(96,210),(207,190),(155,36)]:
            a[y,x]=True
            with self.subTest(x=x,y=y), self.assertRaises(ValueError): check(a)
            a[y,x]=False

    def test_spokes(self):
        os.environ.setdefault('VARIANT','sparse')
        from survey import survey, layers
        from field import CTRL, TITLE, MAPS
        from editor import editor
        from tools.fields.intake import targets
        self.assertEqual(len(targets(TITLE)),8)
        files=[MAPS/(TITLE+'_'+s+'.sob') for s in (CTRL,'SPARSE')]
        docs=editor(files)['editor']
        m=survey(np.zeros((838,683),bool),1)
        for lost in (None,'X'):
            data=layers(docs,m,'X',lost)
            r=editor(files,data)
            self.assertEqual(len(r['bindings']),11)
            self.assertEqual(r['gate']['status'],'incomplete')
            self.assertEqual(len(r['starts']['central']),4 if lost else 5)
            self.assertIn('verified_exit:m8',r['gate']['missing'])
            data['files'].clear()
            with self.assertRaises(ValueError): editor(files,data)
