"""Rebuild the figure from the published CSV files with Python and Matplotlib."""
import csv
from pathlib import Path
import matplotlib.pyplot as plt

root = Path(__file__).resolve().parent
def read(name):
    with (root / name).open() as source:
        return list(csv.DictReader(source))

runs = read('runs.csv')
seconds = read('seconds.csv')
assert len(runs) == 3 and len(seconds) == 180
fig, axes = plt.subplots(3, 1, figsize=(10, 5.3), sharex=True, sharey=True)
fig.subplots_adjust(left=.11, right=.97, top=.80, bottom=.14, hspace=.32)
fig.text(.04,.92,'Timing spikes across three 60-second runs',fontsize=18,weight='bold',color='#142e46')
fig.text(.04,.855,'FCS-DPC   /   100 µs target period   /   10,000 intervals per second',fontsize=11,color='#42586b')
for i,(ax,r) in enumerate(zip(axes,runs),1):
    rows = [x for x in seconds if int(x['Run']) == i]
    assert [int(x['Second']) for x in rows] == list(range(1,61))
    for k in ['Steps','GapsGe2T','OverBudget','AbsGt5']:
        assert sum(int(x[k]) for x in rows) == int(r[k])
    peak = [float(x['MaxAbs_us']) for x in rows]
    assert abs(max(peak)-float(r['MaxAbs_us'])) < 1e-6
    ax.bar(range(1,61),peak,width=.78,color=['#d35327' if v>=100 else '#087d83' for v in peak])
    ax.set_yscale('log')
    ax.set_ylim(1,2000)
    ax.set_yticks([10,100,1000],['10','100','1,000'])
    ax.set_xlim(.3,60.7)
    ax.set_ylabel('Run '+str(i),weight='bold',labelpad=9)
    ax.grid(axis='y',color='#dbe4eb')
    ax.set_axisbelow(True)
    ax.spines[:].set_visible(False)
    ax.tick_params(which='both',length=0,labelcolor='#28455a')
axes[-1].set_xticks([1,10,20,30,40,50,60])
axes[-1].set_xlabel('Elapsed model time (s)')
fig.text(.04,.018,'Peak absolute jitter per second (µs, log scale). Orange indicates at least 100 µs of deviation.',fontsize=10,color='#42586b')
fig.savefig(root/'timing.png',dpi=150)
