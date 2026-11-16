#!/usr/bin/env python3
"""Own deterministic synthesis. Optional Russian speech: eSpeak NG 1.51 CLI."""
from pathlib import Path
import argparse, array, json, math, random, re, subprocess, wave
ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / 'assets/audio'
SR = 22050

def save(name, samples):
    pcm = array.array('h', (round(max(-0.94, min(0.94, x))*32767) for x in samples))
    with wave.open(str(OUT / (name+'.wav')), 'wb') as f:
        f.setparams((1,2,SR,0,'NONE','not compressed')); f.writeframes(pcm.tobytes())

def chime(name, notes, duration=0.5):
    def sample(i):
        t=i/SR
        note=notes[min(int(t/duration*len(notes)),len(notes)-1)]
        local=(t*len(notes)/duration)%1
        return .36*math.sin(math.tau*note*t)*math.exp(-local*5)*min(1,local*40)
    save(name,(sample(i) for i in range(round(SR*duration))))

def run(espeak=None):
    OUT.mkdir(exist_ok=True)
    chime('grill',[660,880,660],.6); chime('phone',[880,660,880,660],.7)
    chime('serve',[523.25,659.25,783.99],.5); chime('closing',[659.25,523.25,392],.8)
    rng=random.Random(37)
    save('fall',((rng.random()*2-1)*.45*math.exp(-i/SR*22) for i in range(int(SR*.22))))
    rng=random.Random(370)
    save('rain',((rng.random()*2-1)*.13 for _ in range(SR*4)))
    chords=[[130.81,164.81,196.0],[174.61,220,261.63],[110,130.81,164.81],[98,123.47,146.83]]
    def music(i):
        t=i/SR; chord=chords[int(t//3)%4]; beat=t%3
        envelope=math.sin(math.pi*beat/3)**2
        return sum(math.sin(math.tau*f*t)*.045 for f in chord)*envelope
    save('music',(music(i) for i in range(SR*12)))
    if espeak:
        source=(ROOT/'game/tutorial/tutorial.gd').read_text()
        lessons=source.split('const LESSONS: Array[String] = [',1)[1].split('\nvar step:',1)[0]
        texts=[json.loads('"'+s+'"') for s in re.findall(r'"((?:[^"\\]|\\.)*)"',lessons)]
        voices={f'lesson{idx:02}': text for idx,text in enumerate(texts) if idx}
        for filename in ['game/shift/phone_rules.gd','game/shift/report_rules.gd']:
            content=(ROOT/filename).read_text()
            if filename.endswith('phone_rules.gd'):
                voices['supplier']=re.search(r'supplier_line: String = "([^"]+)"',content)[1]
            else:
                voices.update({'owner_'+k:v for k,v in re.findall(r'"((?:money|service)_[a-z]+)": "([^"]+)"',content)})
        for name,text in voices.items():
            subprocess.run([espeak,'-v','ru','-s','170','-a','95','-w',str(OUT/(name+'.wav')),'--stdin'],input=text.encode(),check=True)
    manifest={}
    for path in sorted(OUT.glob('*.wav')):
        with wave.open(str(path)) as f: manifest[path.name]={'seconds':round(f.getnframes()/f.getframerate(),3),'sample_rate':f.getframerate(),'channels':f.getnchannels()}
    (OUT/'manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n')

if __name__=='__main__':
    p=argparse.ArgumentParser(); p.add_argument('--espeak'); a=p.parse_args(); run(a.espeak)
