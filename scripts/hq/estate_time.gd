extends RefCounted

# Training intervals are in half or third weeks. Live timers may have
# advanced between these steps, or include a founder perk.
static func days(hours):
	var sixths=roundi(hours/4.)
	if absf(hours-sixths*4.)>.0001 or sixths%6 in [1,5]:
		return "%.2f wk"%(hours/24.)
	var suffix=["","","⅓","½","⅔",""][sixths%6]
	return "%d%s wk"%[int(sixths/6.),suffix]

static func research_bonus(level,count=1):
	return 3*maxi(0,int(level)-int(count))

static func research_days(level,tier=1,count=1):
	if level<=0:return 0
	return maxi(1,20+10*int(tier)-research_bonus(level,count))
