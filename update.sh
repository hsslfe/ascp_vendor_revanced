#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p Update
exec 9<Update
flock -n 9 || { echo 'Another update is running.' >&2; exit 1; }
python3 -u /dev/fd/3 "$@" 3<<'PY'
import datetime, hashlib, json, os, re, shutil, subprocess, sys, tempfile, zipfile
from pathlib import Path

repo = 'peternmuller/revanced-morphe-builder'
cache = Path('Update')
variants = {'anddea': 'revanced-anddea', 'morphe': 'morphe'}
def patterns_for(variant):
    token = variants[variant]
    return [re.compile(prefix + '-' + token + r'-module-(v\d+(?:\.\d+){2,3})-' + arch + r'\.zip')
            for prefix, arch in [('youtube','all'), ('yt-music','arm64-v8a')]]

def collect(releases, found):
    for rel in releases:
        if rel.get('draft') or rel.get('prerelease') or not rel.get('published_at'):
            continue
        for variant in variants:
            pats = patterns_for(variant)
            pair = [[a for a in rel['assets'] if pat.fullmatch(a['name'])] for pat in pats]
            if not all(len(matches)==1 for matches in pair):
                continue
            assets = [matches[0] for matches in pair]
            if variant not in found or found[variant][0]['published_at'] < rel['published_at']:
                found[variant] = (rel, assets)

def latest():
    found = {}
    for page in range(1,11):
        url = f'https://api.github.com/repos/{repo}/releases?per_page=50&page={page}'
        releases = json.loads(subprocess.check_output(
            ['curl','-fsSL','--retry','2','--max-time','45',url]))
        collect(releases,found)
        if len(found)==2 or len(releases)<50:
            break
    check(found,'No complete stable module pairs found.')
    return found

def choose(found, list_only=False):
    print('\nYouTube + YouTube Music | Latest complete releases')
    for number,variant in enumerate(variants,1):
        if variant not in found:
            print(f' [{number}] {variant.title()}  unavailable')
            continue
        rel,assets = found[variant]
        yt,music = [p.fullmatch(a['name'])[1] for p,a in zip(patterns_for(variant),assets)]
        published = rel['published_at'].replace('T',' ').replace('Z',' UTC')
        print(f" [{number}] {variant.title()}  |  Release {rel['tag_name']}  |  {published}")
        print(f"     YouTube {yt}  |  YouTube Music {music}")
        patch = re.search(r'(?im)^Patches:\s*\S+/patches-([^\s/]+)\.(?:reseam|mpp|rvp)\s*$', rel.get('body') or '')
        if patch:
            print('     Patches',patch[1])
    if list_only:
        return
    while True:
        response = input('\nChoose 1 Anddea, 2 Morphe or 0 to cancel: ').strip().lower()
        if response in ('0','q','quit',''):
            print('Cancelled. No prebuilts changed.')
            sys.exit(0)
        selected = {'1':'anddea','2':'morphe'}.get(response,response)
        if selected in found:
            return selected
        print('Choose an available option.')

def check(ok, msg):
    if not ok:
        raise ValueError(msg)

def digest(path):
    with path.open('rb') as f:
        return hashlib.file_digest(f, 'sha256').hexdigest()

def download(asset, tmp):
    name = asset['name']
    target = cache/name
    sha = (asset.get('digest') or '').removeprefix('sha256:')
    check(re.fullmatch('[a-f0-9]{64}',sha), 'Missing GitHub SHA-256 for '+name)
    def valid(p):
        return p.is_file() and not p.is_symlink() and p.stat().st_size==asset['size'] and digest(p)==sha
    if not valid(target):
        print('Downloading', name)
        part = tmp/name
        subprocess.run(['curl','-fLsS','--retry','3','--connect-timeout','20','--max-time','1800',
                        '-o',str(part),asset['browser_download_url']],check=True)
        check(valid(part),'Download verification failed for '+name)
        part.replace(target)
    print('SHA-256 verified',name)
    return target

