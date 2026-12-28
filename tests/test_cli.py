"""用 Counter 通过实际的 Faux 工具链验证 NekoBako 命令。"""
import json
from pathlib import Path
import subprocess
import sys
import unittest


ROOT = Path(__file__).resolve().parents[1]
COUNTER = ROOT / "examples/Counter"


def invoke(*args, cwd=COUNTER):
    return subprocess.run([sys.executable, ROOT / "bin/neko", *args], cwd=cwd, capture_output=True, text=True)


class Commands(unittest.TestCase):
    def test_rebuild_routes(self):
        result = invoke("sim", "--mod", str(ROOT / "tests/paths.fx"), "--frames", "3", "--dump")
        self.assertEqual(result.returncode, 0, result.stderr)
        state = json.loads(result.stdout.splitlines()[-1])
        self.assertIsNone(state["fault"])
        f = state["resources"]["floorplan"]
        self.assertEqual((f["first"], f["second"], f["bad"]), (5, 1, 0))

    def test_check(self):
        result = invoke("check", "--mod", "mods/double.fx")
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_explicit_mod_only(self):
        for args, value in [((), 3), (("--mod", "mods/double.fx"), 6)]:
            with self.subTest(args=args):
                result = invoke("sim", "--frames", "3", "--dump", *args)
                self.assertEqual(result.returncode, 0, result.stderr)
                state = json.loads(result.stdout.splitlines()[-1])
                self.assertIsNone(state["fault"])
                self.assertEqual(state["frame"], 3)
                self.assertEqual(state["entities"][0]["Counter"]["value"], value)
                self.assertEqual(state["overlay"], [])
                self.assertEqual(state["viewErrors"], [])

    def test_release_and_repress_in_order(self):
        down = {"Key": ["KeyC", True]}
        up = {"Key": ["KeyC", False]}
        other = {"Key": ["KeyR", True]}
        wheel = {"Wheel": [1]}
        sequence = [(0, down), (1, down), (1, other), (1, up), (1, wheel), (1, other), (1, down)]
        args = []
        for frame, payload in sequence:
            args.extend(["--input", f"{frame}:InputEvent:{json.dumps(payload)}"])
        result = invoke("sim", "--frames", "2", "--dump", *args)
        self.assertEqual(result.returncode, 0, result.stderr)
        state = json.loads(result.stdout.splitlines()[-1])
        self.assertIsNone(state["fault"])
        device = state["resources"]["device"]
        self.assertCountEqual(device["held"], ["KeyC", "KeyR"])
        self.assertEqual(device["actions"], [other, up, wheel, down])

    def test_picking_after_pan_zoom_and_resize(self):
        result = invoke("sim", "--frames", "4", "--dump", "--mod", str(ROOT / "tests/picking.fx"),
                        "--input", '3:InputEvent:{"Resize":[1280,720]}')
        self.assertEqual(result.returncode, 0, result.stderr)
        state = json.loads(result.stdout.splitlines()[-1])
        self.assertIsNone(state["fault"])
        self.assertEqual(state["resources"]["checks"], {"count": 4 * 121, "errors": 0})

    def test_missing_manifest(self):
        result = invoke("sim", cwd=COUNTER / "mods")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("neko.json", result.stderr)

    def test_missing_mod_argument(self):
        result = invoke("run", "--mod")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("--mod", result.stderr)


if __name__ == "__main__":
    unittest.main()
