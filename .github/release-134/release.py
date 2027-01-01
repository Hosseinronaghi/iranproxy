"""One-off release for the verified IranProxy 1.3.4+21 builds."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import hashlib
import json
import os
import subprocess as sp
import sys
import tarfile
import tempfile
import zipfile

REPO = 'Hosseinronaghi/iranproxy'
TAG = 'v1.3.4'
TITLE = 'IranProxy 1.3.4 • Android Build 21'
TARGET = 'bac5a89730142170608a8b8eb11b53cbc064b1fc'
BUILD = '27475025fea2a1c05318619a43d2040146642aaf'
RUNS = {53205527458: '27475025fea2a1c05318619a43d2040146642aaf', 53206991829: '3238f03c39ceb489cdd32538a5c706bb52cf0518', 53205542635: 'e0923a5c48b3dcdbac510dc3652f932017354503', 53205760386: '34e92883293d0bf3bd68304db7fc547ab2e25bad', 53207687053: 'cb11b1edf6a388af4de1d94c5233f954ad015857'}
FILES = json.loads(Path(__file__).with_name('files.json').read_text())
NOTES = 'docs/v1.3.4.md'
DIST = Path('dist')
COMPONENTS = 'IranProxy-1.3.4-21-Components.zip'
SUMS = 'SHA256SUMS.txt'

def check(condition, message):
    if not condition:
        raise RuntimeError(message)

def sha(file):
    with file.open('rb') as f:
        return hashlib.file_digest(f, 'sha256').hexdigest()

def gh(path, *args):
    return json.loads(sp.check_output(['gh', 'api', f'repos/{REPO}/{path}', *args]))

def git(*args):
    return sp.check_output(['git', *args], text=True).strip()

def fetch(item):
    name, (identifier, runid, outer, inner, expected) = item
    info = gh(f'actions/artifacts/{identifier}')
    check(info['workflow_run']['id'] == runid and info['workflow_run']['head_sha'] == RUNS[runid], name)
    check(not info['expired'] and info['digest'] == 'sha256:'+outer and 'UNSIGNED' not in info['name'], name)
    check(name == Path(name).name and name.startswith('IranProxy-1.3.4-21-'), name)
    path = DIST / name
    with tempfile.TemporaryDirectory() as tmp:
        archive = Path(tmp)/'artifact.zip'
        with archive.open('wb') as out:
            sp.run(['gh','api',f'repos/{REPO}/actions/artifacts/{identifier}/zip'], stdout=out, check=True)
        check(sha(archive) == outer, 'Invalid artifact archive '+name)
        with zipfile.ZipFile(archive) as z:
            check(z.namelist()==[inner], 'Unexpected artifact content '+name)
            path.write_bytes(z.read(inner))
    check(expected is not None or not name.endswith('.apk'), 'Missing APK digest')
    if expected: check(sha(path) == expected, 'Package mismatch '+name)
    if path.suffix in ('.zip','.apk'):
        with zipfile.ZipFile(path) as z:
            check(z.testzip() is None, name)
            check(not any('userdata' in n.lower().split('/') or n.lower().endswith(('.sqlite','.keystore','.jks','.p12','.env')) for n in z.namelist()), name)
            if path.suffix=='.zip':
                kind = 'portable-lite' if 'Lite' in name else 'portable-full'
                check(z.read('data/edition.txt').decode().strip()==kind, name)
    print('Verified',name,sha(path),flush=True)

def verify():
    changed = set(git('diff','--name-only',BUILD,TARGET).splitlines())
    check(changed <= {'SIGNING.md','README.md','docs/components.md','docs/portable-fa.md',NOTES}, str(changed))
    check(git('merge-base', TARGET, 'HEAD') == TARGET, 'Unexpected branch')
    check('version: 1.3.4+21' in git('show',TARGET+':pubspec.yaml').splitlines(), 'Version mismatch')
    sp.run(['git','diff','--exit-code',TARGET,'HEAD','--','docs','notices','tool/android-cert.sha256'],check=True)
    for runid, commit in RUNS.items():
        run = gh(f'actions/runs/{runid}')
        check(run['head_sha']==commit and run['conclusion']=='success', runid)
    check(len(FILES)==2 and all('/download/'+TAG+'/'+name+')' in Path(NOTES).read_text() for name in FILES),'Download links')
    DIST.mkdir()
    with ThreadPoolExecutor(max_workers=3) as pool:
        list(pool.map(fetch,FILES.items()))
    Path('verified.json').write_text(json.dumps({name:sha(DIST/name) for name in FILES}))

def sources():
    archives = {
        'sing-box-1.14.13.tar.gz': ('https://codeload.github.com/SagerNet/sing-box/tar.gz/e154af25aba0511eb2d8efd89178c5e2ed619007', None),
        'Xray-core-26.12.31.tar.gz': ('https://codeload.github.com/XTLS/Xray-core/tar.gz/b1ed35bdafa1625a8764fe8df95009fc66df0841',None),
        'openvpn_library-b556517829.tar.gz': ('https://codeload.github.com/nizwar/openvpn_library/tar.gz/b556517829238b464730cd6e15ad9021254a2f83',None),
        'dartssh2-4.6.0.tar.gz': ('https://pub.dev/api/archives/dartssh2-4.6.0.tar.gz','2ff9b39f5ea830fa7d967155434734827f96752379e2e55bda0647ae3f671a6a'),
        'openvpn_flutter-2.0.2.tar.gz': ('https://pub.dev/api/archives/openvpn_flutter-2.0.2.tar.gz','1833ae7d2f5247094279ec6d60a740ce2c049ff8a8231aff2f34d70500dc7d14'),
        'hev-socks5-tunnel-2.21.0.tar.xz': ('https://github.com/heiher/hev-socks5-tunnel/releases/download/2.21.0/hev-socks5-tunnel-2.21.0.tar.xz','c44024187f71ddcda046e719aae4176db53838601c0b76e92457046ef56c59fc')
    }
    with tempfile.TemporaryDirectory() as td, zipfile.ZipFile(DIST/COMPONENTS,'x') as out:
        for name, (url, expected) in archives.items():
            f = Path(td)/name
            sp.run(['curl','-fsSL','--retry','3','--max-time','120','--proto','=https',url,'-o',str(f)],check=True)
            if expected: check(sha(f)==expected, name)
            with tarfile.open(f) as tar:
                check(any(m.isfile() and m.name.endswith(('.go','.dart','.c','.java','.kt','.gradle','.cpp')) for m in tar),name)
            print('Source',name,sha(f),flush=True)
            out.write(f,'sources/'+name)
        out.write('docs/components.md','README.md')
        for p in sorted(Path('notices').glob('*.txt')):
            out.write(p)
    with zipfile.ZipFile(DIST/COMPONENTS) as z:
        check(z.testzip() is None,COMPONENTS)
    (DIST/SUMS).write_text(''.join(f'{sha(p)}  {p.name}\n' for p in sorted(DIST.iterdir())))
    sp.run(['sha256sum','-c',SUMS],cwd=DIST,check=True)

def publish():
    expected = {p.name:('sha256:'+sha(p),p.stat().st_size) for p in DIST.iterdir()}
    check(set(expected) == set(FILES)|{COMPONENTS,SUMS},'Asset list')
    check(all(expected[k][0]=='sha256:'+v for k,v in json.loads(Path('verified.json').read_text()).items()), 'Asset changed')
    check(gh('git/matching-refs/tags/'+TAG)==[], 'Tag already exists')
    matches = [r for r in gh('releases?per_page=100') if r['tag_name']==TAG]
    if not matches:
        data = dict(tag_name=TAG,target_commitish=TARGET,name=TITLE,body=Path(NOTES).read_text(),draft=True,prerelease=False)
        release = json.loads(sp.check_output(['gh','api','-X','POST',f'repos/{REPO}/releases','--input','-'],input=json.dumps(data).encode()))
    else:
        check(len(matches)==1,'Ambiguous release')
        release = matches[0]
    check(release['draft'] and release['target_commitish']==TARGET and release['name']==TITLE and release['author']['login']=='github-actions[bot]', 'Not our draft')
    rid = release['id']
    print('Draft',rid,flush=True)
    for asset in release['assets']:
        name = asset['name']
        check(expected.get(name)==(asset['digest'],asset['size']), 'Existing asset differs: '+name)
    present = {a['name'] for a in release['assets']}
    remaining = sorted(set(expected)-present)
    if remaining:
        sp.run(['gh','release','upload',TAG,'--repo',REPO,*[str(DIST/p) for p in remaining]],check=True)
    def audit(info):
        assets = info['assets']
        check(len(assets)==len(expected) and all(a['state']=='uploaded' for a in assets),'Incomplete upload')
        check({a['name']:(a['digest'],a['size']) for a in assets}==expected,'Release byte mismatch')
        check(info['target_commitish']==TARGET and info['tag_name']==TAG and not info['prerelease'],'Wrong target')
        check(info['body'].replace('\r\n','\n').strip()==Path(NOTES).read_text().strip(),'Release notes mismatch')
    audit(gh(f'releases/{rid}'))
    print('All draft digests verified',flush=True)
    result = gh(f'releases/{rid}', '--method','PATCH','-F','draft=false','-f','make_latest=true')
    audit(result)
    check(not result['draft'] and result['published_at'],'Publish failed')
    print(result['html_url'],flush=True)
    print('Published',len(result['assets']),'assets')

if __name__ == '__main__':
    check(os.environ['GITHUB_REPOSITORY']==REPO and os.environ['GITHUB_REF']=='refs/heads/release/v1.3.4-build21','Repository mismatch')
    {'verify':verify,'sources':sources,'publish':publish}[sys.argv[1]]()
