"""从已校验清单组装原生游戏包。只带列出的插件、视图及 assets 中的成品文件。"""
from pathlib import Path
import argparse
import hashlib
import json
import plistlib
import re
import shutil
import subprocess
import tempfile
import zipfile

EXTENSIONS={'.png','.wgsl','.ogg','.wav','.txt','.ico','.json','.csv','.md'}
PRIVATE=re.compile(rb'(?:sk-[a-zA-Z0-9_-]{16,}|sediment://|Bearer [a-zA-Z0-9_-]{15,})')

def text_id(value):
    if not isinstance(value,str) or not re.fullmatch('[A-Za-z][A-Za-z0-9_-]{0,63}',value):
        raise ValueError('id 须由字母开头，后跟英文字母、数字、下划线或连字符')
    return value

def resources(target,app,files):
    target.mkdir(parents=True,exist_ok=True)
    names=[]
    for i,path in enumerate(files):
        if not path.is_file() or path.suffix!='.fx':
            raise ValueError('缺少脚本 '+str(path))
        label='scripts/%02d_%s'%(i,path.name)
        dest=target/label
        dest.parent.mkdir(exist_ok=True)
        shutil.copyfile(path,dest)
        names.append(label)
    root=Path('assets')
    if root.is_symlink():
        raise ValueError('assets 必须是项目中的目录')
    if root.is_dir():
        for asset in sorted(root.rglob('*')):
            if asset.is_symlink():
                raise ValueError('资源不能是符号链接 '+str(asset))
            if not asset.is_file() or asset.suffix.lower() not in EXTENSIONS:
                continue
            if any(p.startswith('.') for p in asset.parts): continue
            dest=target/asset
            dest.parent.mkdir(exist_ok=True,parents=True)
            shutil.copyfile(asset,dest)
    ident=text_id(app.get('id'))
    game={'id':ident,'title':app['title'],'entry':app['entry'],'files':names}
    if app.get("saveAdditions"):
        game["saveAdditions"]=app["saveAdditions"]
    if app.get("saveFolder"):
        game["saveFolder"]=text_id(app["saveFolder"])
    if app.get("atelier"):
        path=app["atelier"]
        if not isinstance(path,str) or not path.startswith('assets/') or '..' in Path(path).parts or not (target/path).is_file():
            raise ValueError("atelier 只能指向游戏内的资源清单")
        game["atelier"]=path
    prompt=app.get('assistant')
    if prompt is not None:
        if not isinstance(prompt,str) or not prompt.startswith('assets/') or '..' in Path(prompt).parts or not (target/prompt).is_file():
            raise ValueError('assistant 只能指向已打包的资源')
        if not 0 < (target/prompt).stat().st_size <= 32768:
            raise ValueError('assistant 文件必须为 1 到 32768 字节')
        (target/prompt).read_text(encoding='utf-8')
        game['assistant']=prompt
    (target/'neko-game.json').write_text(json.dumps(game,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    for f in target.rglob('*'):
        if f.is_file() and PRIVATE.search(f.read_bytes()):
            raise ValueError('资源可能含有私密数据，取消导出 '+f.name)

def digest(path):
    h=hashlib.sha256()
    with path.open('rb') as source:
        while block:=source.read(1024*1024):
            h.update(block)
    return h.hexdigest()

def inventory(folder):
    # 收据与可分发文件分离，空目录、隐藏文件、符号链接同样需要保护。
    if folder.is_symlink() or not folder.is_dir():
        raise ValueError('安装目录已被其他文件占用 '+str(folder))
    items={}
    for f in sorted(folder.rglob('*')):
        if f.is_symlink() or not (f.is_dir() or f.is_file()):
            raise ValueError('保留安装目录内的外部文件 '+str(f))
        items[f.relative_to(folder).as_posix()]=None if f.is_dir() else digest(f)
    return items

def validate_previous(receipt,folder,zipped):
    expected={}
    if receipt.is_symlink() or (receipt.exists() and not receipt.is_file()):
        raise ValueError('打包收据路径不可用 '+str(receipt))
    if receipt.exists():
        expected=json.loads(receipt.read_text(encoding='utf-8'))
        if not isinstance(expected,dict) or expected.get('version')!=1 or expected.get('name')!=folder.name:
            raise ValueError('已有收据与目标不符，请改用其他 --out 目录')
    if folder.exists() or folder.is_symlink():
        current=inventory(folder)
        if current!=expected.get('files'):
            raise ValueError('保留已有目录，内容与上次打包不一致。可改用 --out 指定其他目录 '+str(folder))
    if zipped and (zipped.exists() or zipped.is_symlink()):
        if zipped.is_symlink() or not zipped.is_file() or digest(zipped)!=expected.get('zip'):
            raise ValueError('保留已有压缩包，请改用其他 --out 目录 '+str(zipped))
    return expected

def install(staged,backups):
    # 所有校验、签名和压缩都已通过。安装中断时同时恢复目录、压缩包与收据。
    backups.mkdir()
    replaced=[]
    fresh=[]
    try:
        for source,dest in staged:
            if dest.exists():
                old=backups/dest.name
                dest.rename(old)
                replaced.append((old,dest))
            source.rename(dest)
            fresh.append((dest,source))
    except BaseException:
        for dest,source in reversed(fresh):
            dest.rename(source)
        for old,dest in reversed(replaced):
            old.rename(dest)
        raise

def package(app,files,extra):
    parser=argparse.ArgumentParser(prog='neko pack')
    parser.add_argument('--target',choices=['macos','windows'],required=True)
    parser.add_argument('--binary',required=True,type=Path)
    parser.add_argument('--icon',type=Path)
    parser.add_argument('--out',type=Path,default=Path('dist'))
    parser.add_argument('--zip',action='store_true')
    args=parser.parse_args(extra)
    if not args.binary.is_file(): raise ValueError('需要已编译的宿主程序')
    version=app.get('version','1.0.0')
    if not isinstance(version,str) or not re.fullmatch(r'[0-9]+\.[0-9]+\.[0-9]+',version):
        raise ValueError('version 请使用三段数字版本号')
    name=app.get('displayName',app['title'])
    if not isinstance(name,str) or not name or name in ('.','..') or any(c in name for c in '/\\:*?"<>|'):
        raise ValueError('displayName 不能作为文件名')
    ident=text_id(app.get('id'))
    mac=args.target=='macos'
    dirname=name+'.app' if mac else ident+'-Windows'
    out=args.out.resolve()
    if out.is_relative_to(Path("assets").resolve()):
        raise ValueError("输出目录不能放在资源目录 assets 中")
    out.mkdir(exist_ok=True,parents=True)
    final=out/dirname
    where=Path('Contents/Resources') if mac else Path('game')
    receipt=out/('.neko-'+ident+'-'+args.target+'.json')
    zip_name=ident+'-'+('macOS' if mac else 'Windows')+'.zip'
    zipped=out/zip_name if args.zip else None
    previous=validate_previous(receipt,final,zipped)
    with tempfile.TemporaryDirectory(dir=out) as stage:
        build=Path(stage)/dirname
        content=build/where
        exe=build/'Contents/MacOS'/ident if mac else build/(ident+'.exe')
        exe.parent.mkdir(parents=True)
        shutil.copyfile(args.binary,exe)
        exe.chmod(0o755)
        resources(content,app,files)
        if mac:
            meta=dict(CFBundleExecutable=ident,CFBundleDisplayName=name,CFBundleName=name,CFBundlePackageType='APPL',
                      CFBundleIdentifier='games.nekobako.'+ident.lower().replace('_','-'),
                      CFBundleShortVersionString=version,CFBundleVersion=version,CFBundleDevelopmentRegion='zh_CN',
                      LSApplicationCategoryType='public.app-category.simulation-games',
                      NSHighResolutionCapable=True,NSSupportsAutomaticGraphicsSwitching=True)
            if args.icon:
                meta['CFBundleIconFile']='AppIcon.icns'
                shutil.copyfile(args.icon,content/'AppIcon.icns')
            (build/'Contents/Info.plist').write_bytes(plistlib.dumps(meta,sort_keys=True))
            subprocess.run(['codesign','--force','--sign','-','--timestamp=none',build],check=True)
            subprocess.run(['codesign','--verify','--deep','--strict',build],check=True)
        for path in (exe,content/'AppIcon.icns'):
            if path.is_file() and PRIVATE.search(path.read_bytes()):
                raise ValueError('宿主或图标可能含有私密数据，取消导出')
        ready=[(build,final)]
        info={'version':1,'name':final.name,'files':inventory(build),'zip':previous.get('zip')}
        if args.zip:
            archive=Path(stage)/zip_name
            if mac:
                subprocess.run(['ditto','-c','-k','--sequesterRsrc','--keepParent',build,archive],check=True)
            else:
                with zipfile.ZipFile(archive,'w',compression=zipfile.ZIP_DEFLATED,compresslevel=7) as zf:
                    for path in sorted(build.rglob('*')):
                        if path.is_file():zf.write(path,path.relative_to(stage))
            info['zip']=digest(archive)
            ready.append((archive,zipped))
        record=Path(stage)/receipt.name
        record.write_text(json.dumps(info,ensure_ascii=False,sort_keys=True)+'\n',encoding='utf-8')
        ready.append((record,receipt))
        if previous!=validate_previous(receipt,final,zipped):
            raise ValueError('安装文件已发生变动，请另选目录')
        install(ready,Path(stage)/'previous')
    print('已导出',final)
    return 0
