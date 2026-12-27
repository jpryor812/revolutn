"""Summarize campaign.cpp CSV on stdin. Each trial contains four companies."""
import csv, sys, statistics as st
from itertools import groupby
from collections import defaultdict

styles='Generalist Bulk Botany Expansion Trade Military Recruiter Logistics Saver Luxury'.split()
rules=[(5,500,60),(5,500,90),(10,1000,90),(3,250,60),(4,250,90),(5,250,90),(5,500,30),(5,500,45),(3,250,90),(4,500,90),(10,1000,60),(5,500,90,10),(5,500,0),(10,1000,0),(5,500,75),(5,500,75,10)]
data=defaultdict(list)
csvin=csv.reader(sys.stdin)
assert next(csvin)[0]=='case'
for (case,num),rows in groupby(csvin,lambda r:(r[0],r[1])):
    world=[{} for _ in range(4)]
    for r in rows:
        f=world[int(r[2])]
        d=int(r[4])
        if d==27:
            f.update(style=int(r[3]),cash=float(r[5]),assets=float(r[6]),profit=float(r[7]),goals=int(r[10]),marks=int(r[11]),partners=int(r[13]),grown=int(r[15]),expired=int(r[16]),blocked=int(r[17]),freight=int(r[19]),liner=int(r[20]),negative=int(r[21]),loot=float(r[24]),sales=float(r[9]))
        if r[10]=='0':continue
        cash,cap,avg,longavg=map(float,r[5:9])
        for rule in rules:
            if rule in f:continue
            m,k,x=rule[:3]
            if cash>=k*1000 and cash+cap+x*(longavg if len(rule)>3 else avg)>=m*1e6:f[rule]=d
    assert d==45 and len({f['style'] for f in world})==4
    data[case].append(world)

def pct(seq):
    a=list(seq)
    return round(100*sum(a)/len(a),2)
def median(seq):
    a=list(seq)
    return round(st.median(a),2) if a else ''
def write(path,rows):
    with open(path,'w',newline='') as handle:
        w=csv.DictWriter(handle,fieldnames=list(rows[0]))
        w.writeheader()
        w.writerows(rows)
out=[];strategies=[];diag=[]
for case,worlds in data.items():
    firms=sum(worlds,[])
    for rule in rules:
        times=[min(f.get(rule,99) for f in world)+3 for world in worlds]
        out.append(dict(case=case,target_m=rule[0],stake_k=rule[1],multiple=rule[2],window=rule[3] if len(rule)>3 else 5,worlds=len(times),
            by23=pct(t<=23 for t in times),by30=pct(t<=30 for t in times),by45=pct(t<=45 for t in times),
            median_day=median(times) if median(times)<=45 else '>45',individual30=pct(f.get(rule,99)<=27 for f in firms)))
        if rule not in [rules[0],rules[1],rules[3],rules[4],rules[5]]:continue
        credits=[0]*10
        for world,t in zip(worlds,times):
            if t>45:continue
            winners=[f['style'] for f in world if f.get(rule,99)==t-3]
            for i in winners:credits[i]+=1/len(winners)
        for i,label in enumerate(styles):
            a=[f for f in firms if f['style']==i]
            if not a:continue
            strategies.append(dict(case=case,target_m=rule[0],stake_k=rule[1],multiple=rule[2],style=label,n=len(a),first45=round(100*credits[i]/len(a),2),eligible27=pct(f.get(rule,99)<=27 for f in a),marks27=pct(f['goals']>0 for f in a),cash27=median(f['cash'] for f in a),profit27=median(f['profit'] for f in a)))
    diag.append(dict(case=case,**{k:median(f[k] for f in firms) for k in 'cash assets profit sales loot marks partners'.split()},
        marks_ready=pct(f['goals']>0 for f in firms),cash_ready=pct(f['cash']>=500000 for f in firms),
        value90=pct(f['cash']+f['assets']+90*f['profit']>=5000000 for f in firms),
        cash_negative=pct(f['negative']>0 for f in firms),freighter=pct(f['freight']>0 for f in firms),liner=pct(f['liner']>0 for f in firms),
        blocked_pct=round(100*sum(f['blocked'] for f in firms)/sum(f['grown']+f['blocked'] for f in firms),2),
        expired_pct=round(100*sum(f['expired'] for f in firms)/sum(f['grown'] for f in firms),2)))
write('races.csv',out)
write('strategies.csv',strategies)
write('day27.csv',diag)