def update(tmp):
    args = sys.argv[1:]
    release = None
    if not args or args==['--list']:
        found = latest()
        if args:
            choose(found,True)
            return
        variant = choose(found)
        release,assets = found[variant]
        archives = [download(asset,tmp) for asset in assets]
    else:
        local = args in (['--local'],['-l'])
        check(local or len(args)==2,'Use bash update.sh [--list | --local | youtube.zip music.zip]')
        files = list(cache.glob('*.zip')) if local else list(map(Path,args))
        pairs = {}
        for name in variants:
            both = [[p for p in files if pat.fullmatch(p.name)] for pat in patterns_for(name)]
            if all(both):
                pairs[name] = [max(matches,key=lambda p:p.stat().st_mtime_ns) for matches in both]
        check(len(pairs)==1,'Provide exactly one matching pair of local ZIPs from the same variant.')
        variant,archives = next(iter(pairs.items()))
    patterns = patterns_for(variant)
    print('Selected',variant.title())
    targets = [('YouTube','com.google.android.youtube','YTPatched','youtube'),
               ('YTMusic','com.google.android.apps.youtube.music','YTMusicPatched','yt-music')]
    versions = []
    builds = []
    product = Path('common/product')
    stage = tmp/'product'
    shutil.copytree(product,stage,copy_function=os.link,symlinks=True)
    for path,pat,(app,pkg,patched,prefix) in zip(archives,patterns,targets):
        version = pat.fullmatch(path.name)[1]
        versions.append(version)
        with zipfile.ZipFile(path) as z:
            props = dict(line.split('=',1) for line in z.read('module.prop').decode().splitlines() if '=' in line)
            check(props['id'].lower().startswith(prefix+'-') and variant in (props['id']+' '+props.get('name','')).lower() and props['version'].split()[0]==version[1:],
                  'Unexpected module identity or version in '+path.name)
            builds.append((props['versionCode'],props['version'].partition(' ')[2]))
            check(builds[0]==builds[-1],'Use two modules from the same build.')
            for member,dest in [('stock/base.apk',stage/'app'/app/(pkg+'.apk')),
                                ('base.apk',stage/'etc/rv'/(patched+'.apk'))]:
                check(z.namelist().count(member)==1,'Invalid module layout')
                raw = tmp/dest.name
                with z.open(member) as src,raw.open('wb') as out:
                    shutil.copyfileobj(src,out,1024*1024)
                with zipfile.ZipFile(raw) as apk:
                    check('AndroidManifest.xml' in apk.namelist() and 'classes.dex' in apk.namelist()
                          and apk.testzip() is None,'Invalid APK '+raw.name)
                    if member.startswith('stock/'):
                        lib = dest.parent/'lib'
                        if lib.exists():
                            shutil.rmtree(lib)
                        (lib/'arm64').mkdir(parents=True)
                        (lib/'placeholder.txt').touch()
                        libs = [n for n in apk.namelist() if re.fullmatch(r'lib/arm64-v8a/[^/]+\.so',n)]
                        check(libs,'Missing ARM64 libraries in '+raw.name)
                        for n in libs:
                            (lib/'arm64'/Path(n).name).write_bytes(apk.read(n))
                for old in dest.parent.glob(dest.name+'.part*'):
                    old.unlink()
                if dest.exists():
                    dest.unlink()
                with raw.open('rb') as f:
                    i=0
                    while chunk := f.read(20*1024*1024):
                        Path(str(dest)+f'.part{i:03d}').write_bytes(chunk)
                        i+=1
                sha=hashlib.sha256()
                for p in sorted(dest.parent.glob(dest.name+'.part*')):
                    sha.update(p.read_bytes())
                check(sha.hexdigest()==digest(raw),'Split verification failed')
                print('Verified',dest.name,i,'parts')
    info=dict(youtube=versions[0],yt_music=versions[1],updated_at=str(datetime.date.today()),
              variant=variant,release=release['tag_name'] if release else builds[0][0],patches=builds[0][1].removeprefix('(patches ').rstrip(')'))
    if release:
        info['published_at'] = release['published_at']
    (tmp/'version.json').write_text(json.dumps(info,indent=2)+'\n')
    product.rename(tmp/'old')
    try:
        stage.rename(product)
        (tmp/'version.json').replace('version.json')
    except BaseException:
        if product.exists():
            product.rename(stage)
        (tmp/'old').rename(product)
        raise
    print('Updated prebuilts:',info)

try:
    directory=Path(tempfile.mkdtemp(dir=cache,prefix='.stage-'))
    try:
        update(directory)
    finally:
        if (directory/'old').exists() and not Path('common/product').exists():
            (directory/'old').rename('common/product')
        shutil.rmtree(directory,ignore_errors=True)
except (EOFError,KeyboardInterrupt):
    sys.exit('Cancelled.')
except Exception as e:
    sys.exit('Update failed: '+str(e))
PY
