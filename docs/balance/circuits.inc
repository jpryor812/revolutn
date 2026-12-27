 // Route a day's remote crop through a common queue. A rig starts at its
 // assigned site, then fills any remaining space on the return to HQ.
 int collect(int d,array<int,9> waiting){
   int available=accumulate(waiting.begin(),waiting.end(),0);
   stats.harvested+=available;
   int brought=0;
   auto home=[&](int j){return farms[j].route.distance(id,farms[j].site);};
   auto between=[&](int i,int j,int k){
     int a=farms[i].site,b=farms[j].site;
     if(a<0||b<0)return home(i)+home(j);
     return k==4?railMetres[id][a][b]:stopMetres[a][b];
   };
   // Farthest first so an inbound vehicle can serve closer stops.
   array<int,8> seq{};
   iota(seq.begin(),seq.end(),1);
   assert(count()<=7);
   sort(seq.begin(),seq.begin()+count(),[&](int a,int b){return home(a)>home(b);});
   for(int k=4;k>=0;k--)for(int z=0;z<count();z++){
     int i=seq[z];auto& r=farms[i].route;
     if(!r.units[k]||farms[i].host!=-1)continue;
     int capacity=load[k]*(k==4?r.cars:1);
     double perMetre=r.minutes(k,pol.drivers,600)/1200.;
     int trip=0;
     r.minutesLeft[k].resize(r.units[k]);
     for(int u=0;u<r.units[k];u++){
       double budget=1440+r.minutesLeft[k][u];
       r.minutesLeft[k][u]=0;
       int partner=0;
       if(farms[i].shared)for(int j=1;j<=count();j++)if(farms[j].host==i)partner=j;
       while(waiting[i]>0||waiting[partner]>0){
         int first=waiting[i]?i:partner;
         int distance=2*home(first);
         if(distance*perMetre>budget){r.minutesLeft[k][u]=budget;break;}
         int last=first,qty=0,stops=0;
         array<int,9> onBoard{};
         while(true){
           int take=min(waiting[last],capacity-qty);
           onBoard[last]=take;waiting[last]-=take;qty+=take;stops++;
           if(qty==capacity)break;
           int next=-1,extra=100000;
           for(int j=1;j<=count();j++){
             if(!waiting[j]||onBoard[j]||(k==4&&!farms[j].route.units[4]))continue;
             int delta=max(0,between(last,j,k)+home(j)-home(last));
             if(farms[j].host==i)extra=100000; if(delta>=extra||(distance+delta)*perMetre>budget)continue;
             // Avoid detours that return through headquarters.
             if(delta>=2*home(j)-1)continue;
             extra=delta;next=j;if(farms[j].host==i)break;
           }
           if(next<0)break;
           last=next;distance+=extra;
         }
         assert(qty>0&&qty<=capacity);
         budget-=distance*perMetre;
         if(stops>1){multi[k]++;extraCargo[k]+=qty-onBoard[first];}
         double risk=min(.4,.06*distance/1200.*(k==4?.08:k==3?.65:1.)*max(.35,1.3-.12*pol.guard));
         if(draw(d,id,600+(farms[i].site+1)*480+k*90+trip++)<risk){
           stats.robbed+=qty;stats.hits++;
           for(int j=1;j<=count();j++)if(onBoard[j])farms[j].loyal-=2;
         }else{
           brought+=qty;stats.vol[k]+=qty;if(k==4)stats.railMoved+=qty;
         }
       }
     }
   }
   int left=accumulate(waiting.begin(),waiting.end(),0);
   stats.unmoved+=left;blocked+=left;
   assert(stats.harvested==stats.robbed+stats.unmoved+accumulate(stats.vol,stats.vol+5,0));
   return brought;
 }
