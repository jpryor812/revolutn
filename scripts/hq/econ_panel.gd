extends RefCounted

func draw(sim,ui,key):
	var g=sim.g
	var e=sim.e
	var rates=sim.insights
	match key:
		"Production":
			ui.heading("Farm to port   •   %d%% efficient"%rates.efficiency)
			ui.text(rates.hint)
			var book=sim.project()
			var rows=[]
			for pair in [["opening","Opening stock"],["picked","+ Home harvest"],["received","+ From partners"],["added","+ Other receipts"],["used","− Local use & sales"],["rotted","− Spoilage"],["sent","− Shipped"],["close","Left in storage"],["paid","Net receipts   $"]]:
				rows.append([pair[1],str(book[0][pair[0]]),str(book[1][pair[0]])])
			ui.table(["Crates • projected","Today","Tomorrow"],rows)
			ui.row("Stored now","%d / %d"%[sim.stock(e),sim.road.storage])
			ui.row("Shelf life","%d hours"%sim.shelf_life())
			ui.text("Forecast holds staffing, supply and signed orders constant. Future shop use and raid losses excluded.")
			ui.heading("Capacity   •   crates per day")
			ui.table(["Stage","Capacity"],[
				["Grove • %d trees"%rates.trees,str(floori(rates.possible))],
				["Picking",str(floori(rates.farm))],["Packing",str(rates.pack)],["Transport",str(floori(rates.haul))],
				["Fleet • fastest eligible runs",str(floori(rates.vessels))],["Orders left to load",str(rates.demand)]])
			ui.text("Efficiency measures how much of a day's potential crop the slowest stage and signed demand can cover. 100% means capacity for every crate.")
			ui.buttons([["Logistics",g.show_page.bind("Logistics")],["Fleet",g.show_page.bind("Fleet")],["Review buyers",g.show_page.bind("Shipping")],["Build",g.show_page.bind("Build")]])
			for fruit in sim.road.crop:ui.row(fruit,"%d trees  •  %d stored"%[sim.road.crop[fruit],sim.stock(e,fruit)])
		"Shipping":
			ui.heading("Contracts   •   %d / %d"%( [e.signed.size(),sim.slots()] ))
			ui.text("Boats leave with a full load or the last batch of an order. Payment on arrival. Late crates cost 10% of their value.")
			ui.row("Partner dividends","%d%% of gross"%sim.shares())
			for o in e.signed:
				ui.row(o.city+" • "+o.fruit,"%d/%d loaded   •   %d delivered"%[o.sent,o.n,o.delivered])
				ui.row("Balance $%d"%roundi(o.price*(o.n-o.delivered)),"%.1fh left"%(o.due-g.now()))
			if not e.signed:ui.text("No active sales. Choose a buyer below.")
			ui.heading("Today's offers")
			for o in e.offers:
				var eligible=e.fleet.filter(func(b):return sim.suitable(b,o))
				var hull=sim.HULLS[sim.HULLS.keys()[int(o.tier)]][0]
				var amount=sim.price(o)
				ui.row(o.city+"   •   "+o.fruit,"%d × $%.2f = $%d"%[o.n,amount,roundi(o.n*amount)])
				var required=0
				for job in e.signed:
					if job.fruit==o.fruit:required+=job.n-job.sent
				var short=maxi(0,required+o.n-sim.stock(e,o.fruit))
				var harvest=rates.rate*float(sim.road.crop.get(o.fruit,0))/maxi(1,rates.reachable)
				var soonest=INF
				for boat in eligible:soonest=minf(soonest,o.hours*sim.HULLS[boat.kind][3])
				var gap=maxi(0,short-floori(harvest*maxf(0.,o.window-soonest)/24.))
				var reason=""
				if not eligible:reason="Need a qualifying ship."
				elif e.signed.size()>=sim.slots():reason="No contract slots. Add a boat or partner."
				elif not sim.road.docks:reason="Repair or build a dock."
				elif e.get("arrears",0)>0:reason="Fleet suspended for unpaid upkeep."
				var status="Test for available sailings."
				if gap>0 and eligible:status="Home crop short by %d before last sailing in %.1fh."%[gap,o.window-soonest]
				ui.text("%s or better  •  %dh to deliver  •  "%[hull,o.window]+(reason if reason!="" else status))
				ui.buttons([["Test schedule",sim.inspect.bind(o),not eligible],["Sign • "+o.city,sim.propose.bind(o),reason!=""]])
				var p=sim.preview
				if p.get("id",-1)==o.id:
					ui.row("Test • %.1fh ago"%(g.now()-p.tested),"%d / %d delivered in %.1fh"%[p.landed,o.n,p.hours])
					if p.landed<o.n:
						ui.text("%d short. Check fruit, cart routes and ship availability before signing."%(o.n-p.landed))
					ui.text("Includes signed orders and partner routes. Assumes upkeep is paid. Retest after changes.")
			ui.buttons([["Fleet",g.show_page.bind("Fleet")],["Buy supplies",g.show_page.bind("Market")]])
		"Manifest":
			ui.heading("Manifest   /   Signed orders")
			var rows=[]
			for order in e.signed:
				var loaded=0
				for boat in e.fleet:
					if boat.load and boat.order==order.id:loaded+=boat.load
				rows.append([order.city+"  •  "+order.fruit,order.n-order.delivered-loaded,loaded,order.delivered,"%.1f h"%(order.due-g.now())])
			ui.table(["Destination","To load","At sea","Paid","Due in"],rows)
			if not rows:ui.action("View open contracts",g.show_page.bind("Shipping"))
			for boat in e.fleet:
				if boat.load:ui.row(sim.HULLS[boat.kind][0]+" → "+boat.city,"%d crates   •   %.1f h to delivery"%[boat.load,boat.at-g.now()])
		"Market":
			ui.heading("Captain Hale   •   dock market")
			ui.row("Gros Michel","%d open storage slots"%sim.stockroom())
			for keyname in sim.SUPPLIES:
				var price=sim.lot_price(keyname,1)
				ui.row(keyname.capitalize(),"$%d per unit"%price)
				var opts=[]
				for n in [1,10,50]:
					var total=sim.lot_price(keyname,n)
					opts.append(["Buy %d  $%d"%[n,total],sim.supply.bind(keyname,n),g.s.cash<total or (keyname=="crates" and n>sim.stockroom())])
				ui.buttons(opts)
			ui.action("Sell up to 10 crates • $2 each",sim.sell,sim.stock(e)<=e.reserve)
			ui.row("Reserve at home",str(e.reserve))
			ui.buttons([["− 5",func():e.reserve=maxi(0,e.reserve-5)],["+ 5",func():e.reserve=mini(sim.road.storage,e.reserve+5)]])
			ui.text("Reserve protects stock from automatic exports and galley sales.")
		"Fleet":
			ui.heading("Fleet   •   $%d daily upkeep"%sim.bill())
			if e.get("arrears",0)>0:ui.text("Service paused until $%d arrears are available."%e.arrears)
			for boat in e.fleet:
				var spec=sim.HULLS[boat.kind]
				ui.row(spec[0]+" • %d crates"%spec[2],"%s • %d aboard • %.1fh"%[boat.city,boat.load,boat.at-g.now()] if boat.load>0 else "Moored")
			for kind in sim.HULLS:
				var spec=sim.HULLS[kind]
				var lock=g.s.level<spec[5] or (spec[5]>=5 and not sim.road.fleet_access)
				ui.row(spec[0]+" • Lv %d"%spec[5],"%d crates • $%d/day"%[spec[2],spec[4]])
				ui.action("Buy $%d"%spec[1]+(" • Shipyard" if spec[5]>=5 else ""),sim.buy_ship.bind(kind),lock or e.fleet.size()>=6 or spec[1]>g.s.cash)
			ui.action("Transport routes",g.show_page.bind("Logistics"))
		"Logistics":
			ui.heading("Transport routes")
			ui.text("One farmer drives each vehicle automatically. Shorter routes and better roads reduce cycle time. A train needs connected tracks near packing, storage and dock.")
			for i in g.s.vehicles.size():
				var rig=g.s.vehicles[i]
				var info=sim.route_data[i]
				var name=sim.Routes.RIGS[rig.kind][0]
				var dest="Home" if rig.partner<0 else g.s.villages[int(rig.partner)].name
				ui.row(name+" → "+dest,"%.1fh • %d/day"%[info.hours,floori(info.capacity)] if not is_inf(info.hours) else "Check driver & route")
				var opts=[["Home",sim.route.bind(i,-1),rig.partner<0]]
				for j in g.s.villages.size():
					var v=g.s.villages[j]
					if v.partner:
						var spur=rig.kind=="train" and not v.get("spur",false)
						opts.append([v.name+(" $1200 rail" if spur else ""),sim.route.bind(i,j),rig.partner==j or (spur and g.s.cash<1200),"%d crates ready • %d m away"%[v.stock,v.distance]])
				ui.buttons(opts)
			ui.heading("Buy transport")
			for kind in sim.Routes.RIGS:
				var spec=sim.Routes.RIGS[kind]
				ui.row(spec[0]+" • "+spec[5],"%d cargo • $%d/day"%[spec[2],spec[4]])
				ui.action("Buy $%d"%spec[1],sim.buy_rig.bind(kind),not g.sites(spec[5]) or spec[1]>g.s.cash)
