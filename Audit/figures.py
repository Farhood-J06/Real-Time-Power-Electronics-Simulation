"""Build the two GitHub charts from archived CSV files, using the Python standard library."""
from pathlib import Path
import csv
import math
from html import escape

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "Documentation" / "figures"
OUT.mkdir(exist_ok=True, parents=True)
ink, teal, orange, muted = "#123347", "#00776D", "#BD4A23", "#4A6476"


def rows(path):
    with (ROOT / path).open(encoding="utf-8-sig", newline="") as stream:
        return list(csv.DictReader(stream))


def start(title, subtitle, height):
    return [f'<svg xmlns="http://www.w3.org/2000/svg" width="1120" height="{height}" viewBox="0 0 1120 {height}" role="img">',
            f"<title>{escape(title)}</title><desc>{escape(subtitle)}</desc>",
            '<rect width="100%" height="100%" rx="16" fill="#F6FAFB"/>',
            '<g font-family="Arial, Helvetica, sans-serif">',
            label(42, 48, title, 27, ink, 700),
            label(42, 80, subtitle, 18, muted)]


def label(x, y, text, size, color, weight=400, anchor="start"):
    return (f'<text x="{x}" y="{y}" text-anchor="{anchor}" font-size="{size}" '
            f'font-weight="{weight}" fill="{color}">{escape(str(text))}</text>')


def rule(x, y, xx, yy, color="#CDDFE4", width=1, dash="none"):
    return (f'<line x1="{x}" y1="{y}" x2="{xx}" y2="{yy}" stroke="{color}" '
            f'stroke-width="{width}" stroke-dasharray="{dash}"/>')


def finish(items, name):
    (OUT / name).write_bytes(("\n".join(items + ["</g></svg>", ""])).encode())


def tracking():
    runs = {r["Case"]: rows(r["File"]) for r in rows("Audit/Captures.csv")
            if r["ID"] == "13" and r["Capture"] == "offline"}
    series = [("Delayed", orange), ("Comp", teal)]
    chart = start("One-step delay compensation", "Simulated reactive power around the command change at 60 ms  /  Test 13", 468)
    for i, (name, color) in enumerate([("Delayed", orange), ("Compensated", teal), ("Reference", ink)]):
        x = [45, 217, 449][i]
        chart.extend([rule(x, 118, x+32, 118, color, 3, "6 4" if i==2 else "none"),
                      label(x+41, 124, name, 17, color, 700)])
    def X(t):
        return 95 + (t - 58)*70
    def Y(q):
        return 347 - 262*q
    for v in [-.2, 0, .2, .4, .6]:
        chart.extend([rule(95,Y(v),795,Y(v)), label(80,Y(v)+6,f"{v:.1f}",16,muted,anchor="end")])
    for t in range(58,69,2):
        chart.append(label(X(t),426,t,16,muted,anchor="middle"))
    chart += [label(445,452,"Model time (ms)",17,ink,anchor="middle"), label(40,161,"var",17,ink)]
    for case, color in series:
        values = runs[case][580:681]
        pts = " ".join(f"{X(float(r['ModelTime_s'])*1000):.2f},{Y(float(r['q_var'])):.2f}" for r in values)
        chart.append(f'<polyline points="{pts}" fill="none" stroke="{color}" stroke-linejoin="round" stroke-width="2.6"/>')
    chart.append(f'<path d="M95 {Y(0)} H235 V{Y(.3)} H795" stroke="{ink}" stroke-width="2.2" stroke-dasharray="7 5" fill="none"/>')
    vals = {r["Case"]:r for r in rows("Audit/Tracking.csv") if r["ID"]=="13" and r["Capture"]=="offline" and r["Start_ms"]=="0"}
    chart.extend([rule(823,131,823,415),label(850,163,"RMSE reduction",19,ink,700),
                  label(850,191,"Full 100 ms record",16,muted)])
    for i,(key,cap) in enumerate([("Prmse","Active power"),("Qrmse","Reactive power")]):
        ratio=100*(1-float(vals["Comp"][key])/float(vals["Delayed"][key]))
        chart += [label(850,253+i*98,f"{ratio:.2f}%",39,teal,700),
                  label(850,282+i*98,cap,17,muted)]
    finish(chart,"control.svg")


def timing():
    data=rows("Experiments/timing/seconds.csv")
    graph=start("Peak absolute timing error by second", "Three separate 60 s runs  /  100 µs nominal step  /  Logarithmic scale  /  Test 12L", 522)
    for i in [1,2,3]:
        bottom=207+(i-1)*122
        graph.append(label(36,bottom-41,f"Run {i}",18,ink,700))
        for t in [10,100,1000]:
            y=bottom-30*math.log10(t)
            graph.extend([rule(173,y,1070,y),label(162,y+5,t,15,muted,anchor="end")])
        values=[float(q["MaxAbs_us"]) for q in data if int(q["Run"])==i]
        assert len(values)==60 and min(values)>1
        for j,v in enumerate(values):
            x=180+15*j
            graph.append(rule(x,bottom,x,round(bottom-30*math.log10(v),2),orange if v>=100 else teal,9))
    for t in [1,10,20,30,40,50,60]:
        graph.append(label(180+15*(t-1),475,t,16,muted,anchor="middle"))
    graph.append(label(42,506,"Each bar covers 10,000 intervals. Orange marks peak |Δt − 100 µs| ≥ 100 µs. Horizontal axis in seconds.",17,ink))
    finish(graph,"timing.svg")


if __name__ == "__main__":
    tracking()
    timing()
