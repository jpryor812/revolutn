// Standalone planning model. See README.md for units, concessions and omissions.
#include <algorithm>
#include <array>
#include <cassert>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <numeric>
#include <vector>
#include <string>
#include <cstdint>
using namespace std;
constexpr int N=4,D=45,P=7,K=6;
using Lot=array<int,K>;
int cap[]={50,250,1000,3000},price[]={350,1500,25000,200000},fee[]={3,20,200,1000};
const int demand[]={200,350,600,500,1500,800,1800}, inland[]={0,1000,1450,550,2150,0,0};
const int duration[]={1,1,2,2,4,4,8}, tier[]={0,0,1,1,2,2,3};
const double mix[]={.4,.30,.15,.09,.04,.02},lo[]={8,15,30,60,125,250},hi[]={15,25,50,100,200,400};
const int maxOrder[]={3000,2500,1500,750,500,500};
const int yieldPer[]={1,2,3,5,10},improve[]={0,250,1500,7500,30000};
const int research[]={30,30,50,75,50,50,75,100}, unlock[]={1,2,3,4,4,4,4,5};
const int goal[]={15,30,50,4,50,100,5,10,5,300,10,5,5000,6,1000,1,2,3,4,5,16,32,1000,6,8};
const char* name[]={"Generalist","Bulk","Botany","Expansion","Trade","Military","Recruiter","Logistics","Saver","Luxury"};
struct Policy{int target,lab,drivers,guard;double reserve,loot,invest;array<double,K> weights;};
const Policy policies[]={
 {5,3,5,3,1,1,1,{26,24,20,16,9,5}},
 {5,2,5,3,1,1,1.3,{45,40,10,5,0,0}},
 {4,5,5,3,1,1,1,{15,15,19,23,19,9}},
 {7,3,5,2,.8,1,1,{24,24,20,16,10,6}},
 {5,3,5,3,1,1,.88,{13,22,25,20,13,7}},
 {5,3,5,5,1,1.65,1,{26,24,20,16,9,5}},
 {5,3,5,3,1,1,1,{23,24,20,17,10,6}},
 {5,3,8,3,1,1,1.1,{26,24,20,16,9,5}},
 {4,3,5,3,3,1,1,{26,24,20,16,9,5}},
 {4,5,5,2,1,1,1,{2,3,5,10,35,45}}
};
struct Case{const char* label;int market=15000;double ship=1,farm=1;bool ports=false,pool=false;int shock=0;double loot=1,skill=0;bool save=false;int stop=4000;double bulk=1,delay=1;
 int wholesale=0, labCap=0, linerPrice=200000, express=0;
 bool tryLiner=false,solo=false,softRecruit=false;};
Case config;
bool second=false;
uint64_t seed;
// Key random draws by event. A single changed purchase doesn't re-roll the world.
double draw(int day,int id,int key){
 uint64_t x=seed*0x9e3779b97f4a7c15ULL+day*1000003+id*10007+key;
 x=(x^(x>>30))*0xbf58476d1ce4e5b9ULL;x=(x^(x>>27))*0x94d049bb133111ebULL;
 return ((x^(x>>31))>>11)*0x1.0p-53;
}
int sum(const Lot& x){return accumulate(x.begin(),x.end(),0);}
struct Boat{int type,due=0,n=0;double pay=0;int bids=0;double cost=0;bool liverpool=false;};
#include "freight.h"
bool fifth=false;
struct Rules{bool goods=true,welfare=true,pressure=true,adapt=true,routes=true,bidding=true,failure=true,industry=false,requireIndustry=false;
 int budget=16,required=20,credit=0,stake=500000;bool shock=false,easier=false; double staple=1,spot=1;int bulkRate=40;bool reliable=false;int quota=900; } rules;
