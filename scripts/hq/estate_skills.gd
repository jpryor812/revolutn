extends "res://scripts/ui/skill_tree.gd"
## Same board, prerequisites, selection and confirmation as the original game.
## Perks tied to open-world activities use the closest estate activity instead.
const ESTATE={
	2:"Unpaid payroll costs 5 happiness instead of 15. Back pay is still owed.",
	4:"Receive a one-time $500 capital injection.",
	6:"Your revolver and rifle get two extra rounds per magazine.",
	7:"The first shot that hits each soldier slows them for 2 seconds.",
	9:"Manual Gatlings fire 25% faster and rifles reload 25% faster.",
	10:"Builders complete construction and repairs 15% faster.",
	11:"Refrigerated warehouses keep fruit for 144 hours instead of 96.",
	12:"Builders complete construction and repairs another 25% faster.",
	13:"Gain 2% harvest productivity per ten-tree plot, up to 20%.",
	14:"Packing houses handle 50% more crates.",
	15:"Crouch walk 30% faster.",
	16:"Clearing rock brings in five extra metal per site.",
	17:"Donkey carts and team wagons complete routes 20% sooner.",
	18:"Take a fourth guard into village and wagon battles.",
	19:"Recover in five seconds after a knockout at home.",
	21:"Staffed radio towers attract settlers 25% faster.",
	23:"Workers gain experience 25% faster.",
	24:"Complete a citizen petition to earn +10% productivity for 24 hours.",
	25:"New ten-tree plots take 25% less time to plant.",
	27:"Harvest productivity rises by 15%.",
	28:"Each active partner adds one effective botanist level at a staffed lab.",
	30:"Your first hit on each soldier deals double damage.",
	31:"Staffed storefronts earn 30% more, rounded to cents.",
	33:"Add 20% to new export quotes for varieties beyond Cavendish.",
	34:"Partner patrols turn back one attacker each before home raids, leaving at least one.",
	35:"Village surveys after your first contact run 25% faster.",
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
	if i==4:game.reward("cash",500)
	if i==6:game.combat.shooter.weapon.magazine+=2
	game.town.stats()
	game.economy.recompute()
	game.note(F.NAMES[i]+"   •   "+skill_effect(i))
