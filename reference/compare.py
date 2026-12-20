"""Run Python alone, or add one PS-only and one integrated UART capture."""
import sys, csv, re, time, statistics, hashlib, platform
from pathlib import Path
from collections import Counter
from itertools import zip_longest
import numpy as np
import model as m
root=Path(__file__).resolve().parent
if not 2<=len(sys.argv)<=4: sys.exit('python compare.py ECG.BIN [ps.log [combined.log]]')
path=Path(sys.argv[1])
x=np.fromfile(path,dtype='<i2').astype(np.int64)
if not 1<=len(x)<=650000 or path.stat().st_size!=2*len(x):sys.exit('Invalid ECG.BIN size')
m.lp=m.signed(root/'lp.mem'); m.hp=m.signed(root/'hp.mem')
def compute():
    m.feature_ns=0
    m.trace=[];m.requests=[]
    _,hp=m.module_1(x)
    _,sq=m.module_2(hp)
    return [tuple(map(int,e[1:])) for e in m.module_4(x,m.module_3(sq))]
compute()
times=[]
for i in range(3):
    start=time.perf_counter()
    expected=compute()
    times.append(time.perf_counter()-start)
data={'Python':expected}
seconds={'Python':statistics.median(times)}
for mode,f,tag,prefix,done in zip(['PS','PS_PL'],sys.argv[2:],['A','B'],['PSPERF','PERF'],['PS_DONE','PASS']):
    lines=Path(f).read_text(errors='replace').splitlines()
    if any('FAIL' in s for s in lines):sys.exit('Board reported failure in '+f)
    def one(pattern):
        matches=[s for s in lines if re.fullmatch(pattern,s)]
        if len(matches)!=1:sys.exit('Need exactly one complete run in '+f+' for '+pattern)
        return matches[0]
    one('BEGIN samples '+str(len(x))+'( .*)?')
    rec=[tuple(map(int,s.split(',')[1:])) for s in lines if s.startswith(tag+',')]
    one(done+' beats '+str(len(rec)))
    v=list(map(int,one(prefix+'(,[0-9]+){'+('4' if tag=='A' else '8')+'}').split(',')[1:]))
    if v[0]!=len(x) or not v[1] or any(len(r)!=4 for r in rec):sys.exit('Invalid capture')
    def pair(j):return (v[j]<<32)+v[j+1]
    data[mode]=rec
    if tag=='A':seconds[mode]=pair(2)/v[1]
    else:
        seconds['ARM_inside_combined']=pair(2)/v[1]
        seconds[mode]=pair(4)/v[1]
        seconds['PL_100MHz']=pair(6)/1e8
        idx=[int(s.split(',')[1]) for s in lines if s.startswith('S,')]
        if idx!=list(range(len(x))):sys.exit('Incomplete or reordered S rows')
out=Path('proof_'+time.strftime('%Y%m%d_%H%M%S')+'_'+str(time.time_ns()%1000000))
out.mkdir()
print(out)
with (out/'events.csv').open('w',newline='') as f:
    w=csv.writer(f); w.writerow(['event']+[k+'_'+a for k in data for a in ['r','rr','width','class']]+['comparison'])
    bad=0
    for i,row in enumerate(zip_longest(*data.values()),1):
        diff=len(set(row))>1
        bad+=diff
        w.writerow([i]+[a for e in row for a in (e or ('',)*4)]+['DIFF' if diff else 'MATCH' if len(data)>1 else 'reference'])
with (out/'summary.txt').open('w') as f:
    def log(*args):print(*args);print(*args,file=f)
    log('Input',path,len(x),'samples SHA256',hashlib.sha256(path.read_bytes()).hexdigest())
    log(platform.platform(),sys.version.split()[0],'NumPy',np.__version__,'Python seconds',times)
    for k,rows in data.items():
        c=Counter(r[-1] for r in rows)
        log(k,'beats',len(rows),'normal/brady/tachy/PVC-candidate/unknown',[c[i] for i in (0,1,2,3,7)])
    for k,t in seconds.items():
        log(k,'seconds',t,'samples/s',len(x)/t if t else 'invalid')
    if len(data)>1:log('Different event rows',bad)
    if len(data)==3 and not bad and seconds['PS_PL']>0:
        log('Standalone PS / DMA-inclusive',seconds['PS']/seconds['PS_PL'])
        log('Paired ARM / DMA-inclusive',seconds['ARM_inside_combined']/seconds['PS_PL'])
sys.exit(int(bool(bad)))
