 // Member functions of Firm. 0 = reserve cash, 1 = selective, 2 = rail expansion.
 Stats stats;
 int plan()const{
   if(id==0&&exp3.policy>=0)return exp3.policy;
   if(style==8)return 0;
   return style==7||style==4?2:1;
 }
 bool reserve(int d,double cost){
   if(plan()==0)return true;
   int threshold=plan()==2?380000:230000;
   return d>=20&&cash>=threshold&&cash-cost<500000+buffer();
 }
 void transport(Farm& f,int d){
   if(f.host!=-1)return;auto& r=f.route;
   int dist=r.distance(id,f.site),need=4*f.plots*yieldPer[f.level];
   int slots=people-2-pol.guard-lab-drivers()-labor;
   auto speed=[&](int k){return 1440./r.minutes(k,pol.drivers,dist);};
   int cars=clamp(int(ceil(need/4./load[4])),1,4);
   if(r.units[4]){
     if(r.cars<cars&&buy(5000)){r.cars++;r.investment+=5000;stats.railSpent+=5000;}
     return;
   }
   double throughput=0;
   for(int k=0;k<4;k++)throughput+=r.units[k]*load[k]*speed(k);
   int cost=int((purchase[4]+dist*12+cars*5000)*exp3.track);
   double shortfall=max(0.,need-throughput);
   bool constrained=slots<=1||f.vehicles>=2;
   double benefit=(shortfall*.6+need*.035)*18*max(0,29-d);
   bool railFocus=plan()==2&&dist>=700&&need>=480&&d<=24;
   if(!(id==0&&exp3.only==2)&&exp3.rail&&plan()!=0&&need>=300&&dist>=400&&(slots>0||f.vehicles)&&
      (plan()==2||constrained)&&(railFocus||benefit>cost)&&!reserve(d,cost)&&build(cost,dist/60,dist/45,dist/120,2)){
     // Decommission replaced road vehicles. No resale credit or double valuation.
     capital-=r.investment;r=Route{};r.units[4]=1;r.cars=cars;r.investment=cost;
     f.vehicles=1;stats.lines++;stats.railSpent+=cost;stats.purchased[4]++;return;
   }
   if(throughput>=need)return;
   int old=0;
   while(old<4&&!r.units[old])old++;
   bool replace=slots<=0;
   if(replace&&old>=3)return;
   for(int k=exp3.trucks?3:2;k>=0;k--){
     if(replace&&k<=old)break;
     if(k&& !replace&&shortfall<=load[k-1]*speed(k-1)&&slots>2)continue;
     if(!build(purchase[k],k==2?5:0,k==3?4:k,0))continue;
     // Retire smaller units made redundant by a larger purchase.
     if(!replace){
       double excess=throughput+load[k]*speed(k)-need;
       for(int t=0;t<k;t++)while(r.units[t]&&excess>=load[t]*speed(t)){
         excess-=load[t]*speed(t);r.units[t]--;f.vehicles--;
         r.investment-=purchase[t];capital-=purchase[t];
         if(!r.units[t])r.progress[t]=0;
       }
     }
     if(replace){
       r.units[old]--;r.investment-=purchase[old];capital-=purchase[old];
       if(!r.units[old])r.progress[old]=0;
     }else f.vehicles++;
     r.units[k]++;r.investment+=purchase[k];stats.purchased[k]++;break;
   }
 }
 int haul(Farm& f,int d,int amount){
   auto& r=f.route;
   int dist=r.distance(id,f.site),waiting=amount,deliveredToday=0;
   stats.harvested+=amount;
   for(int k=4;k>=0;k--)if(r.units[k]){
     // Whole cycles only. Carry fractional time across daily boundaries.
     double cycles=r.progress[k]+1440./r.minutes(k,pol.drivers,dist);
     int trips=int(cycles)*r.units[k];r.progress[k]=cycles-int(cycles);
     for(int t=0;t<trips&&waiting;t++){
       int q=min(waiting,load[k]*(k==4?r.cars:1));waiting-=q;
       double risk=min(.4,.06*dist/600.*(k==4?.08:k==3?.65:1.)*max(.35,1.3-.12*pol.guard));
       if(exp3.raids&&draw(d,id,600+(f.site+1)*480+k*90+t)<risk){
         stats.robbed+=q;stats.hits++;f.loyal-=2;
       }else{
         deliveredToday+=q;stats.vol[k]+=q;if(k==4)stats.railMoved+=q;
       }
     }
   }
   stats.unmoved+=waiting;blocked+=waiting;
   assert(stats.harvested==stats.robbed+stats.unmoved+accumulate(stats.vol,stats.vol+5,0));
   return deliveredToday;
 }
 void finance(int d){
   if((id==0&&exp3.only==1)||!exp3.us||highest<2||d<12||plan()==0)return;
   int best=-1;double score=0;
   for(int j=0;j<5;j++){
     auto l=linkUS[j];
     if(net.owner[j]>=0||(l.parent>=0&&(net.opens[l.parent]>d||net.owner[l.parent]<0)))continue;
     if(l.parent>=0&&!exp3.access&&net.owner[l.parent]!=id)continue;
     int cost=int(l.cost*exp3.build);
     if(cash<cost+buffer()||reserve(d,cost))continue;
     // Estimated benefit from new sales and leasing. Shorter horizon for cautious firms.
     double value=min(double(l.demand),max(0.,harvest*.55))*max(0,(plan()==2?35:29)-d)*12;
     if(value>cost&&value/cost>score){score=value/cost;best=j;}
   }
   if(best<0)return;
   int cost=int(linkUS[best].cost*exp3.build);
   if(spend(1)&&buy(cost)){ownedUS++;net.owner[best]=id;net.opens[best]=d+1;stats.usSpent+=cost;}
 }