struct Farm{int plots,level=0,vehicles=0,loyal=75,age=0,site=-1; Route route{};int host=-1;bool shared=false;};
struct Firm{
 int id,style;Policy pol;
 vector<Boat> fleet{{0}};
 vector<Farm> farms{{4},{8}}; // HQ and first partner
 Lot inv[6]{};
 double cash=100,capital=0,total=0,best=0,recent[10]{},revenue=0,op=0,loot=0,stockcost=0;
 int people=6,heroes=0,lab=0,points=0,var=0,highest=0,towers=0;
 int won=0,guards=0,kos=0,army=0,bandit=0,orders=0,bids=0,grown=0,expired=0,blocked=0,lost=0;
 int storage=16,cold=2,maxTrees=0,first[4]{1,0,0,0},firstGoals=0,moneyTrouble=0,harvest=0;
 bool marks[25]{};int goals=0,minimum=0;
 double dayIncome=0,maintenance=0;
 int count(){return int(farms.size())-1;}
 int stock(){int a=0;for(auto &x:inv)a+=sum(x);return a;}
 int plots(){int n=0;for(const auto& f:farms)n+=f.plots;return n;}
 int drivers(){int n=0;for(const auto& f:farms)if(f.host==-1)n+=f.vehicles;return n;}
 double mean(int d,int w){double a=0;for(int i=0;i<w;i++)a+=recent[(d+10-i)%10];return a/w;}
 double buffer(){return pol.reserve*max(20.,maintenance*1.5);}
 bool buy(double v,bool asset=true){
   if(cash<v+buffer())return false;
   cash-=v;if(asset)capital+=v;return true;
 }
 #include "round5.inc"
 #include "transport.inc"
 int multi[5]{},extraCargo[5]{},afford=0,stopped=0,sailings=0,loaded=0,atlantic=0,paidAtlantic=0;
 #include "circuits.inc"
 void start(int d){
   op=dayIncome=0;
   if(fifth){hours=rules.budget;shutdown=0;if(rules.shock&&d==8)cash-=5000;}
   for(auto &b:fleet)if(b.due==d){
     if(third&&b.type==3){stats.linerPaid++;if(b.liverpool)paidAtlantic++;}
     double paid=b.pay; revenue+=paid;dayIncome+=paid;
     double tax=config.shock==2&&d>=20&&d<25?.2:0.;
     op+=paid*(1-.03*count()-tax);
     delivered+=b.n;orders++;bids+=b.bids;b.due=0;
   }
   if(third&&exp3.handoff){
     double receipt=net.invoices[d][id];revenue+=receipt;dayIncome+=receipt;
     op+=receipt*(1-.03*count());
   }
   // Company pays each active role once. Approximate non-driving duties by blended wage.
   maintenance=drivers()*(3+1+.5*(pol.drivers-1))+2*(people-drivers())+heroes*5+storage*.01;
   for(auto b:fleet)maintenance+=fee[b.type]*config.ship;
   if(third){
     maintenance-=drivers()*3;
     for(auto& f:farms)maintenance+=f.route.running();
     op+=net.transfers[d][id];stats.tollIn+=net.received[d][id];
     stats.tollOut+=net.received[d][id]-net.transfers[d][id];stats.inlandSold+=net.arrivals[d][id];
   }
   op-=maintenance;cash+=op;
   double found=0;
   if(d<=3)found=15+draw(d,id,1)*42;
   else if(draw(d,id,2)<pol.loot*.23)found=(d<10?180:d<20?1200:5000)*(.4+draw(d,id,3));
   if(found&&!spend(3))found=0;
   found*=config.loot;cash+=found;loot+=found;
   
   expired+=sum(inv[0]);
   for(int i=0;i<5;i++)inv[i]=inv[i+1];
   inv[5]={};
   if(config.shock==3&&d==20)for(auto &x:inv)for(auto &q:x){int n=int(q*.3);expired+=n;q-=n;}
   if((d>=4&&(d-4)%3==0)||d<=2){
     int n=d<4?6:24+16*((d-4)/3);
     double risk=clamp(.25+.001*n-.037*pol.guard-.04*towers-config.skill,.03,.85);
     if(fifth){
       if(!spend(3))risk+=.15;
       if(rules.pressure)risk+=attention*.002;
     }
     bool safe=draw(d,id,4)>risk;
     if(safe&&d>=4)won++;
     int k=safe?n:int(n*.55);kos+=k;guards+=int(k*(.48+pol.guard*.055));
     if(!safe&&fifth&&rules.pressure){
       damage++;shutdown=1;
       if(towers)towers--;
     }
     if(!safe){double loss=max(18.,.12*dayIncome);cash-=loss;op-=loss;
       for(auto &x:inv)for(auto &q:x){int n=q/4;lost+=n;q-=n;}}
     for(int j=1;j<=count();j++)farms[j].loyal+=safe?8:-15;
   }
   if(d>1&&draw(d,id,5)<.44*pol.loot&&spend(4)){if(draw(d,id,6)<.55)army++;else bandit++;kos+=9;}
   operate(d);
   if(d>1 && people<55 && draw(d,id,7)<(style==6?(config.softRecruit?.85:.96):.76) && buy(25+people*2)) people+=2;
   if(d>=2 && towers<d/6 && build(150+100*towers,5,3,2))towers++;
   if(lab<pol.lab && people>=3+pol.guard+lab+drivers()+labor && build(80+lab*80,6,3,2))lab++;
   int science=lab*3+heroes;
   if(config.labCap&&science>config.labCap)science=config.labCap+(science-config.labCap)/3;
   points+=science;
   if(var<8&&points>=ceil(research[var]*(var>=3?config.delay:1))){points-=int(ceil(research[var]*(var>=3?config.delay:1)));var++;farms[0].plots+=2;}
   // Shared discovery pressure approximated by a rival finding a neglected partner.
   for(int j=count();j>0;j--){
     auto &f=farms[j];f.age++;
     f.loyal=min(100,f.loyal+(dayIncome>0?1:0)+(towers+pol.guard>=count()?1:-2));
     bool force=config.shock==1&&d==20&&j==1;
     if((fifth&&rules.pressure&&f.loyal<=25)||force||(f.age>5&&f.loyal<55&&draw(d,id,50+j)<.07)){
       capital=max(0.,third?capital-f.route.investment:capital*.965);
       farms.erase(farms.begin()+j);lostVillage++;
     }
   }
 }
 int lostVillage=0,delivered=0,booked=0,filled=0,expressTrips=0,earned=0;
 void invest(int d){
   if(d==1)return;
   if(d>=3&&farms[0].plots<12+2*var&&buy(farms[0].plots<8+2*var?25:50))farms[0].plots+=4;
   // Forecast production in a day for next investments. Farmers assigned to routes do not work HQ.
   int potential=0;
   for(const auto& f:farms)potential+=4*f.plots*yieldPer[f.level];
   int capacity=0;
   for(auto b:fleet)capacity+=cap[b.type];
   int desired=potential*(style==4?3:2);
   if(fleet.size()==6&&highest<2&&potential>=210)desired=max(desired,capacity+1);
   if((config.save||style==8)&&highest>=2&&capacity>=config.stop)desired=0;
   bool trial=config.tryLiner&&(!config.solo||id==0)&&highest==2&&capacity>=3000&&cash>=price[3]+buffer()&&d>=17;
   if(fourth&&highest==2&&cash>=price[3]+buffer()&&potential>=1000){
     if(!afford)afford=d;
     if(desired==0&&!stopped)stopped=d;
     if(test4.buyer==1&&id==0&&d>=17)trial=true;
     // Reconsider the cap only for a refrigerated fleet with a surplus in storage.
     if(test4.buyer==4&&d>=17&&d+int(round(8*test4.duration))<=27){
       int fresh=0;
       for(int age=1;age<cold;age++)fresh+=sum(inv[age]);
       if(cold>=4&&fresh>=cap[3]*.65&&cash>=price[3]+maintenance*5)trial=true;
     }
     if(test4.buyer==3&&d>=17&&d<=25&&cold>=4&&stock()>=1000)trial=true;
   }
   if(trial||capacity<desired||fleet.size()<2){
     int small=-1;
     for(int j=0;j<(int)fleet.size();j++)if(fleet[j].due==0&&(small<0||fleet[j].type<fleet[small].type))small=j;
     for(int t=3;t>=0;t--){
       if(t==3&&fourth&&id==0&&test4.buyer==2)continue;
       if(t==3&&potential<1000&&!trial)continue;
       if(trial&&t!=3)continue;
       if(t==2&&potential<210)continue;
       if(t==0&&fleet.size()>=3)continue;
       bool replace=fleet.size()==6;
       if(replace&&(small<0||fleet[small].type>=t))continue;
       if(!buy(price[t]*config.ship))continue;
       if(replace){capital=max(0.,capital-fleet[small].cost);fleet[small]={t,0,0,0,0,price[t]*config.ship};}
       else fleet.push_back({t,0,0,0,0,price[t]*config.ship});
       highest=max(highest,t);if(!first[t])first[t]=d;break;
     }
   }
   for(int j=0;j<(int)farms.size();j++){
     auto &f=farms[j];
     if(f.level<4 && f.age+d*(j==0)>=2 && potential<max(150.,capacity*pol.invest) && buy(improve[f.level]*config.farm))f.level++;
     if(j==0)continue;
     if(third){transport(f,d);continue;}
     int trips=24*1440/(360-15*pol.drivers);
     if(f.vehicles*trips<4*f.plots*yieldPer[f.level]&&drivers()<people-2-pol.guard-lab&&buy(150))f.vehicles++;
   }
   if(storage<potential*1.25&&build(50+storage*.4,8,2,2))storage+=max(40,storage/2);
   if(cold<6&&potential>=100&&build(500*(cold/2),3,8,0))cold+=2;
 }
 void produce(int d){
   int amount=0;array<int,9> waiting{};
   int farmers=clamp(people-pol.guard-lab-drivers()-1-labor,0,6);
   for(int j=0;j<(int)farms.size();j++){
     auto &f=farms[j];
     int cycle=j?360:360-farmers*20;
     double q=1440.*f.plots*yieldPer[f.level]/cycle;
     if(!j&&!farmers&&d>1)q=8; // owner can hand pick
     if(fifth){
       if(j&&shutdown)q=0;
       else q*=clamp(1.+(joy-55)*.004-.03*damage,.5,1.15);
     }
     if(d==1)q=j?0:8;
     if(j&&f.age==0)q=0;
     int units=int(q+draw(d,id,100+j));
     if(j&&fourth&&test4.multi){waiting[j]=units;continue;}
     if(j&&third)units=haul(f,d,units);
     else if(j){
       int moved=int(24*f.vehicles*1440./(360-15*pol.drivers)+draw(d,id,130+j));
       if(draw(d,id,160+j)<.065){moved=max(0,moved-24);f.loyal-=3;}
       blocked+=max(0,units-moved);units=min(units,moved);
     }
     amount+=units;
   }
   if(fourth&&test4.multi)amount+=collect(d,waiting);
   harvest=amount;
   // One-day replant lag approximated by limiting new volume to prior investment.
   int available=storage-stock();for(auto b:fleet)if(!b.due)available+=cap[b.type];
   int n=min(amount,available);blocked+=amount-n;
   int top=var?unlock[var-1]:0;
   auto w=pol.weights;double denom=accumulate(w.begin(),w.begin()+top+1,0.);
   int left=n;
   for(int k=top;k>=0;k--){
     int add=k?int(n*w[k]/denom+draw(d,id,230+k)):left;
     add=min(left,add);inv[cold-1][k]+=add;left-=add;
   }
   grown+=n;
 }
 void finish(int d){
   // Unloaded excess stays on trees; allocation always uses older stock first.
   int extra=max(0,stock()-storage);
   blocked+=extra;grown-=extra;
   for(int k=0;k<K;k++){int back=min(extra,inv[cold-1][k]);inv[cold-1][k]-=back;extra-=back;}
   assert(!extra&&stock()<=storage);
   int accounted=delivered+expired+lost+stock();
   for(auto b:fleet)if(b.due) accounted+=b.n;
   if(third)assert(drivers()<=max(0,people-2-lab-pol.guard)&&capital>=-.01);
   assert(accounted==grown && drivers()+lab<=people && fleet.size()<=6);
   if(cash<0)moneyTrouble++;
   total+=op;best=max(best,op);recent[d%10]=op;
   int progress[]={people,people,int(cash>=0?55:35),heroes,people,kos,army,bandit,won,guards,orders,bids,int(total),int(fleet.size()),int(best),count(),count(),count(),count(),count(),plots(),plots(),grown,var,var};
   if(fifth){evaluate(d,progress);return;}
   goals=0;minimum=5;
   for(int i=0;i<25;i+=5){int n=0;for(int j=i;j<i+5;j++){marks[j]|=progress[j]>=goal[j];n+=marks[j];}
     goals+=n;minimum=min(minimum,n);}
   if(!firstGoals&&goals>=20&&minimum>=3)firstGoals=d;
 }
};

