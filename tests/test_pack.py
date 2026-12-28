"""只替换自身未改过的制品，任何准备失败仍可使用原有目录与压缩包。"""
import contextlib,io,json,os,sys,tempfile,unittest,zipfile
from pathlib import Path
from unittest.mock import patch
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'bin'))
import package_game as pack

class Pack(unittest.TestCase):
    def setUp(self):
        folder=tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        previous=os.getcwd()
        self.addCleanup(os.chdir,previous)
        os.chdir(folder.name)
        self.out=Path('output')
        self.install=self.out/'Garden-Windows'
        self.archive=self.out/'Garden-Windows.zip'
        self.app={'id':'Garden','title':'花园','entry':'garden.main.setup','assistant':'assets/prompt.txt'}
        self.code=Path('garden.fx')
        self.code.write_text('module garden.main : sim')
        self.exe=Path('game.exe')
        self.exe.write_bytes(b'demo exe')
        Path('assets').mkdir()
        Path('assets/prompt.txt').write_text('hello')
        self.asset=Path('assets/fern.png')
        self.asset.write_bytes(b'1')
        Path('assets/debug.key').write_bytes(b'not part of the game')
    def export(self,extra=('--zip',)):
        with contextlib.redirect_stdout(io.StringIO()):
            result=pack.package(self.app,[self.code],['--target','windows','--binary',str(self.exe),'--out',str(self.out),*extra])
        self.assertEqual(result,0)
    def test_repeated_install_replaces_only_its_own_files(self):
        self.export()
        prior=self.archive.read_bytes()
        self.asset.write_bytes(b'2')
        self.export(())
        self.assertEqual(prior,self.archive.read_bytes())
        self.export()
        root=self.install/'game'
        self.assertEqual((root/'assets/fern.png').read_bytes(),b'2')
        self.assertFalse((root/'assets/debug.key').exists())
        with zipfile.ZipFile(self.archive) as z:
            self.assertEqual(z.read('Garden-Windows/game/assets/fern.png'),b'2')
            self.assertEqual(z.testzip(),None)
            self.assertFalse(any('.neko' in n for n in z.namelist()))
    def test_modified_file_and_unknown_directory(self):
        self.export()
        pocket=self.install/'game/Photos'
        pocket.mkdir()
        with self.assertRaises(ValueError):self.export()
        self.assertTrue(pocket.is_dir())
        pocket.rmdir()
        file=self.install/'game/assets/fern.png'
        file.write_bytes(b'my own')
        with self.assertRaises(ValueError):self.export()
        self.assertEqual(file.read_bytes(),b'my own')
    def test_foreign_zip_and_symlink(self):
        self.export()
        self.archive.write_bytes(b'another archive')
        with self.assertRaises(ValueError):self.export()
        self.assertEqual(self.archive.read_bytes(),b'another archive')
        self.archive.unlink()
        (self.install/'link').symlink_to(self.exe.resolve())
        with self.assertRaises(ValueError):self.export()
        self.assertTrue((self.install/'link').is_symlink())
    def test_other_install_and_invalid_paths(self):
        game=self.install/'game'
        game.mkdir(parents=True)
        (game/'neko-game.json').write_text(json.dumps({'id':'Garden'}))
        with self.assertRaises(ValueError):self.export()
        self.out=Path('assets/export')
        with self.assertRaises(ValueError):self.export()
        self.assertFalse(self.out.exists())
    def test_private_material_preserves_previous_build(self):
        self.export()
        before=self.archive.read_bytes()
        self.asset.write_bytes(b'Bearer '+b'x'*32)
        with self.assertRaises(ValueError):self.export()
        self.assertEqual(self.archive.read_bytes(),before)
        self.assertEqual((self.install/'game/assets/fern.png').read_bytes(),b'1')
        self.asset.write_bytes(b'2')
        self.exe.write_bytes(b'Bearer '+b'x'*24)
        with self.assertRaises(ValueError):self.export()
        self.assertEqual(self.archive.read_bytes(),before)
    def test_assistant_length_is_counted_in_utf8_bytes(self):
        path=Path("assets/prompt.txt")
        path.write_text("梨"*10922+"ab",encoding="utf-8")
        self.export()
        previous=self.archive.read_bytes()
        for data in [b"",path.read_bytes()+b"x",b"\xff"]:
            path.write_bytes(data)
            with self.assertRaises(ValueError):self.export()
            self.assertEqual(self.archive.read_bytes(),previous)

    def test_transaction_restores_after_late_error(self):
        self.export()
        before=self.archive.read_bytes()
        self.asset.write_bytes(b'2')
        original=Path.rename
        interrupt=[True]
        def broken(path,other):
            if other==self.archive.resolve() and interrupt[0]:
                interrupt[0]=False
                raise OSError('模拟重命名失败')
            return original(path,other)
        with patch.object(Path,'rename',broken):
            with self.assertRaises(OSError):self.export()
        self.assertEqual(self.archive.read_bytes(),before)
        self.assertEqual((self.install/'game/assets/fern.png').read_bytes(),b'1')
        self.export()

if __name__=='__main__':unittest.main()
