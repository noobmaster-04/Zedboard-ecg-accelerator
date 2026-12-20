// C99 baseline. Requires arithmetic signed right shift as in GCC.
#include <stdint.h>
#include "coeff.h"
typedef int64_t I;
typedef struct { int index,r,rr,width,label; } Event;
typedef struct {int i,r,w;I p;} Candidate;
typedef struct {
 I sp,noise; int last,prev,n,h[8],sum,state,pending,cnt,pause;
 Candidate saved;
} State;
static int mag(int a){return a<0?-a:a;}
static Candidate features(const short*x,int i,I p){
 const short*u=x+i-151-80; int base=(u[0]+u[160])>>1,j=58,s[161],edges[2]={0},ok=1;
 for(int t=58;t<=102;t++)if(mag(u[t]-base)>mag(u[j]-base))j=t;
 for(int t=0;t<=160;t++){
  s[t]=0;if(mag(u[t])>=32767)ok=0;
  for(int k=t-1;k<=t+2;k++)if(k>=0&&k<160)s[t]+=mag(u[k+1]-u[k]);
 }
 for(int side=0;side<2;side++){
  int dir=side?1:-1,peak=0,run=0;
  for(int k=1;k<20;k++)if(s[j+k*dir]>s[j+peak*dir])peak=k;
  for(int k=peak;k<57;k++){
   run=20*s[j+k*dir]<3*s[j+peak*dir]?run+1:0;
   if(run==5){edges[side]=j+(k-4)*dir;break;}
  }
  if(!edges[side])ok=0;
 }
 return (Candidate){i,i-231+j,ok?edges[1]-edges[0]:0,p};
}
static Event accept_peak(State*s,Candidate a,int bound){
 I v=bound&&a.p>3*s->sp?3*s->sp:a.p;
 s->sp+=(v-s->sp)>>3;s->last=a.i;s->saved.i=0;
 int rr=s->prev?a.r-s->prev:0;s->prev=a.r;
 int pvc = s->n == 8 && ((a.w >= 44 && 10LL*rr < s->sum) ||
                         (a.w >= 36 && 32LL*rr < 3LL*s->sum));
 if(rr&&!pvc&&!s->pause){
  if(s->n==8){s->sum-=s->h[0];for(int k=1;k<8;k++)s->h[k-1]=s->h[k];s->n--;}
  s->h[s->n++]=rr;s->sum+=rr;
  if(s->n==8){
   int q=s->sum>2880?1:s->sum<1728?2:0;
   s->cnt=q==s->pending?s->cnt+1:1;s->pending=q;
   if(s->cnt>=3)s->state=q;
  }
 }
 s->pause=pvc;
 return (Event){a.i,a.r,rr,a.w,a.w?(pvc?3:s->state):-1};
}
int run_ecg(const short*x,int len,int bound,Event*out,int cap){
 State s={0};s.state=s.pending=-1;s.last=-1000;
 int y[175]={0},z[5]={0},count=0;I sq[54]={0},m=0,old=0,older=0;
 for(int t=0;t<len;t++){
  I l=16384,h=16384;
  for(int k=0;k<71&&k<=t;k++)l+=(I)x[t-k]*lp[k];
  y[t%175]=l>>15;
  for(int k=0;k<175;k++)h+=(I)y[(t+175-k)%175]*hp[k];
  z[t%5]=h>>15;
  I d=(z[t%5]+2*z[(t+4)%5]-2*z[(t+2)%5]-z[(t+1)%5])>>3;
  m+=d*d-sq[t%54];sq[t%54]=d*d;
  int i=t-1;
  if(t<720&&m>s.sp)s.sp=m;
  if(i>=720&&i-s.last>=72&&old>older&&old>=m){
   if(s.saved.i&&s.n==8&&800LL*(i-s.last)>166LL*s.sum&&i-s.saved.i>=72){
    if(count>=cap)return -1;
    out[count++]=accept_peak(&s,s.saved,bound);
   }
   I thr=s.noise+((s.sp-s.noise)>>2);
   if(old>thr){
    if(count>=cap)return -1;
    out[count++]=accept_peak(&s,features(x,i,old),bound);
   }else{
    if(2*old>thr&&(!s.saved.i||old>s.saved.p))s.saved=features(x,i,old);
    s.noise+=(old-s.noise)>>3;
   }
  }
  older=old;old=m;
 }
 return count;
}
#ifdef HOST
#include <stdio.h>
#include <stdlib.h>
int main(int argc,char**argv){
 static short x[650000];static Event events[12000];
 if(argc!=2||fread(x,2,650000,stdin)!=650000)return 1;
 int n=run_ecg(x,650000,atoi(argv[1]),events,12000);
 for(int i=0;i<n;i++){Event e=events[i];printf("%d %d %d %d %d\n",e.index,e.r,e.rr,e.width,e.label);}
 return n<0;
}
#endif
