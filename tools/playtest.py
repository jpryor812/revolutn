#!/usr/bin/env python3
"""Read Banana Company's local playtest logs. No dependencies or network."""
import argparse
import csv
import json
import re
import sys
import time
from collections import Counter, defaultdict
from html import escape
from pathlib import Path

ROOT = Path.home() / "Library/Application Support/Godot/app_userdata/Banana Company - Exploration/playtests"
FIRMS = ["You", "Imperial Fruit", "El Dorado", "Paradise Produce"]


def history(root, segment):
    """Follow exact save boundaries, including multiple rewinds in one session."""
    chain, seen, limit = [], set(), None
    while segment:
        if not re.fullmatch(r"[0-9]+-[0-9]+-[0-9]+", segment) or segment in seen:
            raise ValueError("Invalid or circular playtest reference")
        seen.add(segment)
        path = root / (segment + ".jsonl")
        if not path.exists() and chain:
            print("Missing earlier segment. Showing partial history.", file=sys.stderr)
            break
        part = []
        with path.open("rb") as stream:
            for line in stream:
                if not line.endswith(b"\n"):  # Live write or interrupted final record.
                    break
                event = json.loads(line)
                if event["seq"] != len(part) + 1:
                    raise ValueError(f"Sequence gap in {path.name}")
                part.append(event)
                if limit is not None and event["seq"] == limit:
                    break
        if limit and len(part) < limit:
            print("Truncated earlier segment. Showing partial history.", file=sys.stderr)
        if not part:
            break
        header = part[0]["data"]
        if header["format"] != 1 or header["segment"] != segment:
            raise ValueError(f"Unexpected header in {path.name}")
        chain.append(part)
        parent = header.get("parent", {})
        segment, limit = parent.get("segment"), parent.get("seq")
    return [event for part in reversed(chain) for event in part]


