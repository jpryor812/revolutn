"""Read campaign.cpp round4 output. Keep seat-zero policy tests separate from fleet averages."""
import sys, csv
from statistics import mean, median
from itertools import groupby

def pct(it):return round(100*mean(it),2)
summary=[]; routes=[]
for case,lines in groupby(csv.DictReader(sys.stdin),lambda r:r['case']):
    companies=[];seat=[];times=[]
    for trial,group in groupby(lines,lambda r:r['trial']):
        a=[{k:int(v) for k,v in r.items() if k!='case'} for r in group]
        assert [r['day'] for r in a]==[30]*4+[45]*4
        companies.extend(a[:4])
        results=[(r['qualified'] or 99)+3 for r in a[4:]]
        t=min(results)
        times.append(t)
        seat.append(1/results.count(t) if results[0]==t<=45 else 0)
    def total(k):return sum(r[k] for r in rows)
    def anypct(k):return pct(r[k]>0 for r in rows)
    rows=companies
    if case in ('original','multi'):
        for k in ['pack','small','large','truck','train']:
            routes.append(dict(case=case,vehicle=k,companies=anypct(k),trips=total(k),additionalPickupsCrates=total('x'+k),
               waitingPct=round(100*total('waiting')/total('potential'),3),stolenPct=round(100*total('stolen')/total('potential'),3)))
    rows=companies[::4] if case.startswith(('seek','avoid')) else companies
    assert all(r['id']==0 for r in companies[::4])
    summary.append(dict(case=case,n=len(rows),owned=anypct('liner'),cashButStopped=pct(r['stop']>0 and not r['liner'] for r in rows),
        medianPurchase=median([r['liner'] for r in rows if r['liner']] or [0]),paid=anypct('paid'),
        paidLiverpool=anypct('paidAtlantic'),departures=total('sailings'),toLiverpool=total('atlantic'),
        avgLoad=round(total('loaded')/max(1,total('sailings'))),seatFirst45=pct(seat),
        by30=pct(t<=30 for t in times),medianFinish=median(times)))
for path,rows in [('round4.csv',summary),('round4_routes.csv',routes)]:
    with open(path,'w',newline='') as handle:
        w=csv.DictWriter(handle,fieldnames=rows[0],lineterminator='\n')
        w.writeheader();w.writerows(rows)
