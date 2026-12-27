extends RefCounted
## The cash balance may already be negative after upkeep. An overdraft is
## separate from wages owed, never another charge against the employee.
const LIMIT := 3

static func insolvent(t) -> bool:
	return int(t.civic.get("distress",0)) >= LIMIT and (t.owed>0 or t.money<0)

static func settle(t) -> bool:
	var last:=int(t.civic.get("distress",0))
	if t.owed==0 and t.money>=0:
		t.civic.distress=0
		return false
	t.civic.distress=mini(last+1,LIMIT)
	return last<LIMIT and insolvent(t)

static func repay(t) -> bool:
	var amount:=mini(t.money,t.owed)
	if amount<=0: return false
	# Update the debt before emitting the ledger change. A second click
	# cannot pay the same wages, even after a partial payment and reload.
	t.owed-=amount
	if t.owed==0: t.civic.distress=0
	t.book(-amount,"wages","Payroll arrears")
	return true

static func status(t) -> String:
	if t.owed==0 and t.money>=0: return "Payroll current • $%d due at midnight"%t.bill()
	var debt:="Wages owed $%d • Cash $%d"%[t.owed,t.money]
	var remedy:="Sell stock at the dock to recover" if t.money<=0 else "Pay arrears to recover"
	if insolvent(t): return "%s • Partner harvests paused • %s"%[debt,remedy]
	return "%s • %d/%d days in distress • At three, partner harvests stop and a worker may leave. %s"%[debt,t.civic.get("distress",0),LIMIT,remedy]
