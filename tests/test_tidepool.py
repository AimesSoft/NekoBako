"""独立的立体沙盒，覆盖与游戏无关的模拟、调度和外部插件。"""
from pathlib import Path
import json,subprocess,sys,unittest

root = Path(__file__).resolve().parents[1]
sample = root/'examples/TidePool'

def step(*args,frames=50):
    run=subprocess.run([sys.executable,root/'bin/neko','sim','--frames',str(frames),'--dump',*args],
                       cwd=sample,capture_output=True,text=True,timeout=120)
    assert run.returncode==0,run.stderr
    state=json.loads(run.stdout.splitlines()[-1])
    assert state['fault'] is None,state['fault']
    return state['resources']

class Pool(unittest.TestCase):
    def test_terrain_and_late_opening(self):
        tank=step()['tank']
        self.assertFalse(tank['open'])
        self.assertEqual(tank['sand_y'],0)
        self.assertEqual(tank['outlet'],0)
        self.assertGreater(tank['water_cells'],0)
        open_tank=step('--input','22:InputEvent:{"Key":["Space",true]}')['tank']
        self.assertTrue(open_tank['open'])
        self.assertEqual(open_tank['outlet'],25)
        self.assertGreater(open_tank['water_cells'],tank['water_cells'])

    def test_mod_and_wake(self):
        args=['--mod','mods/float.fx']
        t=step(*args)
        self.assertEqual(t['tank']['sand_y'],5)
        self.assertTrue(t['tank']['paused'])
        u=step(*args,'--input','10:InputEvent:{"Key":["KeyG",true]}')
        self.assertEqual(u['tank']['sand_y'],0)
        self.assertFalse(u['tank']['paused'])

    def test_change_layer_and_zoom(self):
        s=step('--input','2:InputEvent:{"Key":["KeyV",true]}',
               '--input','1:InputEvent:{"Wheel":[2]}',frames=5)
        self.assertTrue(s['section']['enabled'])
        self.assertEqual(s['section']['cap'],0)
        self.assertGreater(float(s['lens']['zoom']),1)

    def test_extra_material_high_bits_and_holes(self):
        e=step('--mod',str(root/'tests/volume.fx'),frames=2)['witness']
        self.assertEqual(e['written'],64)
        self.assertGreaterEqual(e['tests'],201)
        self.assertEqual(e['bad'],0)
