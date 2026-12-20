from time import perf_counter_ns
"""V4 integer reference. Only raw samples and coefficient ROMs are inputs."""
from pathlib import Path
import csv, os, time, statistics
import numpy as np

def signed(path):
    return np.array([int(x,16) for x in Path(path).read_text().split()],dtype=np.uint16).view(np.int16).astype(np.int64)

def module_1(x):
    def fir(a,h):
        return (np.convolve(a,h)[:len(a)]+16384)//32768
    low=fir(x,lp)
    return low,fir(low,hp)

def module_2(y):
    d=np.convolve(y,[1,2,0,-2,-1])[:len(y)]//8
    return d,d*d

def module_3(sq):
    return np.convolve(sq,np.ones(54,dtype=np.int64))[:len(sq)]

def module_5_refine(x,k):
 u=x[k-80:k+81];base=(u[0]+u[-1])//2
 j=58+np.argmax(abs(u[58:103]-base));r=k+j-80
 v=np.convolve(abs(np.diff(u)),[1]*4,'full')[2:163]
 edges=[]
 for direction in (-1,1):
  ix=j+direction*np.arange(57)
  q=v[ix];p=np.argmax(q[:20]);run=0
  for i in range(p,57):
   run=run+1 if 20*q[i]<3*q[p] else 0
   if run==5:edges.append(ix[i-4]);break
 w=edges[1]-edges[0] if len(edges)==2 and np.max(np.abs(u))<32767 else 0
 return int(r),int(w)
def module_4(x,m):
 sp=int(max(m[:720]));noise=0;last=0;prev=0;hist=[];saved=None;state=7;pending=7;cnt=0;pause=False
 def refine(i):
  global feature_ns
  begin=perf_counter_ns()
  r,w=module_5_refine(x,i-151)
  feature_ns+=perf_counter_ns()-begin
  requests.append((i,r,w))
  trace.append((i+2,1,i,r,w,0,0,0,0))
  return r,w
 def module_5_commit(i,p,r,w):
  nonlocal sp,last,prev,state,pending,cnt,pause,saved
  sp+=(p-sp)//8;last=i;saved=None
  global feature_ns
  begin=perf_counter_ns()
  rr=r-prev if prev else 0;prev=r
  pvc=len(hist)==8 and ((w>=44 and 10*rr<sum(hist)) or (w>=36 and 32*rr<3*sum(hist)))
  if rr and not pvc and not pause:
   hist.append(rr);hist[:]=hist[-8:]
   if len(hist)==8:
    q=1 if sum(hist)>2880 else 2 if sum(hist)<1728 else 0
    cnt=cnt+1 if pending==q else 1;pending=q
    if cnt>=3:state=q
  pause=pvc
  label=(3 if pvc else state) if w else 7
  feature_ns+=perf_counter_ns()-begin
  trace.append((at,2,i,r,w,rr,label,len(hist),sum(hist)))
  return i,r,rr,w,label
 for i in np.flatnonzero((m[1:-1]>m[:-2])&(m[1:-1]>=m[2:]))+1:
  i=int(i);at=i+2
  if i<720 or i-last<72:continue
  if saved and len(hist)==8 and 800*(i-last)>166*sum(hist) and i-saved[0]>=72:yield module_5_commit(*saved)
  p=int(m[i]);thr=noise+(sp-noise)//4
  if p>thr:yield module_5_commit(i,p,*refine(i))
  else:
   if 2*p>thr and (not saved or p>saved[1]):saved=(i,p,*refine(i))
   noise+=(p-noise)//8

