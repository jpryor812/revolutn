// Separate distributor demand. Winning bids must sail tomorrow, independent of spot bookings.
struct Order5{int supplier,quantity,price,start,end;};
vector<Order5> pending;
int expiredOffers=0,contested=0,issued=0;
void board(Firm* firms,int day){
 for(auto &o:pending){
   auto& f=firms[o.supplier];f.booked++;
   int ready=0;for(auto x:f.inv)ready+=x[0]+x[1];
   Boat* ship=nullptr;
   for(auto& b:f.fleet)if(!b.due&&cap[b.type]>=o.quantity&&(!ship||b.type<ship->type))ship=&b;
   if(ship&&ready>=o.quantity){
     int need=o.quantity;
     for(auto& x:f.inv)for(int k=0;k<2;k++){int q=min(need,x[k]);need-=q;x[k]-=q;}
     assert(!need);
     ship->n=o.quantity;ship->pay=o.quantity*o.price;ship->due=day+1;
     ship->bids=day==o.end&&o.start>0;ship->liverpool=false;
     f.filled++;f.reputation=min(10,f.reputation+1);
   }else{
     o.start=-1;f.missed++;f.reputation=max(0,f.reputation-2);
     double fine=o.quantity*o.price*.10;f.cash-=fine;f.op-=fine;
   }
 }
 pending.erase(remove_if(pending.begin(),pending.end(),[&](Order5 o){return o.end<=day;}),pending.end());
 if(day<3)return;
 // Offer windows expire at day's end. One five-day agreement up for renewal every fifth day.
 int n=1+(day>=8)+(day>=15)+(day>=20);
 for(int j=0;j<n;j++){
   bool regular=j==0&&day>=14&&(day-14)%5==0;
   int qty=regular?rules.quota:day<8?20:day<15?90:200;
   int ceiling=regular?rules.bulkRate:day<8?12:22;
   int best=-1,price=0,entrants=0;double score=1e9;
   issued++;
   for(int i=0;i<N;i++){auto& f=firms[i];
     int reserved=0,slots=0;
     for(auto &o:pending)if(o.supplier==f.id)reserved+=o.quantity;
     for(auto& b:f.fleet)if(b.due<=day+1&&cap[b.type]>=qty)slots++;
     if(!slots||f.reputation<(regular?4:0))continue;
     int ready=0;for(auto x:f.inv)ready+=x[0]+x[1];
     double expectation=f.harvest*(f.pol.weights[0]+f.pol.weights[1])*.01;
     if((ready+expectation)*(.88+.3*draw(day,f.id,9100+j))<reserved+qty)continue;
     // A repeat buyer can require evidence of daily production rather than one full warehouse.
     if(regular&&rules.reliable&&expectation<qty*.85)continue;
     if(!f.spend(1))continue;
     entrants++;f.offersBid++;
     int discount=int(4*draw(day,f.id,9120+j))+(rules.adapt&&f.offersBid>4*f.awards+4);
     int bid=ceiling-discount;
     double rank=bid-.05*f.reputation+.01*draw(day,f.id,9140+j);
     if(regular&&rules.reliable)rank-=min(4.,(expectation/qty-.85)*4);
     if(rank<score){best=f.id;price=bid;score=rank;}
   }
   if(entrants>1)contested++;
   if(best<0){expiredOffers++;continue;}
   firms[best].awards++;pending.push_back({best,qty,price,day+1,day+(regular?5:1)});
 }
}