def summarize(events):
    days, orders, markets, companies, pages = [], [], [], [], defaultdict(Counter)
    raids, weapons, repairs, work = [], [], [], []
    states, signed, issues = defaultdict(dict), {}, Counter()
    sold = Counter()
    previous_scores = {}
    for event in events:
        day, kind, d = event["day"], event["event"], event["data"]
        state = states[day]
        if kind == "issues":
            issues.update(d)
        elif kind == "trade/accepted":
            signed[d["id"]] = d
        elif kind in ("trade/paid", "trade/failed"):
            offer = signed.get(d["id"], {})
            costs = sum(d.get(k, 0) for k in ("fuel", "overhead", "dividend", "export_tax", "worker_dividend", "penalty"))
            orders.append(dict(day=day, city=d["city"], order=d["id"], outcome=d["state"],
                               crates=d["crates"], landed=d["landed"], sailed=int(d["departure"] // 1440 + 1) if "departure" in d else "",
                               promised=offer.get("pay_day", ""), sellers=d.get("sellers", ""),
                               forecast_cents=offer.get("expected_cents", ""), paid_cents=d.get("settled_cents", ""),
                               gross=d["paid"], after_direct_costs=d["paid"] - costs))
        elif kind == "trade/passed":
            state["passed"] = state.get("passed", 0) + 1
        elif kind == "repair":
            repairs.append(dict(day=day, wood=d.get("wood",0), metal=d.get("scrap_metal",0), stone=d.get("stone",0)))
        elif kind in ("defense", "end_day", "before_close", "raid", "siege"):
            state[kind] = d
        elif kind == "closed":
            stats, books, farm, firms = d["stats"], d["books"], d["farm"], d["companies"]
            defense = state.get("defense", {})
            report = defense.get("report", {})
            raid = state.get("raid", {})
            combat = Counter(defense.get("stats",{}))
            combat.subtract(raid.get("stats",{}))
            if report:
                troops = Counter(t["kind"] for t in raid.get("troops",[]))
                raids.append(dict(day=day, seconds=round(combat["raid_ms"]/1000,1), held=report.get("plaza_held",""),
                                  approach=", ".join(raid.get("fronts",[])), enemies=report["sent"],
                                  forces=", ".join(f"{n} {k}" for k,n in troops.items()),
                                  siege=raid.get("siege",""), bombardments=state.get("siege",{}).get("shots",0),
                                  damage=round(combat["damage"],1), downed=combat["bonked"],
                                  captured=report.get("local",{}).get("port",{}).get("held",0), stolen=report.get("stolen",0),
                                  damaged_buildings=len(defense["buildings"]["damage"]), shots=combat["shots"], hits=combat["hits"]))
                for key,n in combat.items():
                    if key.startswith("turret/") and key.endswith("/shots") and n:
                        _,weapon,site,operator,_ = key.split("/")
                        weapons.append(dict(day=day, weapon=weapon, site=site, operator=operator, shots=n,
                                            ammo=combat[key[:-5]+"ammo"], direct_hits=combat[key[:-5]+"hits"] if weapon!="mortar" else ""))
            plan = state.get("end_day", {})
            pre = state.get("before_close", {})
            bids = [b for b in d["bids"] if b["mine"] > 0]
            for city, sellers in d["cities"].items():
                for i, item in sellers.items():
                    sold[int(i)] += item["sold"]
                    markets.append(dict(day=day, city=city, company=FIRMS[int(i)], sold=item["sold"],
                                        revenue=item["gross"], sellers=len(sellers)))
            total = sum(sold.values())
            for i, company in enumerate(firms):
                score = company["marks"]
                companies.append(dict(
                    day=day, company=FIRMS[i], **company,
                    score_rank=1 + sum(f["marks"] > score for f in firms),
                    score_vs_you=score - firms[0]["marks"],
                    score_change=score - previous_scores[i] if i in previous_scores else None,
                    value_rank=1 + sum(f["value"] > company["value"] for f in firms),
                    value_vs_you=company["value"] - firms[0]["value"],
                    crates_sold=sold[i], market_share_pct=round(100 * sold[i] / total, 1) if total else None))
                previous_scores[i] = score
            for key, value in stats.items():
                if "/" not in key:
                    continue
                metric, page = key.split("/", 1)
                if metric == "work":
                    job, activity = page.split("/",1)
                    work.append(dict(day=day, job=job, activity=activity, samples=value))
                if metric in ("page_ms", "rebuilds", "rebuild_us"):
                    pages[page][metric] += value
                if metric == "slowest_us":
                    pages[page][metric] = max(pages[page][metric], value)
            def fps(phase):
                ms = stats.get(phase + "_ms", 0)
                return round(stats.get(phase + "_frames", 0) * 1000 / ms, 1) if ms else ""
            def seconds(*phases):
                return round(sum(stats.get(p + "_ms", 0) for p in phases) / 1000, 2)
            samples = stats.get("storage_samples",0)
            days.append(dict(
                day=day, cash=books["cash"], free=firms[0]["cash"], value=firms[0]["value"],
                marks=firms[0]["marks"], debt=firms[0]["debt"], sales=books["sales"], wages=books["wages"],
                operating=books["trading"], net=books["net"], hired=firms[0]["staff"], happiness=d["happiness"],
                partners=plan.get("partners",""), specialists=plan.get("specialists",""), trees=farm["trees"],
                mature_trees=farm.get("mature_trees"), yield_bonus_pct=farm.get("yield_bonus_pct"), harvested=stats.get("harvested",0), shipped=stats.get("shipped",0),
                spoiled=stats.get("rotted",0), stored=farm["stored"], capacity=farm["capacity"],
                used_pct=round(stats["storage_sum_pct"]/samples,1) if samples else "",
                full_pct=round(100*stats.get("storage_full",0)/samples,1) if samples else "",
                passed=state.get("passed",0), bids=len(bids), won_bids=sum(b["winner"] == 0 for b in bids),
                arrivals=stats.get("cart_arrivals",0), partner_crates=pre.get("crate_received",0),
                held=report.get("plaza_held",""), enemies=report.get("sent",""), knockouts=report.get("knocked_out",""),
                stolen=report.get("stolen",""), captured=report.get("local",{}).get("port",{}).get("held",""),
                damage=round(stats.get("damage",0),1), shots=stats.get("shots",0), hits=stats.get("hits",0),
                downed=stats.get("bonked",0), departures=stats.get("walked_out",0),
                menu_s=seconds("menu"), planning_s=seconds("planning","menu","construction","visit"), raid_s=seconds("raid"),
                sim_ms=round(stats.get("simulation_us",0)/1000,1), settlement_ms=round(stats.get("settlement_us",0)/1000,1),
                menu_fps=fps("menu"), raid_fps=fps("raid"), menu_stalls=stats.get("menu_stalls",0),
                raid_stalls=stats.get("raid_stalls",0)))
    menus = [dict(page=p, seconds=round(v["page_ms"]/1000,1), builds=v["rebuilds"],
                  mean_ms=round(v["rebuild_us"]/max(1,v["rebuilds"])/1000,1), worst_ms=round(v["slowest_us"]/1000,1))
             for p,v in sorted(pages.items(), key=lambda pair: -pair[1]["page_ms"])]
    return dict(days=days, work=work, raids=raids, weapons=weapons, repairs=repairs, orders=orders, companies=companies, markets=markets, menus=menus,
                issues=[dict(location=k, count=n) for k,n in issues.most_common()])


def table(rows, columns=None):
    if not rows:
        return "<p>No observations yet.</p>"
    keys = columns or list(rows[0])
    head = "".join(f'<th>{escape(k.replace("_"," ").capitalize())}</th>' for k in keys)
    body = ""
    for row in rows:
        tag = '<tr class="you">' if row.get("company") == "You" else "<tr>"
        body += tag + "".join(f"<td>{escape(str(row[k]))}</td>" for k in keys) + "</tr>"
    return f'<div class="scroll"><table><thead><tr>{head}</tr></thead><tbody>{body}</tbody></table></div>'


def chart(title, days, series, threshold=None):
    if not days:
        return ""
    colors = ["#11564d", "#bd532c", "#8163aa", "#237ba0"]
    values = [v for _, data in series for v in data]
    low, high = min(0,min(values)), 25 if threshold else max(1,max(values))
    def y(v):
        return 150 - 132*(v-low)/(high-low)
    svg = f'<path d="M78 {y(0)} H690" stroke="#b7b4a6"/>'
    if threshold:
        svg += f'<path d="M78 {y(threshold)} H690" stroke="#927432" stroke-dasharray="5 4"/><text x="2" y="{y(threshold)+5}">{threshold}</text>'
    legend = ""
    for (label,data), color in zip(series,colors):
        points = [(80+606*i/max(1,len(days)-1),y(v)) for i,v in enumerate(data)]
        coords = " ".join(f"{x:.1f},{a:.1f}" for x,a in points)
        dash = ' stroke-dasharray="7 4"' if threshold and label != "You" else ""
        svg += f'<polyline points="{coords}" fill="none" stroke="{color}" stroke-width="2.4"{dash}/>'
        for day, (x,a), value in zip(days, points, data):
            svg += f'<circle cx="{x}" cy="{a}" r="3" fill="{color}"><title>Day {day["day"]} · {label} · {value:,}</title></circle>'
        legend += f'<b style="color:{color}">● {label}</b> '
    return f"""<section><h2>{title}</h2>{legend}
    <svg viewBox="0 0 704 184">{svg}<text x="2" y="22">{high:,.0f}</text>
    <text x="2" y="153">{low:,.0f}</text><text x="76" y="178">Day {days[0]['day']}</text>
    <text x="690" y="178" text-anchor="end">Day {days[-1]['day']}</text></svg></section>"""


def standings(data):
    """Compare a single day at a time, keeping joint ranks on ties."""
    by_day = defaultdict(list)
    for row in data["companies"]:
        by_day[row["day"]].append(row)
    if not by_day:
        return ""
    last = len(by_day) - 1
    parts = ['<section id="standings"><h2>Company standings</h2>']
    if last:
        parts.append(f'<label>Review day <input type="range" min="0" max="{last}" value="{last}" '
                     'oninput="this.closest(\'section\').querySelectorAll(\'article\').forEach((a,i)=>a.hidden=i!=this.value)"></label>')
    for index, (day, firms) in enumerate(by_day.items()):
        rows = []
        for f in sorted(firms, key=lambda r:r["score_rank"]):
            change, share = f["score_change"], f["market_share_pct"]
            rows.append({
                "rank": f'#{f["score_rank"]}', "company": f["company"],
                "score": f'{f["marks"]}/25', "change": "—" if change is None else f"{change:+}",
                "vs you": "—" if f["company"] == "You" else f'{f["score_vs_you"]:+}',
                "value rank": f'#{f["value_rank"]}', "value": f'${f["value"]:,}',
                "free cash": f'${f["cash"]:,}', "debt": f'${f["debt"]:,}',
                "sold": f'{f["crates_sold"]:,}', "share": "—" if share is None else f"{share:.1f}%",
                "staff": f["staff"], "ships": f.get("ships","—")})
        hidden = "" if index == last else " hidden"
        parts.append(f'<article{hidden}><h3>After Day {day}</h3>{table(rows)}</article>')
    parts.append('<p>Change tracks points gained since the previous recorded day. A positive gap means the rival leads you. '
                 'Sales and market share count crates sold across all cities through the selected day.</p>'
                 '<p>You earn achievements. Rivals score for partnerships, specialists, ships, orders, farming and time. '
                 'The dashed line at 20 points marks the score requirement. Victory also depends on finances, '
                 'and you need three achievements in each category.</p></section>')
    return "".join(parts)


def findings(data):
    days = data["days"]
    if not days:
        return "The first report appears after you finish a night."
    lowest = min(days,key=lambda d:d["cash"])
    lines = [f'Lowest morning balance was ${lowest["cash"]:,} after Day {lowest["day"]}.']
    latest = [r for r in data["companies"] if r["day"] == days[-1]["day"]]
    if latest:
        own = latest[0]
        leaders = [r["company"] for r in latest if r["score_rank"] == 1]
        gap = max(r["score_vs_you"] for r in latest)
        lead = f'{gap} point{"s" if gap != 1 else ""} behind {" and ".join(leaders)}' if gap else (
            "tied for first" if len(leaders) > 1 else "in first place")
        lines.insert(0, f'You have {own["marks"]}/25 points, {lead}. '
                        f'Your score ranks #{own["score_rank"]} and your company value ranks #{own["value_rank"]}.')
    blocked = [d["day"] for d in days if d["capacity"] and d["stored"]>=d["capacity"] and not d["harvested"]]
    if blocked:
        lines.append("Storage finished full with no harvest on " + ", ".join(f"Day {n}" for n in blocked) + ".")
    for key,word in [("departures","resident departures"),("spoiled","crates spoiled")]:
        n = sum(d[key] for d in days)
        if n:
            lines.append(f"{n:,} {word}.")
    failed = sum(row["outcome"]=="failed" for row in data["orders"])
    if failed:
        lines.append(f'{failed} of {len(data["orders"])} settled contracts failed.')
    bids = sum(d["bids"] for d in days)
    if bids:
        lines.append(f'Won {sum(d["won_bids"] for d in days)} of {bids} competitive bids.')
    sold = sum(r["sold"] for r in data["markets"])
    if sold:
        own = sum(r["sold"] for r in data["markets"] if r["company"]=="You")
        lines.append(f'Your company supplied {own:,} of {sold:,} crates sold across all cities ({own/sold:.1%}).')
    return " ".join(lines)


def dashboard(data, segment, simulated=False):
    days = data["days"]
    html = f"""<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width">
<title>Puerto Platanera · Playtest</title><style>
body{{background:#f7f1df;color:#233a34;margin:3vw auto;padding:0 3vw;max-width:1260px;font:16px/1.5 system-ui}}
header{{background:#124f46;color:#fff8e3;padding:24px 32px;border-bottom:5px solid #e5ae40}}
h1,h2{{margin:.2em 0;font-family:Georgia,serif}}h2{{color:#124f46}}header b{{color:#ffd373;letter-spacing:2px}}
main{{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(460px,100%),1fr));gap:16px}}
section{{padding:18px;margin-top:16px;background:#fffdf5;border-top:2px solid #b58d45}}
section b{{font-size:14px;margin-right:12px}}svg{{display:block;width:100%;margin-top:15px;font-size:13px;fill:#5e665e}}
.scroll{{overflow:auto;max-height:460px}}table{{border-collapse:collapse;width:100%;font-variant-numeric:tabular-nums}}
td,th{{text-align:right;padding:7px 12px;white-space:nowrap}}td:first-child,th:first-child{{text-align:left}}
th{{position:sticky;top:0;background:#dbe7db}}tr:nth-child(even){{background:#f5efde}}
#standings tr.you{{background:#154f46;color:#fff8df;font-weight:bold}}
#standings h3{{display:inline-block;margin:8px 0}}#standings label{{float:right;margin-top:8px}}
#standings input{{accent-color:#11564d;vertical-align:middle;width:min(32vw,340px)}}
#standings p{{font-size:14px;margin-bottom:0}}#standings td,#standings th{{padding:8px}}
</style><header><b>BANANA COMPANY &nbsp; / &nbsp; PLAYTEST</b><h1>Puerto Platanera</h1>
{len(days)} completed days · Local run {escape(segment)}</header>"""
    if simulated:
        html += "<p><strong>Automated test.</strong> Combat and menu timings in this example do not represent human play.</p>"
    html += "<section><h2>Observations</h2>"+escape(findings(data))+"</section>"+standings(data)+"<main>"
    for title, field in [("Company score · points","marks"), ("Company value · $","value")]:
        series = [(name,[r[field] for r in data["companies"] if r["company"]==name]) for name in FIRMS]
        html += chart(title, days, series, 20 if field=="marks" else None)
    for title, keys in [("Cash & debt · $",["cash","free","debt"]),("Supply chain · crates",["harvested","shipped","spoiled"]),
                        ("Time in play · seconds",["planning_s","raid_s"])]:
        html += chart(title, days, [(k.replace("_s","").title(),[row[k] for row in days]) for k in keys])
    html += "</main><p>Cash and stock are measured the next morning. Planning includes menus, construction and visits. Background time is excluded. Used % is average storage utilization. Full % is the share of half-hour samples at capacity. Hover over points for exact values.</p>"
    for title,key,cols in [
        ("Night defense","raids",""),
        ("Emplacements · direct hits exclude mortar splash","weapons",""),
        ("Repair materials spent","repairs",""),
        ("Daily accounts","days","day sales wages operating net cash free debt value marks"),
        ("Production","days","day trees mature_trees yield_bonus_pct harvested shipped spoiled stored capacity used_pct full_pct"),
        ("Contract settlements · estimated direct costs only","orders",""),
        ("City sales","markets",""),
        ("Journal · time and rebuild cost","menus",""),
        ("Performance · stalls of at least 100 ms","days","day menu_fps menu_stalls raid_fps raid_stalls sim_ms settlement_ms"),
        ("Engine diagnostics","issues","")]:
        html += f"<section><h2>{title}</h2>"+table(data[key], cols.split())+"</section>"
    return html


def export(folder, data, segment, simulated=False):
    folder.mkdir(parents=True, exist_ok=True)
    for name,rows in data.items():
        with (folder/(name+".csv")).open("w", newline="", encoding="utf-8") as f:
            if rows:
                writer = csv.DictWriter(f,fieldnames=list(rows[0]))
                writer.writeheader()
                writer.writerows(rows)
    (folder/"report.html").write_text(dashboard(data, segment, simulated),encoding="utf-8")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root",type=Path,default=ROOT)
    parser.add_argument("--segment",help="Specific attempt ID (default is most recently written)")
    parser.add_argument("--output",type=Path,help="Write an offline HTML report and CSV tables")
    parser.add_argument("--watch",action="store_true",help="Follow the current game until Ctrl+C")
    args = parser.parse_args()
    previous = None
    while True:
        files = list(args.root.glob("*.jsonl"))
        if files or args.segment:
            segment = args.segment or max(files,key=lambda f:f.stat().st_mtime_ns).stem
            events = history(args.root,segment)
            if events:
                last = events[-1]
                data = summarize(events)
                signature = (segment,len(data["days"]),last["event"]=="stop",len(data["issues"]))
                if previous != signature:
                    previous = signature
                    print(f'{segment} · Day {last["day"]} · {len(data["days"])} days complete · {last["event"]}',flush=True)
                    if data["days"]:
                        row = data["days"][-1]
                        print(f'Cash ${row["cash"]:,} · value ${row["value"]:,} · harvested {row["harvested"]} · shipped {row["shipped"]} · spoiled {row["spoiled"]} · raid {row["raid_s"]}s',flush=True)
                        print(findings(data),flush=True)
                    if args.output:
                        export(args.output,data,segment,events[0]["data"].get("headless",False))
                        print(args.output/"report.html",flush=True)
        elif previous is None:
            print("Waiting for a playtest in",args.root,flush=True)
            previous = ()
        if not args.watch:
            break
        time.sleep(5)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        pass
