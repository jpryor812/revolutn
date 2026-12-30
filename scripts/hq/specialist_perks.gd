extends RefCounted
## The first signing in a profession teaches the company a permanent perk.
## A job transfer or another hire in that profession never changes the bonus.
const EFFECTS={
	"farmer":"+10% plantation output",
	"builder":"−10% construction and repair cash costs",
	"guard":"+5 percentage points to guard accuracy",
	"salesperson":"+5% prices on new contracts",
	"botanist":"−15% research time",
	"scout":"−20% village and specialist search time",
	"recruiter":"−15% time between radio recruits"
}

static func has(s,role):
	return s.get("race",{}).get("perks",{}).has(role)

static func guard_accuracy(s,level):
	return 20+5*level+(5 if has(s,"guard") else 0)
