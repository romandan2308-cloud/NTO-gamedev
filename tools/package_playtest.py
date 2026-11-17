#!/usr/bin/env python3
from pathlib import Path
import hashlib,json,shutil,sys,zipfile
ROOT=Path(__file__).resolve().parent.parent
out=Path(sys.argv[1]);commit=sys.argv[2]
mode=sys.argv[3] if len(sys.argv)>3 else 'playtest'
if mode not in ('playtest','candidate'): raise SystemExit('Expected playtest or candidate')
candidate=mode=='candidate'
files=['docs/release/player.md' if candidate else 'docs/playtest/player.md','docs/playtest/protocol.md','assets/licenses.md','assets/audio/espeak-tool-copyright.txt','assets/licenses/Godot-LICENSE.txt','assets/licenses/Godot-COPYRIGHT.txt']
manifest={'source_commit':commit,'engine':'4.6.3 standard stable','renderer':'OpenGL Compatibility','stage':'T42 technical_candidate awaiting_windows_validation' if candidate else 'T40 awaiting_external_test','windows_runtime_test':'not_run','external_playtest':'not_run','executables':{}}
for platform,name in [('windows','Shaurma.exe'),('linux','Shaurma.x86_64')]:
    p=out/platform/name
    if platform=="linux": p.chmod(0o755)
    manifest['executables'][platform]={'file':name,'bytes':p.stat().st_size,'sha256':hashlib.sha256(p.read_bytes()).hexdigest()}
for platform in ['windows','linux']:
    target=out/platform
    (target/'manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n')
    for filename in files:
        shutil.copyfile(ROOT/filename,target/Path(filename).name)
    archive=out/(f'Shaurma-{platform}-T42.zip' if candidate else f'Shaurma-{platform}-T40.zip')
    with zipfile.ZipFile(archive,'w',zipfile.ZIP_DEFLATED,compresslevel=6) as z:
        for path in sorted(target.iterdir()):z.write(path,path.name)
(out/'manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n')
print('Кандидаты T42:' if candidate else 'Кандидаты T40:',commit)
