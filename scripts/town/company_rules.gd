extends RefCounted
## The field and the off-screen companies use the same units, crew and rates.
const Farm=preload("res://scripts/town/industrial.gd")
const InventoryData=preload("res://scripts/core/inventory.gd")
const START=InventoryData.STARTING
const CREW=["farmer","farmer","guard","guard","farmer","farmer","shipper","shipper","logger","logger","miner","miner"]
const MAX_LEVEL=10
const TRAINING=120.*60.
const OFFICE=[[0,0,0,0],[7500,4,6,0],[35000,10,24,1],[95000,18,60,2]]
const DAY=1440.
const DAILY_CRATES=4

static func daily_yield(levels:int)->float:
	return DAILY_CRATES*(1.+levels*.01)

const CHURCH=["Build the church",8,3,180,8]

static func wage(level:int)->int:
	return 4+2*maxi(1,level)

const MINUTES_PER_LEVEL = 10

static func cycle(levels:int)->float:
	return maxf(Farm.MIN_CYCLE,Farm.CYCLE-MINUTES_PER_LEVEL*levels)

static func field_limit(count:int,levels:int,distance:float)->int:
	return floori((count*65+levels*15)/(1.+distance/250.))

static func packing(upgraded:bool)->int:
	return 360 if upgraded else 240

static func timber(work:Dictionary,job:String,level:int,productivity:int,perks:Dictionary)->float:
	var time=float(work.lumber_minutes)-float(work.lumber_faster)*(level-1)
	return time*(.85 if perks.has(job) else 1.)/(1.+.01*productivity)

static func sales(hours:Dictionary,day:int,minute:float)->int:
	var total:=0.
	for date in range(day-6,day+1): total+=float(hours.get(str(date),0.))
	total+=float(hours.get(str(day-7),0.))*clampf(1.-minute/DAY,0.,1.)
	return roundi(total/(7.*DAY))

static func crop_factor(productivity:int,benefits:Array,perks:Dictionary)->float:
	return (1.+productivity*.01+benefits.count("grow")*.05)*(1.1 if perks.has("farmer") else 1.)

const WAREHOUSES={"warehouse":Farm.WAREHOUSE,"extension":Farm.ANNEX,"depot":Farm.DEPOT}
const COOP=4
const WELL=4
const PUMP=8
const PURIFIER=12

static func storage(facilities:Dictionary)->int:
	var room:=0
	for id in WAREHOUSES: room+=floori(float(facilities.get(id,0))*WAREHOUSES[id])
	if not room: return 0
	return room+floori(Farm.RACK*(float(facilities.get("rack",0))+float(facilities.get("icehouse",0))))

static func productivity(surplus:int)->int:
	return clampi(surplus/10,0,4)*5

static func guard(level:int)->int:
	return 1+(level-1)/2

# Existing houses and their gardens support the founding workforce.
static func security_minimum(residents:int)->int:
	return ceili(residents/6.)

static func services(founders:bool,estate:=false)->Dictionary:
	return {"food":12,"water":12,"beds":3,"happy":24,"defense":0 if estate else 10} if founders else {"food":4,"water":6,"beds":2,"happy":0,"defense":0}

const DATA_PATH := "res://data/town.json"
static var _data := {}

static func data() -> Dictionary:
	if _data.is_empty():
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		_data = parsed if parsed is Dictionary else {}
	return _data
