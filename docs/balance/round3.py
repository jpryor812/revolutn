"""Summarize matched four-company campaigns from campaign.cpp round3."""
import csv, sys
from itertools import groupby
from statistics import median, mean
from collections import Counter

styles='Generalist Bulk Botany Expansion Trade Military Recruiter Logistics Saver Luxury'.split()
cities='Memphis StLouis Chicago Philadelphia Pittsburgh'.split()
def pct(values):return round(100*mean(values),2)
def output(filename,rows):
    with open(filename,'w',newline='') as file:
        w=csv.DictWriter(file,fieldnames=rows[0],lineterminator='\n')
        w.writeheader()
        w.writerows(rows)
summary=[];firms=[];markets=[];races=[]
for case,lines in groupby(csv.DictReader(sys.stdin),lambda r:r['case']):
    snapshots={27:[],30:[],45:[]}
    credits=Counter()
    times=[];seat=[]
    for trial,group in groupby(lines,lambda r:r['trial']):
        rows=[{k:int(v) for k,v in row.items() if k!='case'} for row in group]
        assert len(rows)==12
        for day in snapshots:
            a=[r for r in rows if r['day']==day]
            assert [r['id'] for r in a]==list(range(4))
            assert sum(r['feesOut']-r['feesIn'] for r in a)==0
            assert all(sum(r[c] for r in a)<=1 for c in cities)
            assert all(r['potential']==sum(r[k] for k in 'waiting stolen pack small large truck train'.split()) for r in a)
            snapshots[day].extend(a)
        days=[(r['qualified'] or 99)+3 for r in a]
        t=min(days)
        times.append(t)
        seat.append(1/days.count(t) if t<=45 and days[0]==t else 0)
        for r,day in zip(a,days):
            if day==t<=45:credits[r['style']]+=1/days.count(day)
    races.append(dict(case=case,worlds=len(times),median=median(times) if median(times)<=45 else '>45',
                      finish30=pct(t<=30 for t in times),finish45=pct(t<=45 for t in times),seat0first=pct(seat)))
    for day,a in snapshots.items():
        def total(k):return sum(r[k] for r in a)
        def anypct(k):return pct(r[k]>0 for r in a)
        def ratio(k):return round(100*total(k)/total('potential'),2)
        summary.append(dict(case=case,day=day,drivers=median(r['drivers'] for r in a),
           blocked=ratio('waiting'),robbed=ratio('stolen'),byRail=ratio('train'),
           builtRail=anypct('lines'),builtUS=anypct('usCost'),soldInland=anypct('inland'),
           paidTolls=anypct('feesOut'),avgTollsWorld=round(total('feesIn')/len(times)),
           liner=anypct('liner'),linerDelivered=anypct('linerPaid'),medianCash=round(median(r['cash'] for r in a)),
           avgInlandWorld=round(total('inland')/len(times)),**{k:ratio(k) for k in 'pack small large truck'.split()}))
        markets.append(dict(case=case,day=day,**{c:round(100*total(c)/len(times),2) for c in cities}))
    for i,name in enumerate(styles+['Seat0']):
        a=[r for r in snapshots[30] if (r['id']==0 if i==10 else r['style']==i)]
        if a: firms.append(dict(case=case,policy=name,n=len(a),first45=pct(seat) if i==10 else round(credits[i]*100/len(a),2),
             rail30=anypct('lines'),us30=anypct('usCost'),avgRailCost=round(total('islandCost')/len(a)),avgUSCost=round(total('usCost')/len(a)),
             avgInland=round(total('inland')/len(a)),avgDrivers=round(total('drivers')/len(a),2)))
for name,rows in [('races',races),('transport',summary),('markets',markets),('policies',firms)]:
    output('round3_'+name+'.csv',rows)
