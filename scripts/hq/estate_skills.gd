extends "res://scripts/ui/skill_tree.gd"
## Same board, prerequisites, selection and confirmation as the original game.
## Perks tied to open-world activities use the closest estate activity instead.
const CAPITAL_GRANT=2000
const ESTATE={
	0:"Earn 5% more per crate on new exclusive contracts. Sealed bids keep the exact price you enter.",
	1:"Save 15% on material lots at Hale’s dock. Unlock treasury informants in Diplomacy.",
	2:"Unpaid payroll costs 5 happiness instead of 15. Back pay is still owed.",
	3:"One extra exclusive offer per week up to four. At Industrial and above, earn $1.25 more per crate on the fourth offer.",
	4:"Receive a one-time $%d capital injection."%CAPITAL_GRANT,
	6:"Your revolver and rifle get two extra rounds per magazine.",
	7:"The first shot that hits each soldier slows them for 2 seconds.",
	9:"Manual Gatlings fire 25% faster and rifles reload 25% faster.",
	10:"Your builders complete 15% more work each week. This includes repairs and clearing.",
	11:"Refrigerated warehouses keep fruit for six weeks instead of four.",
	12:"Your builders complete another 25% more work each week. Instant building still costs 4× cash.",
	13:"Gain 2% harvest productivity per ten-tree plot, up to 20%.",
	14:"Packing houses handle 50% more crates per week. Your warehouse still limits the harvest.",
	15:"Crouch walk 30% faster.",
	16:"Clearing rock yields twice as much metal.",
	17:"Cut travel time for carts and team wagons by 20%. They can carry 25% more crates per week.",
	18:"Take a fourth guard to defend a village. Personal cart ambushes stay solo.",
	19:"Recover in five seconds after a knockout at home.",
	20:"+5 recruiting points with every specialist. Unlock population informants in Diplomacy.",
	21:"Staffed radio towers attract settlers 25% faster.",
	23:"Workers gain experience 25% faster.",
	24:"A completed citizen petition adds 10% to the next harvest, subject to packing and storage limits.",
	25:"New ten-tree plots use 25% less builder time, freeing crew hours for the next job.",
	26:"Research runs 15% faster. Project times round to whole weeks.",
	27:"Harvest productivity rises by 15%.",
	28:"Each active partner adds one effective botanist level at a staffed lab.",
	29:"Fruit stays fresh for one extra week in all warehouses. Stacks still ship oldest first.",
	30:"Your first hit on each soldier deals double damage.",
	31:"Staffed storefronts earn 30% more, rounded to cents.",
	33:"Earn 20% more on new exclusive offers for varieties beyond Cavendish. Sealed bids keep your price.",
	34:"Partner patrols turn back one attacker each before home raids, leaving at least one.",
	35:"Village surveys after first contact run 25% faster. Unlock active contract reports in Diplomacy.",
	36:"Your first hit on each soldier also deals one damage to others within three metres.",
	37:"Intercepted wagons yield 50% more crates and materials."
}
var game
var estate:
	get:return game.s

func attach(g):
	game=g
	community=self
	on_pick=learn
	close=game.ui.close_skills

func skill_state():return estate

func skill_effect(i):
	return ESTATE.get(i,F.EFFECTS[i])

func progress():
	return {"level":estate.level,"xp":estate.xp,"goal":game.goal()}

func points():
	return F.budget(estate.level,estate.race.marks.size())-estate.get("founder",{}).size()

func learn(key):
	var i=int(key)
	if points()<=0 or not F.ready(estate,i):return
	if not estate.has("founder"):estate.founder={}
	estate.founder[key]=true
	if i==4:game.reward("cash",CAPITAL_GRANT)
	if i==6:game.combat.shooter.weapon.magazine+=2
	game.town.stats()
	game.economy.recompute()
	game.note(F.NAMES[i]+"   •   "+skill_effect(i))
