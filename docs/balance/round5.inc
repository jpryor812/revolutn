// Daily state belonging to one company. Time is in discretionary founder-hours.
int hours=0,denied=0,joy=55,beds=8,parks=0,workersLost=0,debtDays=0,recovered=0;
int wood=30,metal=15,stone=10,shortage=0,labor=0,attention=0,damage=0,shutdown=0;
int reputation=5,missed=0,awards=0,offersBid=0,adaptations=0,merged=0,needs=0;
int declares=0,resolves=0,retry=0,wonDay=0,failed=0,qualified=0,ownedUS=0;
int insolvencies=0,savedFromBankruptcy=0;
int earlyMarks=0,earlyMoney=0,blockedGroups[6]{},parked=0,insolvent=0;
bool achievements[30]{};
bool spend(int n){
 if(!fifth)return true;
 if(hours<n){denied++;return false;}
 hours-=n;return true;
}
bool build(double cost,int w,int m,int s,int time=1){
 if(!fifth)return buy(cost);
 if(cash<cost+buffer())return false;
 if(rules.goods&&(w>wood||m>metal||s>stone)){shortage++;needs=1;return false;}
 if(!spend(time))return false;
 if(rules.goods){wood-=w;metal-=m;stone-=s;}
 cash-=cost;capital+=cost;return true;
}
int freePeople(){return max(0,people-2-pol.guard-drivers()-lab);}
void operate(int d){
 if(!fifth)return;
 labor=0;
 if(rules.welfare){
   if(cash<0){
     debtDays++;insolvent++;joy=max(0,joy-12);
     if(insolvent==3)insolvencies++;
     if(insolvent>=3)shutdown=1;
     if(spend(4)){
       double rescue=50+min(d*d*8,5000);cash+=rescue;loot+=rescue;
     }
     if(insolvent>=3&&cash<0&&spend(1)){
       // Liquidate furnishings at a loss. Debt stays payable.
       double goods=0;for(auto& f:farms)goods+=f.route.investment;
       for(auto& b:fleet)goods+=b.cost;
       double sale=min(max(0.,capital-goods)*.01,-cash*1.1);
       capital-=sale;cash+=.65*sale;
     }
   }
   if(cash>=0&&insolvent){if(insolvent>=3)savedFromBankruptcy++;recovered++;insolvent=0;}
   if(people>beds&&build(90,8,1,2))beds+=6;
   if(people>=10+parks*10&&parks<5&&build(150+parks*150,6,2,3))parks++;
   int target=60-people/2+min(23,parks*6)-5*max(0,people-beds)-min(36,insolvent*12)-damage*2;
   joy=clamp(joy+clamp(target-joy,-10,6),0,100);
   if(joy<40&&freePeople()>0&&draw(d,id,9200)<.5){people--;workersLost++;}
 }
 if(rules.goods){
   int spare=freePeople();
   // Diminishing resource stocks trigger temporary lumber and mining assignments.
   if(spare&&wood<65){labor++;spare--;wood+=10;}
   if(spare&&metal+stone<80){labor++;metal+=4;stone+=2;}
   if(spare>=2&&metal<25){labor++;metal+=4;stone+=2;}
   if((wood<15||metal<10||stone<6||needs)&&cash>buffer()+200&&spend(1)){
     cash-=200;op-=200;wood+=25;metal+=12;stone+=8;needs=0;
   }
 }
 if(rules.pressure){
   attention=clamp(count()*6+stats.lines*4+kos/40+int(revenue/75000),0,100);
   if(damage&&build(200,6,3,2)){damage--;capital-=200;}
   for(int j=1;j<=count();j++){
     auto& f=farms[j];
     f.loyal-=insolvent?12:attention/25;
     if(f.loyal<60&&cash>buffer()+300&&spend(2)){
       f.loyal+=20;cash-=300;op-=300;
     }
   }
 }
}
void respond(int d,double rival){
 if(!fifth||!rules.adapt||d<5)return;
 // React to lost sales, workforce shortages and the best other firm's public sales.
 bool behind=revenue<.82*rival;
 Policy base=policies[style];
 pol.guard=min(people-2-lab,base.guard+int(attention>=60&&freePeople()>1));
 pol.lab=min(5,base.lab+int(behind&&var<6));
 pol.reserve=base.reserve*(debtDays||joy<40?1.6:1.);
 pol.weights=base.weights;
 if(missed||behind){
   pol.weights[0]+=5;pol.weights[1]+=5;adaptations++;
 }else if(expired>grown*.1){
   pol.weights[3]+=5;adaptations++;
 }
 if(behind&&count()<5&&cash>1000)pol.target=max(base.target,5);
}
void evaluate(int d,int* progress){
 int targets[]={15,30,50,4,50,100,5,10,5,300,30,10,1000000,1,100000,1,2,3,4,5,16,32,25000,6,8};
 if(rules.easier){targets[12]=750000;targets[14]=75000;}
 progress[2]=joy;progress[13]=first[3]>0;
 int trucks=0,rail=0;
 for(auto& f:farms){trucks+=f.route.units[3];rail+=f.route.units[4];}
 int industry[]={trucks>=3,storage>=1000&&cold>=4,stats.vol[4]>0,rail>=4,ownedUS>=2};
 goals=0;minimum=5;
 for(int g=0;g<6;g++){
   int n=0;
   for(int j=g*5;j<g*5+5;j++){
     achievements[j]|=g==5?industry[j-25]:progress[j]>=targets[j];n+=achievements[j];
   }
   if(g<5||rules.requireIndustry)minimum=min(minimum,n);
   if(g<5||rules.industry)goals+=n;else goals+=min(n,rules.credit);
   if(d==27)blockedGroups[g]=n<3;
 }
 if(!firstGoals&&goals>=(rules.industry?24:rules.required)&&minimum>=3)firstGoals=d;
}
void palace(int d){
 if(d==27){earlyMarks=firstGoals>0;earlyMoney=qualified||(cash>=rules.stake&&cash+capital+75*mean(d,5)>=5000000);}
 if(wonDay)return;
 if(resolves==d){
   double chance=clamp(.48+.045*pol.guard+.035*towers+.002*(joy-50)-.002*attention,.3,.95);
   if(!rules.failure||draw(d,id,9400)<chance){wonDay=d;return;}
   failed++;retry=d+3;resolves=0;
 }
 if(!resolves&&d>=retry&&firstGoals&&cash>=rules.stake&&cash+capital+75*mean(d,5)>=5000000){
   if(!qualified)qualified=d;
   cash-=rules.stake;declares++;resolves=d+3;
 }
}
// Combine two same-corridor farms if a single vehicle can handle both.
void schedule(){
 for(auto &f:farms){f.host=-1;f.shared=false;}
 if(!fifth||!rules.routes)return;
 for(int i=1;i<=count();i++){
   auto& a=farms[i];if(a.site<0||a.host>=0)continue;
   int k=4;while(k>=0&&!a.route.units[k])k--;
   if(k<0)continue;
   for(int j=1;j<=count();j++){
     auto &b=farms[j];
     if(b.site<0||b.shared||b.host>=0||i==j||!b.vehicles)continue;
     int far=metres[id][a.site],near=metres[id][b.site];
     if(near>=far||bool(b.route.units[4])!=(k==4))continue;
     int between=k==4?railMetres[id][a.site][b.site]:stopMetres[a.site][b.site];
     if(between+near>far*1.3)continue;
     double cycle=a.route.minutes(k,pol.drivers,(far+between+near+1)/2);
     int capacity=load[k]*(k==4?a.route.cars:1)*int(1440/cycle);
     if(capacity<4*(a.plots*yieldPer[a.level]+b.plots*yieldPer[b.level]))continue;
     if(!spend(1))break;
     b.host=i;a.shared=true;merged+=b.vehicles;break;
   }
 }
}

// A previously shared route may need its own driver again. Park equipment when
// there are no available workers, instead of creating a driver out of thin air.
void staffRoutes(){
 if(!fifth)return;
 int room=people-2-pol.guard-lab-labor;
 for(auto &f:farms)if(f.host<0&&f.vehicles){
   if(f.vehicles>room){parked+=f.vehicles;f.host=-2;}
   else room-=f.vehicles;
 }
}
