"""Read the round5 campaign CSV from stdin."""
import csv,sys
from itertools import groupby
from statistics import median,mean
from collections import Counter
names='Generalist Bulk Botany Expansion Trade Military Recruiter Logistics Saver Luxury'.split()
def pct(a):return round(100*mean(a),2)
def share(a,k):return pct(r[k]>0 for r in a)
def write(file,rows):
    with open(file,'w',newline='') as h:
        w=csv.DictWriter(h,fieldnames=list(rows[0]),lineterminator='\n')
        w.writeheader();w.writerows(rows)
races=[];bottlenecks=[];policies=[]
for case,lines in groupby(csv.DictReader(sys.stdin),lambda r:r['case']):
    close=upsets=ties=openingLoss=0
    early=[];late=[];times=[];starts=[];wins=Counter()
    for trial,group in groupby(lines,lambda r:r['trial']):
        rows=[{k:int(v) for k,v in r.items() if k!='case'} for r in group]
        assert [r['day'] for r in rows]==[30]*4+[45]*4
        early.extend(rows[:4]);a=rows[4:];late.extend(a)
        assert sum(r['awards'] for r in a)+a[0]['expired']==a[0]['issued']
        t=min(r['win'] or 99 for r in a)
        declarations=sorted(r['qualified'] or 99 for r in a)
        first=declarations[0]
        times.append(t);starts.append(first)
        close+=first<99 and declarations[1]<=first+2
        if first+3<=45 and t>first+3:
            openingLoss+=1
            upsets+=t<=45 and all(r['qualified']>first for r in a if r['win']==t)

        winners=[r['style'] for r in a if r['win']==t]
        ties+=len(winners)>1
        for i in winners:wins[i]+=1/len(winners)
    q=sum(r['attempts'] for r in late)
    fail=sum(r['failures'] for r in late)
    completed=fail+sum(bool(r['win']) for r in late)
    races.append(dict(case=case,n=len(times),medianDeclare=median(starts),medianWin=median(times) if median(times)<=45 else '>45',
        by30=pct(t<=30 for t in times),by35=pct(t<=35 for t in times),by45=pct(t<=45 for t in times),
        close=close,openingLoss=openingLoss,upsets=upsets,ties=ties,attempts=q,failed=fail,pending=q-completed,failPct=round(100*fail/max(1,completed),2),
        retries=sum(max(0,r['attempts']-1) for r in late),winsAfterFailure=sum(r['win']>0 and r['failures']>0 for r in late)))
    for day,a in [(30,early),(45,late)]:
        fields='marks27 money27 villageGap armyGap econGap partnerGap farmGap industryGap marksDay qualified win misses shortage denied debt recovered departures partnersLost merged parked bankruptcies bankruptRecovery lines us liner adapt'.split()
        bottlenecks.append(dict(case=case,day=day,**{k:share(a,k) for k in fields},
            avgDrivers=round(mean(r['drivers'] for r in a),2),medianMarks=median(r['marks'] for r in a),
            totalOffers=sum(r['issued'] for r in a[::4]),contested=sum(r['contested'] for r in a[::4]),expired=sum(r['expired'] for r in a[::4]),
            penalties=sum(r['misses'] for r in a),medianIncome=median(r['profit'] for r in a)))
    for i,name in enumerate(names):
        a=[r for r in early if r['style']==i]
        if a:policies.append(dict(case=case,style=name,n=len(a),first45=round(100*wins[i]/len(a),2),declared30=share(a,'qualified'),goals30=share(a,'marksDay'),avgDrivers=round(mean(r['drivers'] for r in a),2)))
write('round5_races.csv',races)
write('round5_gates.csv',bottlenecks)
write('round5_strategies.csv',policies)
