extends RefCounted

const SHORE_SHIFT=9.
const BENCH=Vector2(1.8,5.4)
const GUN_COSTS={"38_revolver":{"wood":2,"metal":2}, "hunting_rifle":{"wood":5,"metal":8}}
const ROADS=["dirt","gravel","paved","rail","bridge"]
const LINES=["wall","stone_wall","steel_wall","gate","barricade","trench"]+ROADS
const GROUPS={
	"Village":["cottage","duplex","apartment","well","pump","purifier","coop","ranch","market","church","park","field","statue","clinic","school","pool"],
	"Production":["farm","nursery","lab","fertilizer","irrigation","packing","small_warehouse","warehouse","cold","depot","lumber","mill","quarry","mine","foundry"],
	"Transit":["dirt","gravel","paved","rail","bridge","stable","garage","station","dock","shipyard"],
	"Company":["generator","radio","embassy","stand","rum","restaurant"],
	"Defense":["barracks","armory","ammo","tower","gatling","auto","mortar","light","mine_trap","peel","trench","barricade","wall","stone_wall","steel_wall","gate"]
}
# Buildings placed under the old recipes keep their original material basis.
const LEGACY_METAL={"small_warehouse":2,"barricade":1,"scout":1,"coop":1,"church":2,"tower":2}
const ITEMS={
	"office":{"title": "Company office", "level": 1, "cash": 0, "wood": 0, "stone": 0, "metal": 0, "hours": 1, "benefit": "Headquarters","size":Vector2(12,10)},
	"cottage":{"title": "Cottage", "level": 1, "cash": 60, "wood": 10, "stone": 2, "metal": 0, "hours": 12, "benefit": "3 beds","size":Vector2(8,8)},
	"duplex":{"title": "Duplex", "level": 3, "cash": 140, "wood": 14, "stone": 8, "metal": 2, "hours": 20, "benefit": "8 beds","size":Vector2(10,10)},
	"apartment":{"title": "Apartments", "level": 8, "cash": 330, "wood": 20, "stone": 18, "metal": 10, "hours": 40, "benefit": "20 beds","size":Vector2(13,11)},
	"well":{"title": "Well", "level": 1, "cash": 45, "wood": 3, "stone": 5, "metal": 0, "hours": 8, "benefit": "14 water","size":Vector2(4,4)},
	"pump":{"title": "Water pump", "level": 3, "cash": 110, "wood": 5, "stone": 4, "metal": 5, "hours": 16, "benefit": "30 water","size":Vector2(5,5)},
	"purifier":{"title": "Purifier", "level": 7, "cash": 420, "wood": 7, "stone": 12, "metal": 14, "hours": 30, "benefit": "80 water","size":Vector2(7,7)},
	"coop":{"title": "Chicken coop", "level": 1, "cash": 65, "wood": 7, "stone": 0, "metal": 0, "hours": 10, "benefit": "14 food","size":Vector2(7,6)},
	"ranch":{"title": "Cattle ranch", "level": 3, "cash": 175, "wood": 20, "stone": 5, "metal": 2, "hours": 25, "benefit": "35 food","size":Vector2(14,13)},
	"market":{"title": "Food market", "level": 6, "cash": 380, "wood": 18, "stone": 10, "metal": 3, "hours": 24, "benefit": "50 food","size":Vector2(10,8)},
	"church":{"title": "Church", "level": 1, "cash": 180, "wood": 16, "stone": 10, "metal": 0, "hours": 27, "benefit": "+8 happiness","size":Vector2(12,16)},
	"park":{"title": "Public park", "level": 2, "cash": 90, "wood": 6, "stone": 6, "metal": 0, "hours": 12, "benefit": "+4 happiness","size":Vector2(10,10)},
	"field":{"title": "Soccer field", "level": 4, "cash": 160, "wood": 10, "stone": 4, "metal": 4, "hours": 15, "benefit": "+6 happiness","size":Vector2(20,15)},
	"statue":{"title": "Banana statue", "level": 3, "cash": 125, "wood": 0, "stone": 8, "metal": 3, "hours": 10, "benefit": "+3 happiness","size":Vector2(4,4)},
	"clinic":{"title": "Clinic", "level": 4, "cash": 210, "wood": 12, "stone": 12, "metal": 5, "hours": 20, "benefit": "+7 happiness","size":Vector2(9,8)},
	"school":{"title": "School", "level": 5, "cash": 245, "wood": 18, "stone": 10, "metal": 6, "hours": 22, "benefit": "Faster training","size":Vector2(10,8)},
	"pool":{"title": "Swimming pool", "level": 6, "cash": 240, "wood": 6, "stone": 14, "metal": 6, "hours": 25, "benefit": "+7 happiness","size":Vector2(12,10)},
	"farm":{"title": "Banana grove", "level": 1, "cash": 110, "wood": 8, "stone": 0, "metal": 0, "hours": 12, "benefit": "10 trees","size":Vector2(16,16)},
	"nursery":{"title": "Nursery", "level": 2, "cash": 160, "wood": 12, "stone": 4, "metal": 1, "hours": 12, "benefit": "Faster planting","size":Vector2(8,8)},
	"lab":{"title": "Botany lab", "level": 2, "cash": 300, "wood": 10, "stone": 8, "metal": 6, "hours": 24, "benefit": "Botanists can research new fruit","size":Vector2(10,8)},
	"fertilizer":{"title": "Compost yard", "level": 4, "cash": 250, "wood": 10, "stone": 6, "metal": 2, "hours": 14, "benefit": "+5% productivity","size":Vector2(8,8)},
	"irrigation":{"title": "Irrigation", "level": 5, "cash": 320, "wood": 8, "stone": 4, "metal": 8, "hours": 22, "benefit": "+10% productivity","size":Vector2(6,6)},
	"packing":{"title": "Packing house", "level": 1, "cash": 190, "wood": 16, "stone": 6, "metal": 4, "hours": 20, "benefit": "+240 crates/week","size":Vector2(12,10)},
	"small_warehouse":{"title":"Small warehouse","level":1,"cash":250,"wood":12,"stone":4,"metal":0,"hours":12,"benefit":"Stores 250 crates","size":Vector2(4,4)},
	"warehouse":{"title": "Medium warehouse", "level": 1, "cash": 450, "wood": 20, "stone": 8, "metal": 4, "hours": 24, "benefit": "Stores 500 crates","size":Vector2(14,12)},
	"cold":{"title": "Cold store", "level": 5, "cash": 490, "wood": 15, "stone": 14, "metal": 12, "hours": 36, "benefit": "Refrigerated storage","size":Vector2(12,10)},
	"depot":{"title": "Large warehouse", "level": 3, "cash": 480, "wood": 10, "stone": 6, "metal": 6, "hours": 20, "benefit": "Stores 1,000 crates","size":Vector2(10,10)},
	"lumber":{"title": "Lumber camp", "level": 1, "cash": 80, "wood": 4, "stone": 0, "metal": 1, "hours": 8, "benefit": "Timber production","size":Vector2(8,8)},
	"mill":{"title": "Sawmill", "level": 2, "cash": 175, "wood": 8, "stone": 2, "metal": 5, "hours": 16, "benefit": "Double timber output","size":Vector2(10,8)},
	"quarry":{"title": "Stone quarry", "level": 1, "cash": 80, "wood": 4, "stone": 0, "metal": 1, "hours": 10, "benefit": "Stone production","size":Vector2(10,10)},
	"mine":{"title": "Iron mine", "level": 1, "cash": 95, "wood": 6, "stone": 3, "metal": 0, "hours": 12, "benefit": "Metal production","size":Vector2(10,10)},
	"foundry":{"title": "Foundry", "level": 4, "cash": 280, "wood": 10, "stone": 10, "metal": 5, "hours": 24, "benefit": "Double metal output","size":Vector2(12,10)},
	"stable":{"title": "Donkey stable", "level": 1, "cash": 120, "wood": 12, "stone": 2, "metal": 1, "hours": 14, "benefit": "Cart operations","size":Vector2(10,8)},
	"garage":{"title": "Motor garage", "level": 4, "cash": 400, "wood": 10, "stone": 10, "metal": 12, "hours": 24, "benefit": "Motor freight","size":Vector2(12,10)},
	"station":{"title": "Rail station", "level": 7, "cash": 1100, "wood": 20, "stone": 24, "metal": 32, "hours": 48, "benefit": "Rail freight","size":Vector2(14,10)},
	"dock":{"title": "Commercial dock", "level": 2, "cash": 350, "wood": 24, "stone": 6, "metal": 8, "hours": 28, "benefit": "Ship loading","size":Vector2(12,14)},
	"shipyard":{"title": "Shipyard", "level": 6, "cash": 1100, "wood": 30, "stone": 15, "metal": 25, "hours": 48, "benefit": "Ocean fleet","size":Vector2(18,14)},
	# Kept for existing saves only. Surveying no longer needs a building.
	"scout":{"title": "Scouting office", "level": 1, "cash": 125, "wood": 8, "stone": 3, "metal": 0, "hours": 12, "benefit": "Scouts now search directly from Hiring","size":Vector2(8,8)},
	"generator":{"title":"Generator","level":1,"cash":150,"wood":10,"stone":5,"metal":12,"hours":6,"benefit":"Powers radio recruitment","size":Vector2(4,4)},
	"radio":{"title": "Radio tower", "level": 1, "cash": 190, "wood": 5, "stone": 5, "metal": 7, "hours": 18, "benefit": "Recruitment with generator • raid warnings","size":Vector2(5,5)},
	"embassy":{"title": "Embassy", "level": 5, "cash": 340, "wood": 12, "stone": 8, "metal": 5, "hours": 24, "benefit": "Faster village surveys after first contact and +3 recruiting points","size":Vector2(10,10)},
	"stand":{"title": "Banana stand", "level": 1, "cash": 55, "wood": 6, "stone": 0, "metal": 1, "hours": 7, "benefit": "Local sales","size":Vector2(5,4)},
	"rum":{"title": "Rum stand", "level": 4, "cash": 290, "wood": 12, "stone": 6, "metal": 6, "hours": 18, "benefit": "Rum sales","size":Vector2(10,8)},
	"restaurant":{"title": "Banana gun stand", "level": 5, "cash": 350, "wood": 14, "stone": 6, "metal": 8, "hours": 20, "benefit": "Banana gun sales","size":Vector2(9,8)},
	"barracks":{"title": "Barracks", "level": 2, "cash": 130, "wood": 12, "stone": 4, "metal": 2, "hours": 16, "benefit": "6 beds","size":Vector2(10,8)},
	"armory":{"title": "Armory", "level": 3, "cash": 220, "wood": 8, "stone": 10, "metal": 8, "hours": 18, "benefit": "Arms production","size":Vector2(8,8)},
	"ammo":{"title": "Banana ammunition depot", "level": 2, "cash": 125, "wood": 8, "stone": 4, "metal": 2, "hours": 14, "benefit": "Extra ammunition","size":Vector2(6,6)},
	"tower":{"title": "Watchtower", "level": 1, "cash": 95, "wood": 10, "stone": 2, "metal": 0, "hours": 12, "benefit": "+2 defense + guard level • 2 h warning when staffed","size":Vector2(4,4)},
	"gatling":{"title": "Manual Gatling", "level": 2, "cash": 170, "wood": 6, "stone": 5, "metal": 5, "hours": 14, "benefit": "Hold the line in person","size":Vector2(4,4)},
	"auto":{"title": "Automatic turret", "level": 6, "cash": 460, "wood": 6, "stone": 10, "metal": 12, "hours": 24, "benefit": "Autonomous fire","size":Vector2(4,4)},
	"mortar":{"title": "Banana mortar", "level": 7, "cash": 590, "wood": 8, "stone": 12, "metal": 15, "hours": 28, "benefit": "Area damage","size":Vector2(5,5)},
	"light":{"title": "Searchlight", "level": 4, "cash": 180, "wood": 3, "stone": 3, "metal": 6, "hours": 12, "benefit": "Night defense","size":Vector2(3,3)},
	"mine_trap":{"title": "Banana mine", "level": 3, "cash": 42, "wood": 0, "stone": 0, "metal": 2, "hours": 3, "benefit": "Explosive trap","size":Vector2(2,2)},
	"peel":{"title": "Peel trap", "level": 1, "cash": 10, "wood": 1, "stone": 0, "metal": 0, "hours": 1, "benefit": "Slows troops","size":Vector2(2,2)},
	"trench":{"title": "Trench", "level": 1, "cash": 5, "wood": 1, "stone": 0, "metal": 0, "hours": 1, "benefit": "Cover","size":Vector2(2,1)},
	"barricade":{"title": "Barricade", "level": 1, "cash": 12, "wood": 3, "stone": 0, "metal": 0, "hours": 2, "benefit": "+1 defense • blocks infantry","size":Vector2(2,1)},
	"wall":{"title": "Wood wall", "level": 1, "cash": 8, "wood": 2, "stone": 0, "metal": 0, "hours": 2, "benefit": "Basic wall","size":Vector2(2,1)},
	"stone_wall":{"title": "Stone wall", "level": 2, "cash": 14, "wood": 0, "stone": 2, "metal": 0, "hours": 3, "benefit": "Stronger wall","size":Vector2(2,1)},
	"steel_wall":{"title": "Steel wall", "level": 5, "cash": 20, "wood": 0, "stone": 1, "metal": 2, "hours": 4, "benefit": "Strongest wall","size":Vector2(2,1)},
	"gate":{"title": "Gate", "level": 1, "cash": 30, "wood": 4, "stone": 0, "metal": 2, "hours": 4, "benefit": "Access through walls","size":Vector2(4,1)},
	"dirt":{"title": "Dirt road", "level": 1, "cash": 3, "wood": 0, "stone": 0, "metal": 0, "hours": 1, "benefit": "100% speed","size":Vector2(4,4)},
	"gravel":{"title": "Gravel road", "level": 2, "cash": 7, "wood": 0, "stone": 1, "metal": 0, "hours": 1, "benefit": "125% speed","size":Vector2(4,4)},
	"paved":{"title": "Paved road", "level": 4, "cash": 14, "wood": 0, "stone": 2, "metal": 0, "hours": 2, "benefit": "150% speed","size":Vector2(4,4)},
	"rail":{"title": "Railway track", "level": 7, "cash": 45, "wood": 1, "stone": 0, "metal": 2, "hours": 4, "benefit": "Rail service","size":Vector2(4,4)},
	"bridge":{"title": "Bridge", "level": 2, "cash": 35, "wood": 4, "stone": 2, "metal": 1, "hours": 4, "benefit": "Cross water","size":Vector2(4,4)},
}

static func size_of(b:Dictionary) -> Vector2:
	var size=ITEMS[b.kind].size
	return Vector2(size.y,size.x) if int(b.get("turn",0))%2 else size
