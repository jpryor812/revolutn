"""Read /tmp/bcsim 1000 round2 output from stdin."""
import csv, sys, statistics
from itertools import groupby
from collections import Counter

names='Generalist Bulk Botany Expansion Trade Military Recruiter Logistics Saver Luxury'.split()
def pct(items):
    return round(100*statistics.mean(items),2)
def write(path,rows):
    with open(path,'w',newline='') as file:
        writer=csv.DictWriter(file,fieldnames=rows[0],lineterminator='\n')
        writer.writeheader()
        writer.writerows(rows)

summary=[]
strategies=[]
for case,lines in groupby(csv.DictReader(sys.stdin),lambda r:r['case']):
    firms=[]
    credits=Counter()
    finishes=[]
    seat=[]
    for num,group in groupby(lines,lambda r:r['trial']):
        rows=list(group)
        assert len(rows)==8
        day27,day45=rows[:4],rows[4:]
        assert sum(int(f['booked']) for f in day45)<=32
        times=[(int(f['qualified']) or 99)+3 for f in day45]
        t=min(times)
        finishes.append(t)
        seat.append(1/times.count(t) if t<=45 and times[0]==t else 0)
        if t<=45:
            for f,day in zip(day45,times):
                if day==t:credits[int(f['style'])]+=1/times.count(t)
        firms.extend(day27)
    count=lambda k:sum(int(f[k]) for f in firms)
    yes=lambda k:pct(int(f[k])>0 for f in firms)
    mid=statistics.median(finishes)
    summary.append(dict(case=case,worlds=len(finishes),median=mid if mid<=45 else '>45',by30=pct(t<=30 for t in finishes),
        eligible27=yes('qualified'),liner27=yes('liner'),express27=yes('express'),supplier27=yes('booked'),
        filled=round(100*count('filled')/count('booked'),2) if count('booked') else '',
        seat0First=pct(seat),seat0Liner=pct(int(f['liner'])>0 for f in firms if f['id']=='0'),
        medianCash=round(statistics.median(float(f['cash']) for f in firms)),
        expired=round(100*count('expired')/count('grown'),2)))
    for i,name in enumerate(names):
        a=[f for f in firms if int(f['style'])==i]
        if a:strategies.append(dict(case=case,policy=name,n=len(a),first45=round(100*credits[i]/len(a),2),
            eligible27=pct(int(f['qualified'])>0 for f in a),liner27=pct(int(f['liner'])>0 for f in a),
            supplier27=pct(int(f['booked'])>0 for f in a),profit27=round(statistics.median(float(f['profit']) for f in a))))
write('round2.csv',summary)
write('round2_strategies.csv',strategies)
