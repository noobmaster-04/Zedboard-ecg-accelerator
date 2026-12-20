"""Rebuild both figures with python plots/plot_results.py."""
import csv
from pathlib import Path
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
import numpy as np

out = Path(__file__).resolve().parent
results = out.parent / 'results'
def rows(name):
    with (results / name).open() as f:
        return list(csv.DictReader(f))

colors = ['#225586','#00a08b','#e09328','#81498a']
plt.rcParams.update({'font.size':14,'axes.spines.top':False,'axes.spines.right':False,
                     'axes.axisbelow':True,'axes.titlepad':16,'axes.titleweight':'bold',
                     'axes.labelpad':8,'axes.edgecolor':'#425467','svg.fonttype':'none'})
def save(fig, name):
    for ext in ('png','svg'):
        fig.savefig(out / (name+'.'+ext),dpi=220,facecolor='white')
    plt.close(fig)

def grouped(ax, values, labels, width):
    x = np.arange(len(labels))
    for i,(name,v) in enumerate(values):
        bars = ax.bar(x+(i-(len(values)-1)/2)*width,v,width*.92,
                      color=colors[i],label=name)
        ax.bar_label(bars,padding=3,fontsize=12)
    ax.set_xticks(x,labels)
    ax.grid(axis='y',alpha=.27)
    ax.set_ylabel('Beat count')

fig, (left,right) = plt.subplots(1,2,figsize=(15,6.8),gridspec_kw={'width_ratios':[1.85,1]})
fig.subplots_adjust(left=.064,right=.98,bottom=.21,top=.77,wspace=.26)
data = rows('class_counts.csv')
grouped(left, [(r['path'],[int(r[k]) for k in ('normal','brady','tachy','pvc','unknown')])
               for r in data[:4]],['Normal','Bradycardia','Tachycardia','PVC\ncandidate','Unclassified'],.205)
left.set_title('Synthetic tests · 16,392 samples')
left.set_ylim(0,34)
right.set_title('Board run · 650,000 samples')
x=np.arange(2)
for i,r in enumerate(data[4:]):
    bars=right.bar(x+(i-.5)*.34,[int(r['normal']),int(r['unknown'])],.32,color=colors[1+2*i])
    right.bar_label(bars,padding=4,fmt='%.0f',fontsize=13)
right.set_xticks(x,['Normal','Unclassified'])
right.set_ylabel('Beat count')
right.set_ylim(0,2500)
right.grid(axis='y',alpha=.27)
fig.legend(*left.get_legend_handles_labels(),loc='upper center',ncol=4,frameon=False)
fig.text(.5,.032,'The PL core and PS–PL share the same decisions. Only the two board runs have comparable full-record counts.',ha='center',fontsize=13)
save(fig,'Classification')

soc=rows('implementation.csv')[:2]
full=rows('Board_timings.csv')[0]
times=np.array([float(full['PL_ms']),float(full['DMA_ms'])])
baseline=float(full['PS_median_ms'])
wns=np.array([float(r['WNS_ns']) for r in soc])
hold=np.array([float(r['WHS_ns']) for r in soc])
fig,axes=plt.subplots(2,3,figsize=(15,8.3))
fig.subplots_adjust(left=.067,right=.98,bottom=.135,top=.92,wspace=.32,hspace=.57)
metrics=[('Processing time','ms',times,2),('Speedup over ARM','×',baseline/times,2),
         ('Throughput','MSamples/s',float(full['samples'])/times/1000,3),
         ('Estimated maximum clock','MHz',1000/(10-wns),2),
         ('Setup slack (WNS)','ns',wns,3),('Hold slack (WHS)','ns',hold,3)]
for ax,(title,unit,y,d) in zip(axes.flat,metrics):
    bars=ax.bar(['PL core','PS–PL'],y,.55,color=colors[2:])
    ax.bar_label(bars,padding=3,fmt=f'%.{d}f',fontsize=14)
    ax.set_ylim(0,max(y)*1.26)
    ax.grid(axis='y',alpha=.27)
    ax.set_title(title,fontsize=16)
    ax.set_ylabel(unit)
    ax.margins(x=.22)
fig.text(.5,.025,'650,000 samples at a 100 MHz PL clock. Time saved versus ARM: 98.15% for the core and 97.72% including DMA. TNS = 0 ns for both.',ha='center',fontsize=12)
save(fig,'Timing')
