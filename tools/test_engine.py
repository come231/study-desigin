import sys, unittest
from pathlib import Path
from datetime import datetime,timezone
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'ai'))
from engine import *
from evaluate import measure
NOW=datetime(2026,12,1,tzinfo=timezone.utc)

class EngineTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.e=Engine(read('resources.json'),events(),NOW)
        cls.docs=read('knowledge.json')
    def test_data(self):
        self.assertEqual(len(self.e.index),300)
        self.assertEqual(len({i['title'] for i in self.e.items}),300)
        self.assertTrue(all(r['documentId'] in {d['id'] for d in self.docs} for r in self.e.items))
        ev=list(events())
        self.assertEqual(len({r['id'] for r in ev}),8000)
        self.assertTrue(all(e['source']=='SIMULATED' and e['resourceId'] in self.e.index for e in ev))
        self.assertEqual(len(read('qa.json')),50)
    def test_negative_and_undo(self):
        rows=[dict(type=kind,value=1,id=str(i),resourceId='1001',at=f'2026-11-0{i+1}T12:00:00Z') for i,kind in enumerate(['FAVORITE','UNFAVORITE','RATE'])]
        self.assertFalse(aggregate(rows[:2],NOW)[0])
        self.assertEqual(aggregate(rows,NOW),({}, {'1001'}))
    def test_cold(self):
        routes=self.e.routes([],NOW,{'数据库':1},exclude={'1076'})
        result=self.e.rank(routes,[.4,.3,.3])
        self.assertEqual(len({r['resourceId'] for r in result}),10)
        self.assertTrue(all(r['resourceId']!='1076' and r['effectiveWeights']==[0,1,0] for r in result))
    def test_wrong_weights(self):
        with self.assertRaises(ValueError):self.e.rank(self.e.routes([],NOW),[-1,1,1])
    def test_scope(self):
        kb=Knowledge(self.docs)
        self.assertEqual(kb.search('二分查找',set()),[])
        self.assertEqual(kb.search('二分查找',{('kb-13','bad')}),[])
        self.assertTrue(kb.search('二分查找',{('kb-13','1')}))
    def test_metric(self):
        self.assertEqual(measure(['a','b'],{'a','b'},2),(1,1,1,1))
        self.assertEqual(measure(['c','d'],{'a','b'},2),(0,0,0,0))
if __name__=='__main__':unittest.main(verbosity=2)
