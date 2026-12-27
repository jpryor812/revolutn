"""Run python3 docs/balance/check_scale.py from banana-company.
Arithmetic stress tests for proposals. No game code, save data or randomized campaign.
All money is in proposed game dollars. A crate is the same unit throughout.
"""
from math import ceil
from pathlib import Path
import json

COAST = dict(Havana=200, Miami=350, **{'New Orleans':600}, Houston=500,
             Boston=800, **{'New York':1500}, Liverpool=1800)
INLAND = [200,450,650,550,800,1000,1500]
MIX = [.40,.30,.15,.09,.04,.02]
LOW = [5,10,20,40,75,150]
HIGH = [10,20,40,75,150,250]
MID = [(a+b)/2 for a,b in zip(LOW,HIGH)]
DEMAND = sum(COAST.values())+sum(INLAND)
GOALS = [1_000_000,5_000_000,10_000_000]
assert abs(sum(MIX)-1)<1e-9 and DEMAND==10900
def blend(prices):
    return sum(x*p for x,p in zip(MIX,prices))
print('Coastal / all cities', sum(COAST.values()),DEMAND)
print('Proposed 6-tier mix extrapolated from New York to every city')
for prices in (LOW,MID,HIGH):
    p=blend(prices)
    print('Avg price %.3f | daily gross %.2f | equal share 30-day gross %.2f | worldwide 30-day gross %.2f' %
          (p,p*DEMAND,p*DEMAND*30/4,p*DEMAND*30))
print('Equal-share ceiling at midpoint, coastal only',sum(COAST.values())*blend(MID)*30/4)
print('Starting from $100 cash, excluding free assets and other income, 65% kept after costs')
for goal in GOALS:
    per=(goal-100)/30
    crates=per/.65/blend(MID)
    print('Target',goal,'net/day',round(per),'crates/day',ceil(crates),'global share %.1f%%' % (100*crates/DEMAND))
# Deliberately favorable instantaneous sale / unlimited loading, warehouse, fleet and orders.
# 5 days per period. Last two models vary the market access and retention.
print('Period-end sensitivity: average daily delivered volumes per five-day block')
volume=[30,150,450,900,1600,2600]
for capacity in [sum(COAST.values())/4,DEMAND/4]:
    for retention in [.5,.65,.8]:
        sold=sum(5*min(n,capacity) for n in volume)
        retained=sold*blend(MID)*retention
        print('daily quota %.1f | margin %.0f%% | crates %.1f | retained %.0f | multiplier for 5m %.2f' %
              (capacity,100*retention,sold,retained,4999900/retained))
print('Original $30 blend check, 2000 crates/day, five partners, $11k other costs')
print(2000*30*.85-11000)
# Scale tests from earlier design examples
print('96 plots example',20*3*4+8*3*4+32*5*4+24*5*4+12*3*4)
print('2 L5 farmers on 12 plots',12*1440/(360-2*30))
for cap in [4,12,24,48]:
    print('L8 driver, capacity',cap,'crates/day',cap*6,'vehicles for 1360/day',ceil(1360/(cap*6)))
print('30-day cash-only example, 1.6k per company, illustrative 65% retention')
print(1600*blend(MID)*30*.65)
# Current routes, no speed upgrades, average continuous sailings. Using base port hours.
ports=json.loads((Path(__file__).resolve().parents[2]/'data/trade.json').read_text())['ports']
weighted=sum(COAST[p['city']]*p['hours']/24 for p in ports)/sum(COAST.values())
print('Base coastal days weighted by proposed coastal demand',round(weighted,2))
for hold,upkeep in [(50,5),(250,75),(1000,1000),(3000,7500)]:
    print('hold',hold,'daily capacity @ coastal mix',round(hold/weighted,1),'cost per crate',round(upkeep*weighted/hold,2))
print('Full loads to fund a $7500 steamer with a free 50-crate schooner on $10 fruit at one full load/day, no other costs:',ceil((7500-100)/(50*10-5)))
print('Required late-game after-cost enterprise income, if $500k earned before final 10 days', (5000000-500000)/10)
print('Five-day block sensitivity to starting and specialty prices')
for case in (7500,1500):
    print('Days to fund', case,'at one 50-crate voyage/day, $7.50/fruit crate, less $5 upkeep only:',ceil((case-100)/(50*7.5-5)))
print('500-crate premium + luxury per-order caps are not daily demand limits')
print('Luxury world demand coast/all:', sum(COAST.values())*.02,DEMAND*.02)
for unit in (7.50,15,blend(MID)):
    for hold,fee in ((1000,1000),(3000,7500)):
        net=hold*unit*.85-8*fee
        print('8 days, 5 partners, before remaining expenses, price',unit,'hold',hold,'one full sailing net',round(net,2))
print('Alternative equipment scale, gross retained capital. No cash-flow gate applied.')
for i,cap in enumerate((sum(COAST.values())/4,DEMAND/4)):
    for name,price in [('constant midpoint',[blend(MID)]*6),('growing mix',[7.5,10,14,18,22,blend(MID)])]:
        gross=sum(5*min(n,cap)*p for n,p in zip(volume,price))
        print(('coast','all')[i],name, 'gross',round(gross), 'capital at 65% + $100', round(100+gross*.65))