struct Market{
 #include "board.inc"
 Lot left[D+10][P+5]{};
 double rate[D+10][P+5][K]{};
 void init(){
   for(int d=1;d<D+10;d++)for(int p=0;p<P+(third?5:0);p++)for(int k=0;k<K;k++){
     const double size=third?(p<P?demand[p]*config.market/10900.:linkUS[p-P].demand):(d<18||config.ports?demand[p]:demand[p]+inland[p])*config.market/10900.;
     left[d][p][k]=int(size*mix[k]+draw(d,p,250+k));
     if(fifth&&rules.bidding&&d>6&&draw(d,p,350+k)>.90)left[d][p][k]=0;
     rate[d][p][k]=lo[k]+(hi[k]-lo[k])*draw(d,p,270+k);
     if(fifth)rate[d][p][k]*=rules.spot*(k<2?rules.staple:1);
   }
 }
 // A single additional distributor books five daily staple loads, with no duplicate awards.
 int supplier=-1,until=0;
 void contract(Firm* firms,int d,const array<int,N>& turn){
   if(!config.wholesale||d<14)return;
   constexpr int quota=900;
   auto ready=[](Firm& f){
     int n=0;for(auto x:f.inv)n+=x[0]+x[1];return n;
   };
   if(d>until){
     supplier=-1;
     int best=quota-1;
     for(int i:turn){
       auto &f=firms[i];
       bool ship=false;
       for(auto b:f.fleet)if(!b.due&&b.type==2)ship=true;
       int n=ready(f);
       if(ship&&n>best){supplier=i;best=n;}
     }
     if(supplier<0)return;
     until=d+4;
   }
   auto &f=firms[supplier];f.booked++;
   for(auto &b:f.fleet)if(!b.due&&b.type==2&&ready(f)>=quota){
     int left=quota;
     for(auto &x:f.inv)for(int k=0;k<2;k++){
       int n=min(left,x[k]);left-=n;x[k]-=n;
     }
     assert(!left&&quota<=cap[b.type]);f.filled++;
     b.due=d+1;b.n=quota;b.pay=quota*config.wholesale;b.bids=0;
     return;
   }
   double penalty=quota*config.wholesale*.1;
   f.cash-=penalty;f.op-=penalty;
 }
 // Consolidate orders by gateway. Allocate highest net price first within each tier.
 void dispatch(Firm& f,Boat& b,int d){
   struct Manifest {Lot cargo[12]{};int eta=0,qty=0;double score=0; } best;
   for(int p=0;p<P;p++){
     if(tier[p]>b.type)continue;
     int time=max(1,int(round(duration[p]*(b.type==3?test4.duration:b.type==1?.8:1.))));
     Manifest m;m.eta=d+time;
     double value=0;
     for(int k=K-1;k>=0&&m.qty<cap[b.type];k--){
       struct Order{int city,age;double price;} list[6];
       int n=0;
       for(int c=p;c<12;c=c==p?7:c+1){
         bool rail=c>=P;
         if(rail&&(linkUS[c-P].port!=p||net.owner[c-P]<0||net.opens[c-P]>d))continue;
         int age=f.cold>=4?(time-1+rail)/2:time-1+rail;
         if(age>=f.cold)continue;
         double quote=rate[m.eta+rail][c][k]*(rail?exp3.inlandPrice:1)-(rail?net.fee(c-P,f.id):0);
         if(quote<=0)continue;
         int j=n++;
         while(j&&list[j-1].price<quote){list[j]=list[j-1];j--;}
         list[j]={c,age,quote};
       }
       int stock[6];for(int a=0;a<6;a++)stock[a]=f.inv[a][k];
       for(int j=0;j<n;j++){
         auto o=list[j];
         int room=min({cap[b.type]-m.qty,left[m.eta+(o.city>=P)][o.city][k],maxOrder[k]});
         for(int a=o.age;a<f.cold&&room;a++){
           int q=min(stock[a],room);stock[a]-=q;room-=q;m.qty+=q;
           m.cargo[o.city][k]+=q;value+=q*o.price;
         }
       }
     }
     if(p==6&&m.qty>=1000)value+=config.express;
     m.score=value/time;
     if(m.score>best.score)best=m;
   }
   if(!best.qty)return;
   b.liverpool=sum(best.cargo[6])>0;
   if(b.type==3){f.sailings++;f.loaded+=best.qty;f.atlantic+=b.liverpool;}
   b.pay=0;b.due=best.eta;b.n=best.qty;
   assert(b.n<=cap[b.type]);
   b.bids=!fifth&&d>=3&&b.n>=20&&draw(d,f.id,301+int(&b-&f.fleet[0]))<.32;
   // Fill longest shelf-life requirements first so the coast can take older fruit.
   for(int c=11;c>=0;c--){
     int qty=sum(best.cargo[c]);if(!qty)continue;
     int eta=best.eta+(c>=P),age=f.cold>=4?(eta-d-1)/2:eta-d-1;
     double gross=0;
     for(int k=0;k<K;k++){
       int q=best.cargo[c][k];assert(q<=left[eta][c][k]&&q<=maxOrder[k]);
       left[eta][c][k]-=q;gross+=q*rate[eta][c][k];
       for(int a=age;a<f.cold&&q;a++){int take=min(q,f.inv[a][k]);q-=take;f.inv[a][k]-=take;}
       assert(!q);
     }
     if(c>=P){
       net.fee(c-P,f.id,qty,eta);net.arrivals[eta][f.id]+=qty;
       net.invoices[eta][f.id]+=gross*exp3.inlandPrice;
     }else b.pay+=gross;
     if(c==6&&qty>=1000){b.pay+=config.express;f.expressTrips++;}
   }
 }
 void sail(Firm& f,int d){
   // Highest-value compatible cargo per available ship-day. One port per boat.
   auto& fleet=f.fleet;
   stable_sort(fleet.begin(),fleet.end(),[](Boat a,Boat b){return a.type>b.type;});
   for(auto &b:fleet){
     if(b.due)continue;
     if(third&&exp3.handoff){
       dispatch(f,b,d);continue;
     }
     int bestPort=-1,qty=0,arrival=0;
     double best=0,pay=0;
     Lot cargo{};
     for(int p=0;p<P+(third?5:0);p++){
       int port=p,toll=0;
       if(p>=P){
         int j=p-P;
         if(net.owner[j]<0||net.opens[j]>d)continue;
         toll=net.fee(j,f.id);
         if(toll&&!exp3.access)continue;
         port=linkUS[j].port;
       }
       if(tier[port]>b.type)continue;
       int time=max(1,int(round(duration[port]*(b.type==3?.7:b.type==1?.8:1.))));
       if(p>=P)time++;
       int eta=d+time;
       int needage=f.cold>=4?(time-1)/2:time-1;
       if(needage>=f.cold)continue;
       Lot proposal{};int room=cap[b.type];double value=0;
       for(int k=K-1;k>=0&&room;k--){
         int stock=0;for(int j=needage;j<f.cold;j++)stock+=f.inv[j][k];
         int n=min({room,stock,left[eta][p][k],maxOrder[k]});
         if(n==0)continue;
         double reward=n*rate[eta][p][k]*(k<2&&n>=100?config.bulk:1.);
         if(!config.pool){if(reward<=value)continue;proposal={};value=0;}
         else room-=n;
         proposal[k]=n;value+=reward;
       }
       if(p==6&&sum(proposal)>=1000)value+=config.express;
       if(p>=P)value*=exp3.inlandPrice;
       double netValue=value-toll*sum(proposal);
       if(netValue/time>best){best=netValue/time;pay=value;cargo=proposal;bestPort=p;arrival=eta;qty=sum(cargo);}
     }
     if(bestPort<0)continue;
     int time=arrival-d;
     int needage=f.cold>=4?(time-1)/2:time-1;
     for(int k=0;k<K;k++){
       auto &limit=left[arrival][bestPort][k];
       assert(cargo[k]<=limit&&cargo[k]<=maxOrder[k]);limit-=cargo[k];
       for(int a=needage;a<f.cold;a++){int q=min(cargo[k],f.inv[a][k]);f.inv[a][k]-=q;cargo[k]-=q;}
       assert(!cargo[k]);
     }
     assert(qty<=cap[b.type]);
     if(bestPort>=P){
       net.fee(bestPort-P,f.id,qty,arrival);net.arrivals[arrival][f.id]+=qty;
     }
     if(bestPort==6&&qty>=1000){f.expressTrips++;f.earned+=config.express;}
     b.due=arrival;b.n=qty;b.pay=pay;b.bids=d>=3&&qty>=20&&draw(d,f.id,301+int(&b-&fleet[0]))<.32;
   }
 }
};
void run(int trial){
 if(third)net=Network{};
 seed=trial+1;
 int qual[N]{};
 Firm firms[N];
 Market m;m.init();
 int styles[]={0,1,2,3,4,5,6,7,8,9};
 // Each policy occupies each seat once per block of ten, with different opponent combinations.
 seed=trial/10+100000;
 for(int j=9;j>0;j--)swap(styles[j],styles[int(draw(0,1,j)*(j+1))]);
 for(int i=0;i<10;i++)styles[i]=(styles[i]+trial%10)%10;
 seed=trial+1;
 for(int i=0;i<N;i++){
   auto& f=firms[i];f.id=i;f.style=styles[i];f.pol=policies[f.style];
 }
 // Sixteen sites in addition to each company's opening partner. Each candidate must discover its own.
 bool seen[N][16]{};int claimed=0;bool occupied[16]{};
 for(int day=1;day<=D;day++){
   array<int,N> turn={0,1,2,3};
   sort(turn.begin(),turn.end(),[&](int a,int b){return draw(day,a,401)<draw(day,b,401);});
   double leader=0;for(auto &f:firms)leader=max(leader,f.revenue);
   for(auto &f:firms){f.start(day);f.respond(day,leader);claimed+=f.count();for(const auto& farm:f.farms)if(farm.site>=0)occupied[farm.site]=true;}
   if(day>=4 && day%2==0){
     int winner=-1;double best=0;
     for(auto& f:firms){
       double bid=(f.style==6?(config.softRecruit?1.25:1.6):1)*draw(day,f.id,402);
       if(f.cash>=100+f.buffer()&&bid>best&&f.spend(1)){winner=f.id;best=bid;}
     }
     if(winner>=0&&firms[winner].buy(100,false))firms[winner].heroes++;
   }
   for(int i:turn){
     auto &f=firms[i];
     if(day>=3&&f.count()<f.pol.target&&claimed<20){
       if(draw(day,i,403)<(f.style==3?.7:.42)&&f.spend(3)){
         int start=int(16*draw(day,i,404));
         for(int idx=0;idx<16;idx++){int j=(idx+start)%16;if(!occupied[j]&&!seen[i][j]){seen[i][j]=true;break;}}
       }
       for(int j=0;j<16;j++)if(!occupied[j]&&seen[i][j]&&day%2==(i%2)){
         int mode=j%3;
         if(f.spend(mode==2?1:4)&&draw(day,i,410+j)<(mode==2?.94:clamp(.68+.035*f.pol.guard+config.skill,.15,.98))&&f.buy(mode==2?300:110,false)){
           f.farms.push_back({12+4*(j%4),0,0,75-10*mode,0,j});claimed++;occupied[j]=true;
           for(auto &found:seen)found[j]=false;
         }
         break;
       }
     }
     f.schedule();f.staffRoutes();f.invest(day);f.produce(day);
   }
   if(third)for(int i:turn)firms[i].finance(day);
   if(fifth&&rules.bidding)m.board(firms,day);else m.contract(firms,day,turn);
   // Rotate priority by day to avoid permanently favoring any one company.
   for(int i:turn){auto &f=firms[i];m.sail(f,day);f.finish(day);}
   for(auto &f:firms){
     if(fifth){
       f.palace(day);
       assert(f.hours>=0&&f.wood>=0&&f.metal>=0&&f.stone>=0);
       if(day==30||day==45){
         printf("%s,%d,%d,%d,%d",config.label,trial,f.id,f.style,day);
         for(int x:{f.firstGoals,f.qualified,f.wonDay,f.declares,f.failed,f.goals,f.minimum,f.awards,f.bids,f.missed,f.offersBid,f.shortage,f.denied,f.debtDays,f.recovered,f.workersLost,f.lostVillage,f.merged,f.drivers(),f.stats.lines,f.ownedUS,f.first[3],f.adaptations,int(f.cash),int(f.mean(day,5)),f.joy,f.count(),f.orders,f.grown,f.earlyMarks,f.earlyMoney,f.blockedGroups[0],f.blockedGroups[1],f.blockedGroups[2],f.blockedGroups[3],f.blockedGroups[4],f.blockedGroups[5],f.parked,f.insolvencies,f.savedFromBankruptcy,f.resolves,m.issued,m.contested,m.expiredOffers})printf(",%d",x);
         puts("");
       }
       continue;
     }
     if(third){
       if(!qual[f.id]&&f.firstGoals&&f.cash>=500000&&f.cash+f.capital+75*f.mean(day,5)>=5000000)qual[f.id]=day;
       if(fourth){
         if(day==30||day==45){
           printf("%s,%d,%d,%d,%d",config.label,trial,f.id,day,qual[f.id]);
           for(int x:{f.first[3],f.afford,f.stopped,f.sailings,f.loaded,f.atlantic,f.paidAtlantic,f.stats.linerPaid,f.stats.harvested,f.stats.unmoved,f.stats.robbed,f.stats.lines,f.drivers(),int(f.cash)})printf(",%d",x);
           for(int x:f.multi)printf(",%d",x);
           for(int x:f.extraCargo)printf(",%d",x);
           puts("");
         }
         continue;
       }
       if(day==27||day==30||day==45){
         auto& a=f.stats;
         printf("%s,%d,%d,%d,%d,%d",config.label,trial,f.id,f.style,day,qual[f.id]);
         for(int x:{f.drivers(),a.harvested,a.unmoved,a.robbed,a.hits,a.lines,a.railSpent,a.usSpent,a.tollIn,a.tollOut,a.inlandSold,f.first[3],a.linerPaid,int(f.cash),int(f.mean(day,5)),f.firstGoals,f.grown,f.expired,f.blocked})printf(",%d",x);
         for(int x:a.vol)printf(",%d",x);
         for(int x:a.purchased)printf(",%d",x);
         for(int owner:net.owner)printf(",%d",int(owner==f.id));
         puts("");
       }
       continue;
     }
     if(second){
       if(!qual[f.id]&&f.firstGoals&&f.cash>=500000&&f.cash+f.capital+75*f.mean(day,5)>=5000000)qual[f.id]=day;
       if(day==27||day==45)printf("%s,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%.2f,%.2f,%d,%d,%d\n",config.label,trial,f.id,f.style,day,qual[f.id],f.first[3],f.booked,f.filled,f.expressTrips,f.earned,f.cash,f.mean(day,5),f.firstGoals,f.grown,f.expired);
       continue;
     }
     printf("%s,%d,%d,%d,%d,%.2f,%.2f,%.2f,%.2f,%.2f,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%.2f,%.2f,%d,%d,%d\n",
       config.label,trial,f.id,f.style,day,f.cash,f.capital,f.mean(day,5),f.mean(day,10),f.revenue,f.firstGoals,f.goals,f.minimum,f.count(),f.var,f.grown,f.expired,f.blocked,f.first[1],f.first[2],f.first[3],f.moneyTrouble,f.stock(),f.lostVillage,f.loot,f.op,f.orders,f.drivers(),f.lost);
   }
   if(third)assert(accumulate(net.transfers[day],net.transfers[day]+N,0)==0);
   claimed=0;fill(occupied,occupied+16,false);
 }
}
int main(int argc,char** argv){
 int runs=argc>1?atoi(argv[1]):100;
 vector<Case> cases={{"base"},{"low",10900},{"high",20000},{"coast",15000,1,1,true},
 {"pooled",15000,1,1,false,true},{"ships50",15000,.5},{"farm50",15000,1,.5},
 {"loss",15000,1,1,false,false,1},{"tax",15000,1,1,false,false,2},
 {"spoil",15000,1,1,false,false,3},{"noLoot",15000,1,1,false,false,0,0},
 {"save",15000,1,1,false,false,0,1,0,true},{"mixedSave",15000,1,1,false,true,0,1,0,true},
 {"earlySave",15000,1,1,false,false,0,1,0,true,2000},{"earlyPool",15000,1,1,false,true,0,1,0,true,2000},{"bulk25",15000,1,1,false,true,0,1,0,true,4000,1.25},
 {"bulk50",15000,1,1,false,true,0,1,0,true,4000,1.5},
 {"delay",15000,1,1,false,true,0,1,0,true,4000,1,1.5},
 {"both",15000,1,1,false,true,0,1,0,true,4000,1.25,1.5},
 {"poolHigh",20000,1,1,false,true},
 {"oldFleet",15000,1,1,false,true,0,1,0,true},
 {"rookie",15000,1,1,false,false,0,1,-.15},{"expert",15000,1,1,false,false,0,1,.12}};
 fifth=argc>=3&&string(argv[2])=="round5";
 if(fifth){
   third=fourth=true;
   puts("case,trial,id,style,day,marksDay,qualified,win,attempts,failures,marks,minimum,awards,bids,misses,quotes,shortage,denied,debt,recovered,departures,partnersLost,merged,drivers,lines,us,liner,adapt,cash,profit,joy,partners,orders,grown,marks27,money27,villageGap,armyGap,econGap,partnerGap,farmGap,industryGap,parked,bankruptcies,bankruptRecovery,resolves,issued,contested,expired");
   for(string label:{"full","industry","mandatory","freeMaterials","unlimited","noPressure","noWelfare","static","dedicated","noFailure","light","stress","eighteen","credit","creditCash","credit3","credit4","crisis","staples","goals","income","growth","growth15","growth25","growth35","growthIndustry","growthCrisis","growthMoreBulk","reliable","reliable2","reliable3","reliable4","reliableCrisis","reliableGoals"}){
     if(argc>3&&label!=argv[3])continue;
     config=Case{label.c_str()};config.pool=config.save=config.softRecruit=true;
     config.market=20000;config.wholesale=40;config.labCap=9;config.express=100000;price[3]=100000;
     exp3=Experiment{};exp3.handoff=true;exp3.track=.5;exp3.build=.25;exp3.inlandPrice=1.5;exp3.toll=8;
     test4=ShippingTest{};test4.buyer=4;test4.duration=.5;
     rules=Rules{};
     rules.industry=label=="industry"||label=="mandatory";
     rules.requireIndustry=label=="mandatory";
     rules.goods=label!="freeMaterials";rules.welfare=label!="noWelfare";
     rules.pressure=label!="noPressure";rules.adapt=label!="static";
     rules.routes=label!="dedicated";rules.failure=label!="noFailure";
     if(label=="eighteen")rules.required=18;
     if(label.find("credit")==0)rules.credit=label=="credit3"?3:label=="credit4"?4:2;
     if(label=="creditCash")rules.stake=400000;
     if(label=="crisis")rules.shock=true;
     if(label=="staples"){rules.staple=1.5;rules.bulkRate=50;}
     if(label=="goals")rules.easier=true;
     if(label=="income")rules.spot=1.2;
     if(label.find("growth")==0){
       rules.credit=2;rules.easier=true;
       rules.spot=label=="growth15"?1.15:label=="growth25"?1.25:label=="growth35"?1.35:1;
       rules.staple=label=="growthMoreBulk"?1.65:1.35;rules.bulkRate=50;
       if(label=="growthIndustry")rules.industry=true;
       if(label=="growthCrisis")rules.shock=true;
     }
     if(label=="unlimited")rules.budget=100;
     if(label=="light")rules.budget=20;
     if(label=="stress"){rules.budget=12;config.skill=-.12;}
     if(label.find("reliable")==0){
       rules.credit=2;rules.easier=label!="reliableGoals";rules.reliable=true;
       rules.staple=label=="reliable3"?1.5:1.35;
       rules.bulkRate=label=="reliable2"?65:50;
       rules.quota=label=="reliable4"?1000:900;
       rules.shock=label=="reliableCrisis";
     }
     for(int i=0;i<runs;i++)run(i);
   }
   return 0;
 }
 fourth=argc>=3&&string(argv[2])=="round4";
 if(fourth){
   third=true;
   // Two low-volume connected stops can share even the smallest vehicle.
   for(int k=0;k<5;k++){
     Firm probe;probe.id=0;probe.pol=policies[0];probe.farms[1].site=1;
     probe.farms.push_back({4,0,0,75,1,0});
     probe.farms[1].route.units[k]=1;probe.farms[1].route.cars=1;
     if(k==4)probe.farms[2].route.units[4]=1;
     probe.collect(1,{0,2,2});
     assert(probe.multi[k]==1&&probe.extraCargo[k]==2);
     if(k==4){
       probe.farms[2].route.units[4]=0;
       probe.collect(2,{0,2,2});assert(probe.stats.unmoved==2);
     }
   }
   puts("case,trial,id,day,qualified,liner,afford,stop,sailings,loaded,atlantic,paidAtlantic,paid,potential,waiting,stolen,rail,drivers,cash,pack,small,large,truck,train,xpack,xsmall,xlarge,xtruck,xtrain");
   for(string label:{"original","multi","price75","price50","hold","fast","avoid","seek","seek75","seek50","seekHold","seekFast","seekFast75","seekFast50","fast75","fast85","seekFast85","avoidFast85","avoidFast75","avoidFast","offerFast85","offerFast75","offerFast","offerFive75","offerFive85","freshFast85","freshFast75","freshFast"}){
     config=Case{label.c_str()};config.pool=config.save=config.softRecruit=true;
     config.wholesale=40;config.labCap=9;config.express=100000;config.market=20000;
     exp3=Experiment{};exp3.handoff=true;exp3.track=.5;exp3.build=.25;exp3.inlandPrice=1.5;exp3.toll=8;
     test4=ShippingTest{};test4.multi=label!="original";
     test4.buyer=label.find("avoid")==0?2:label.find("seek")==0?1:label.find("offer")==0?3:label.find("fresh")==0?4:0;
     price[3]=label.find("75")!=string::npos?75000:label.find("50")!=string::npos?50000:100000;
     if(label.find("85")!=string::npos)price[3]=85000;
     cap[3]=label=="hold"||label=="seekHold"?4500:3000;
     if(label.find("fast")==0||label.find("Fast")!=string::npos)test4.duration=.5;
     if(label.find("Five")!=string::npos)test4.duration=.625;
     for(int i=0;i<runs;i++)run(i);
   }
   return 0;
 }
 third=argc>=3&&string(argv[2])=="round3";
 if(third){
   puts("case,trial,id,style,day,qualified,drivers,potential,waiting,stolen,ambushes,lines,islandCost,usCost,feesIn,feesOut,inland,liner,linerPaid,cash,profit,goals,grown,expired,blocked,pack,small,large,truck,train,bPack,bSmall,bLarge,bTruck,bTrain,Memphis,StLouis,Chicago,Philadelphia,Pittsburgh");
   for(string label:{"standard","carts","road","noUS","private","safe","slow","cheapUS","cheapRail","save0","rail0","select0","premium","package","slowTrucks","trains0","america0","rush0","hold0","packageNoRail","packageNoUS","handoff","hub","hubSave","hubRail","hubUS","hubTrain","hubNoUS","hubNoTrain","hubPrice","hubToll","hubGrant","hubGrantSave","hubGrantRail","hubGrantUS","hubGrantTrain","hubGrowth","hubGrowthSave","hubGrowthRail","hubGrowthUS","hubGrowthTrain"}){
     config=Case{label.c_str()};config.pool=config.save=config.softRecruit=true;
     config.wholesale=40;config.labCap=9;config.express=100000;price[3]=100000;
     exp3=Experiment{};
     if(label=="carts")exp3.trucks=exp3.rail=false;
     if(label=="road")exp3.rail=false;
     if(label=="noUS")exp3.us=false;
     if(label=="private")exp3.access=false;
     if(label=="safe")exp3.raids=false;
     if(label=="slow")exp3.trainSpeed=3;
     if(label=="cheapUS")exp3.build=.5;
     if(label=="cheapRail")exp3.track=.5;
     if(label=="premium")exp3.inlandPrice=1.5;
     if(label=="slowTrucks")exp3.truckSpeed=1.5;
     if(label=="package"||label=="rush0"||label=="hold0"||label=="packageNoRail"||label=="packageNoUS"){
       exp3.build=.5;exp3.inlandPrice=1.5;exp3.track=.5;
       if(label=="packageNoRail")exp3.rail=false;
       if(label=="packageNoUS")exp3.us=false;
       if(label=="rush0")exp3.policy=2;
       if(label=="hold0")exp3.policy=0;
     }
     if(label=="trains0"||label=="america0"){exp3.policy=2;exp3.only=label=="trains0"?1:2;}
     if(label=="handoff")exp3.handoff=true;
     if(label.find("hub")==0){
       exp3.handoff=true;exp3.track=.5;exp3.build=.5;exp3.inlandPrice=label=="hubPrice"?1:1.5;
       if(label=="hubSave")exp3.policy=0;
       if(label=="hubRail"||label=="hubUS"||label=="hubTrain")exp3.policy=2;
       if(label=="hubUS")exp3.only=2;
       if(label=="hubTrain")exp3.only=1;
       if(label=="hubNoUS")exp3.us=false;
       if(label=="hubNoTrain")exp3.rail=false;
     }
     if(label=="hubToll")exp3.toll=8;
     if(label.find("hubGrant")==0||label.find("hubGrowth")==0){
       exp3.build=.25;exp3.toll=8;
       if(label.find("Growth")!=string::npos)config.market=20000;
       if(label.find("Save")!=string::npos)exp3.policy=0;
       if(label.find("Rail")!=string::npos)exp3.policy=2;
       if(label.find("US")!=string::npos){exp3.policy=2;exp3.only=2;}
       if(label.find("Train")!=string::npos){exp3.policy=2;exp3.only=1;}
     }
     if(label=="save0")exp3.policy=0;
     if(label=="rail0")exp3.policy=2;
     if(label=="select0")exp3.policy=1;
     for(int i=0;i<runs;i++)run(i);
   }
   return 0;
 }
 second=argc>=3&&string(argv[2])=="round2";
 if(second){
   cases.clear();
   auto test=[&](const char* label,int wholesale=0,int lab=0,int cost=200000,int premium=0,bool trial=false){
     Case c{label};c.pool=c.save=true;c.wholesale=wholesale;c.labCap=lab;
     c.linerPrice=cost;c.express=premium;c.tryLiner=trial;cases.push_back(c);
   };
   test("control");test("bulk20",20);test("bulk25",25);test("bulk30",30);
   test("labs",0,9);test("combined",25,9);
   test("buy200",25,9,200000,0,true);test("express200",25,9,200000,100000,true);
   test("buy100",25,9,100000,0,true);test("express100",25,9,100000,100000,true);
   test("price100",25,9,100000);test("price150",25,9,150000);
   test("wholesale30",30,9,100000,100000);
   test("wholesale35",35,9,100000,100000);
   test("wholesale40",40,9,100000,100000);
   auto solo=[&](const char* label,int cost,int bonus){
     test(label,35,9,cost,bonus,true);cases.back().solo=true;
   };
   test("natural200",35,9,200000,100000);
   solo("solo200",200000,100000);solo("solo100",100000,100000);
   test("natural125",35,9,100000,125000);
   solo("solo125",100000,125000);
   test("staff",35,9,100000,100000);cases.back().softRecruit=true;
   test("lab10",35,10,100000,100000);cases.back().softRecruit=true;
   test("lab11",35,11,100000,100000);cases.back().softRecruit=true;
   test("staff40",40,9,100000,100000);cases.back().softRecruit=true;
   puts("case,trial,id,style,day,qualified,liner,booked,filled,express,bonusBooked,cash,profit,goals,grown,expired");
 }else puts("case,trial,id,style,day,cash,capital,avg5,avg10,sales,goalsday,marks,minimum,partners,tech,grown,expired,blocked,coaster,freighter,liner,negative,stock,takeovers,loot,profit,orders,drivers,stolen");
 for(auto &c:cases)if(second||argc<3||string(c.label)==argv[2]){
   config=c;
   for(int t=0;t<4;t++){
     const int a[]={500,7500,100000,1000000},b[]={5,75,1000,7500},e[]={350,1500,25000,200000},g[]={3,20,200,1000};
     bool old=string(c.label)=="oldFleet";price[t]=old?a[t]:e[t];fee[t]=old?b[t]:g[t];
   }
   if(second)price[3]=c.linerPrice;
   for(int i=0;i<runs;i++)run(i);
 }
}
