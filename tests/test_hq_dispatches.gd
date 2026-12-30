extends "res://tests/test_hq_menu_art.gd"

const Guard=preload("res://scripts/hq/guard_orders.gd")
func dismiss():
	g.ui.pop.hide()
	g.pending.clear()

func run():
	preload("res://scripts/fx/sfx.gd").muted=true
	seed(351)
	g=load("res://scenes/hq.tscn").instantiate()
	g.intro=false
	root.add_child(g)
	current_scene=g
	await process_frame
	var s=g.s
	g.town.desk.next=1e6 # Isolate the scheduled raid from unrelated requests.
	g.economy.buy_rig("small")
	g.economy.sign(s.econ.offers[0].id)
	g.turns.advance(g)
	var r=s.week_review
	verify(g.ui.pop.visible and r.turn==1 and r.spent==450+192+g.economy.bill() and r.net==r.earned-r.spent and s.cash==8000+r.net,"Report counts cart purchase and settlement")
	await capture("Week")
	await click(button(g.ui.pop,g.turns.Review.next_title(g)))
	dismiss()
	var original=s.cash
	g.pay(75)
	g.reward("cash",100)
	g.turns.advance(g)
	r=s.week_review
	verify(r.spent>=75 and r.earned>=100 and r.net==s.cash-original and r.net==r.earned-r.spent,"Week boundary is not double counted")
	dismiss()
	g.show_page("Ledger")
	await process_frame
	await click(button(g.ui.body,"Last weekly report"))
	verify(g.ui.pop.visible,"Reopen from Ledger")
	await click(button(g.ui.pop,"Back to planning"))
	g.close_page()
	s.cash=200000
	s.level=8
	s.projects=18
	s.orders=60
	s.varieties.append_array(["Cavendish","Plantain"])
	for i in range(1,4):
		g.office.confirm(g)
		for frame in 3:await process_frame
		await click(button(g.ui.pop,"Upgrade office"))
		verify(s.era==i and g.ui.pop.visible and g.ui.dialog.size.y<=root.get_visible_rect().size.y-36,"Upgrade %d fits window"%i)
		await capture("Era%d"%i)
		await click(button(g.ui.pop,"Continue"))
	verify(s.cash==62500,"Upgrade paid once per tier")
	for pct in [0.,5.,20.,100.,300.]:
		for i in range(1,4):
			s.era=i
			g.town.desk.sales_staff=[[168.,pct]]
			g.economy.offers()
			var o=s.econ.offers[2]
			verify(o.n<=g.economy.HULLS.values()[i][2] and o.n==roundi(o.listed*(1.+pct*.01)),"Flagship fits after %.0f%% boost in tier %d"%[pct,i])
	s.defense.major=false
	s.defense.due=g.now()+1
	s.seed=3
	g.turns.advance(g)
	verify(s.attack_pending and g.ui.pop.visible and not g.battle,"Report precedes an attack")
	dismiss()
	g.turns.frame(g,0.)
	verify(g.turns.preparing(g) and button(g.ui.pop,"Delegate")!=null,"Minor raid offers guard command")
	await capture("Defense")
	var id=s.defense.raids
	# Exercise the treasury loss even if the campaign seed would win.
	while Guard.roll(g,id,false)<=Guard.home_odds(g):s.seed+=1
	var wins=s.wins
	var money=s.cash
	var size=s.defense["size"]
	await click(button(g.ui.pop,"Delegate"))
	Guard.hold(g,id)
	verify(s.defense.raids==id+1 and not g.battle and not g.turns.preparing(g) and s.wins==wins and s.cash==money-75*size,"A lost delegated raid costs $75 per attacker once")
	dismiss()
	s.defense.major=true
	verify(not Guard.home_odds(g) and not Guard.cart_option(g,0,9),"Major raids and large escorts remain personal")
	var c=s.council
	c.report=11
	c.cart_size=4
	c.cart_cash=240
	c.cart_source=-1
	c.convoy=g.now()+24
	while Guard.roll(g,c.report,true)>Guard.odds(g,4,true):c.report+=1
	var saved=c.report
	var wood=s.wood
	g.save_path="user://test_hq_guard.save"
	var roll=Guard.roll(g,saved,true)
	verify(g.save_game() and g.load_game() and g.s.council.report==saved and Guard.roll(g,saved,true)==roll,"Reload retains the convoy and roll")
	s=g.s
	g.show_page("Villages")
	await process_frame
	await click(button(g.ui.body,"Send guards"))
	Guard.ambush(g,saved)
	verify(not g.mission and not g.battle and s.wood==wood+20 and not s.council.cart_size,"Guards collect cargo once")
	g.close_page()
	# Another scout report must not change a pending wagon's identity.
	c=s.council
	c.cart_size=5
	c.convoy=g.now()+24
	c.cart_source=0
	c.cart_id=saved
	while Guard.roll(g,c.cart_id,true)>Guard.odds(g,5,true):c.cart_id+=1
	c.report=c.cart_id+1
	s.villages[0].loyalty=30
	Guard.ambush(g,c.cart_id)
	for frame in 3:await process_frame
	await click(button(g.ui.pop,"Return"))
	verify(s.villages[0].loyalty==45 and c.recovery<0,"Returning delegated cargo preserves the loyalty choice")
	g.turns.Review.toggle(g)
	g.turns.advance(g)
	verify(s.week_review.turn==4 and s.week==5,"Quiet reports still close the books after reload")
	quit(int(failures>0))
