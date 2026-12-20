import numpy as np
from pathlib import Path
root=Path(__file__).resolve().parents[1]
def signed(n):return np.array([int(x,16) for x in n.read_text().split()],dtype=np.uint16).view(np.int16).astype(np.int64)
hp=signed(root/'sim/raw.mem')
for f in ['lp','hp']:hp=(np.convolve(hp,signed(root/'mem'/f'{f}.mem'))[:4096]+16384)//32768
d=np.convolve(hp,[1,2,0,-2,-1])[:4096]//8
sq=d*d
energy=np.convolve(sq,np.ones(54,dtype=np.int64))[:4096]
with (root/'sim/stages.mem').open('w') as out:
 for v in zip(hp,d,sq,energy):
  s=0
  for a,w in zip(v,[18,18,36,42]):s=(s<<w)|(int(a)&((1<<w)-1))
  out.write(f'{s:029x}\n')
with (root/'sim/beats.mem').open('w') as out:
 for a,b,c,d,l in np.loadtxt(root/'sim/events.txt',dtype=int):
  print(f'{a:08x}{b:08x}{c:08x}{d:04x}{l&7:x}',file=out)
