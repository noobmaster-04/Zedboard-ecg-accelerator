from pathlib import Path
import numpy as np
root=Path(__file__).resolve().parents[1]
def coef(n):
 return np.array([int(v,16)-(65536 if int(v,16)>=32768 else 0) for v in (root/'mem'/n).read_text().split()])
x=np.loadtxt(root/'sim/raw.mem',dtype=str)
x=np.array([int(i,16) for i in x],dtype=np.uint16).view(np.int16).astype('int64')
y=x
for f in ('lp.mem','hp.mem'):y=(np.convolve(y,coef(f))[:len(x)]+16384)//32768
out=[]
for i,s in enumerate(y):
 out.append(s&0x3ffff)
 for t,r,rr,w,l in np.loadtxt(root/'sim/events.txt',dtype=int,ndmin=2):
  if t+1==i:out.extend([0x80000000|((l&7)<<16)|w,r,rr])
 if i in (511,849,len(x)-1):out.extend([0xff000000,0xf1000000,0xf2000000])
(root/'sim/expected.mem').write_text(''.join('%08x\n'%n for n in out))
print(len(out))
