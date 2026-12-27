// Optional infrastructure experiment. Distances are along the existing republic roads.
#include "roads.h"
bool third=false,fourth=false;
struct ShippingTest{
 bool multi=true;
 int buyer=0; // 0 existing rule, 1 prioritize first liner in seat zero, 2 prohibit it there, 3 surplus check for all
 double duration=.7;
} test4;
struct Experiment {
 bool handoff=false,rail=true,us=true,access=true,raids=true,trucks=true;
 double build=1,trainSpeed=10,track=1,inlandPrice=1,truckSpeed=2.5;
 int policy=-1,only=0,toll=2; // only change company zero for paired comparisons
} exp3;
struct Link { int parent,port,cost,demand; };
constexpr Link linkUS[]={{-1,2,50000,550},{0,2,100000,800},{1,2,250000,1500},
                         {-1,4,75000,650},{3,4,100000,800}};
struct Network {
 double invoices[D+12][N]{};
 int owner[5],opens[5]{};
 int transfers[D+12][N]{},received[D+12][N]{},arrivals[D+12][N]{};
 Network(){fill(owner,owner+5,-1);}
 int fee(int j,int id,int qty=1,int day=0){
   int total=0;
   for(;j>=0;j=linkUS[j].parent){
     int o=owner[j];assert(o>=0);
     if(o==id)continue;
     total+=exp3.toll;
     if(day){transfers[day][id]-=exp3.toll*qty; transfers[day][o]+=exp3.toll*qty;received[day][o]+=exp3.toll*qty;}
   }
   return total;
 }
} net;
constexpr int load[]={4,12,24,60,150}, purchase[]={50,150,500,3000,25000}, upkeep[]={1,1,3,8,20};
struct Route {
 int units[5]{},cars=0,investment=0;
 double progress[5]{};
 vector<double> minutesLeft[5];
 int distance(int id,int site)const{return site<0?160:metres[id][site];}
 double minutes(int type,int level,int length)const{
   const double speed[]={.75,1,1,exp3.truckSpeed,exp3.trainSpeed};
   return (360-15*level)*(length/600.)/speed[type];
 }
 int running()const{return inner_product(units,units+5,upkeep,3*cars);}
};
struct Stats{
 int harvested=0,unmoved=0,robbed=0,hits=0,railMoved=0,lines=0,railSpent=0,usSpent=0;
 int tollIn=0,tollOut=0,inlandSold=0,linerPaid=0,vol[5]{},purchased[5]{};
};
