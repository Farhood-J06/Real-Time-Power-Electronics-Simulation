"""Read the preserved inputs only. No MATLAB, hardware or network calls."""
from pathlib import Path
from readmat import load
import numpy as np, csv, re, sys
A = Path(__file__).resolve().parent
F = A.parent
E = F / 'Experiments'
dirs = {int(d.name[5:7]): d for d in E.glob('Test_*100us')}
dirs[2] = E / 'Test_02_Sine_50us'

def data(f):
    return np.genfromtxt(f, delimiter=',', names=True, encoding='utf-8-sig')

def write(name, items):
    keys = list(dict.fromkeys((k for r in items for k in r)))
    with (A / (name + '.csv')).open('w', newline='', encoding='utf-8-sig') as f:
        w = csv.DictWriter(f, keys)
        w.writeheader()
        w.writerows(items)

def rms(x):
    return np.sqrt(np.mean(np.abs(x) ** 2))

def mx(x):
    return np.max(np.abs(x))

def test(x, y, tol=1e-08):
    e = mx(np.array(x) - np.array(y))
    assert e < tol, (e, tol)
    return e

def ref(n, t):
    if n < 3:
        return np.sin(100 * np.pi * t)
    if n < 5:
        return (1 if n == 3 else 0.1) * (1 - np.exp(-1000 * t))
    w = np.sqrt(10000000.0 - 500 ** 2)
    return 1 - np.exp(-500 * t) * (np.cos(w * t) + 500 / w * np.sin(w * t))

def stat(x, q):
    return np.quantile(x, q, method='inverted_cdf')

def arr(c, keys):
    return np.column_stack([c[k] for k in keys.split()])

def ph(x):
    return np.sqrt(2) * np.mean(x * np.exp(-1j * np.pi * np.arange(600, 1000) / 100).reshape((-1,) + (1,) * (x.ndim - 1)), axis=0)
windows = [(10, 30), (40, 60), (80, 100), (30, 35), (60, 65), (0, 100)]
rows = []
records = []
tracks = []
studies = {}
ss = []
grid = []

def add(n, tag, path, t, y, e=None, s=None, c=None, case='', diff=None):
    """Accumulate one capture. Time is in seconds and e is prior compute time in microseconds."""
    T = 50 if n == 2 else 100
    r = dict(ID=f'{n:02}', Capture=tag, Case=case, N=len(t), Ts_us=T, File=path.relative_to(F).as_posix(), MAT_CSV_max=diff)
    test(t, np.arange(len(t)) * T * 1e-06, 1e-10)
    if e is not None:
        assert len(e) == len(t) - 1
        r.update(ExecMean=e.mean(), ExecMin=e.min(), ExecMedian=np.median(e), ExecP999=stat(e, 0.999), MeanBudgetPct=e.mean() * 100 / T, MaxBudgetPct=e.max() * 100 / T, Margin=T - e.max(), ExecP99=stat(e, 0.99), ExecMax=e.max(), Over=int(sum(e > T)))
    j = None
    if s is not None:
        dt = np.diff(s) * 1000000.0
        j = dt - T
        r.update(Intervals=len(dt), Span_s=s[-1] - s[0], Rate_Hz=1000000.0 / dt.mean(), Min=dt.min(), Mean=dt.mean(), Max=dt.max(), Bias=j.mean(), SD=np.std(j, ddof=1), RMS=rms(j), P99=stat(abs(j), 0.99), Peak=mx(j), AbsGt5=sum(abs(j) > 5), NonIncreasing=sum(dt <= 0), Drift=j.sum(), MaxPhase=mx(np.cumsum(j)), WorstEnd_ms=t[1 + np.argmax(abs(j))] * 1000)
    if n <= 5:
        err = y - ref(n, t)
        if n <= 2:
            r.update(SignalRMS=rms(y[:-1]), Amplitude50=abs(2 * np.mean(y[:-1] * np.exp(-100j * np.pi * t[:-1]))), Offset=y[:-1].mean())
        r.update(RMSE=rms(err), MaxError=mx(err), RMSE10=rms(err[t <= 0.0100000001]), MaxAt_ms=t[np.argmax(abs(err))] * 1000, PeakValue=y.max(), PeakTime_ms=t[y.argmax()] * 1000)
    elif n <= 8:
        # Switched state order is output voltage then inductor current.
        on = (np.arange(len(t)) % 20 < 10).astype(int)
        test(on, c['PWM'])
        L = 0.02
        C = 0.00022
        R = 5 if n == 6 else 20
        maps = []
        for g in (0, 1):
            k = 1 if n == 6 else (1 - g) * (1 if n == 7 else -1)
            B = np.array([[-1 / R / C, k / C], [-k / L, 0.0]])
            b = np.array([0.0, 12 / L * (1 if n == 7 else g)])
            G = np.zeros((3, 3))
            G[:2, :2] = B
            G[:2, 2] = b
            H = np.eye(3)
            M = H.copy()
            for i in range(1, 21):
                H = H @ G * 0.0001 / i
                M += H
            maps.append(M)
        u = [np.array([0.0, 0.0, 1.0])]
        for g in on[:-1]:
            u.append(maps[g] @ u[-1])
        u = np.array(u)[:, :2]
        test(u, arr(c, 'Reference_V Reference_A'))
        for i, key in enumerate('VI'):
            w = y[800:1000, i]
            err = y[:, i] - u[:, i]
            r.update({key + 'Mean': w.mean(), key + 'Ripple': np.ptp(w), key + 'Min': w.min(), key + 'RefMean': u[800:1000, i].mean(), key + 'RMSE': rms(err), key + 'MaxErr': mx(err)})
    elif n <= 11:
        a = np.exp(-0.05)
        v = y[:, :1] if n == 9 else y[:, :3]
        i = y[:, 1:2] if n == 9 else y[:, 3:6]
        z = np.zeros_like(i)
        for k in range(len(t) - 1):
            z[k + 1] = a * z[k] + (1 - a) * v[k] / 10
        test(z, arr(c, 'Exact_A' if n == 9 else 'ExactIa_A ExactIb_A ExactIc_A'))
        g = y[:, 2:3] if n == 9 else y[:, 6:9]
        test(v, 12 * (g if n == 9 else g - g.mean(axis=1, keepdims=True)))
        r.update(IRMSE=rms(i - z), IMaxErr=mx(i - z), SumI=mx(i.sum(axis=1)), SumV=mx(v.sum(axis=1)))
        w = slice(600, 1000)
        vf = ph(v[w])
        ii = ph(i[w])
        line = v - np.roll(v, -1, axis=1)
        for k in range(i.shape[1]):
            grid.append(dict(ID=n, Capture=tag, Phase='ABC'[k], Transitions=np.count_nonzero(np.diff(g[:, k])), Vrms=rms(v[w, k]), V50=abs(vf[k]), Voffset=v[w, k].mean(), Ioffset=i[w, k].mean(), Irms=rms(i[w, k]), I50=abs(ii[k]), Lag_deg=np.angle(vf[k] / ii[k], deg=True), LineRMS=rms(line[w, k]) if n != 9 else '', Line50=abs(ph(line[w, k])) if n != 9 else ''))
        if n >= 10:
            b = np.exp(2j * np.pi / 3)
            r['NegPct'] = 100 * abs(vf @ [1, b * b, b] / (vf @ [1, b, b * b]))
        if n == 11:
            p, q = y[:, 9:11].T
            P = (v * i).sum(axis=1)
            Q = ((np.roll(v, -1, axis=1) - np.roll(v, 1, axis=1)) * i).sum(axis=1) / np.sqrt(3)
            test(p, P)
            test(q, Q)
            pq = (vf * ii.conj()).sum()
            avg = v / 10 + (z - v / 10) * (1 - a) / 0.05
            test(c['PstepRef_W'][:-1], (v * avg).sum(axis=1)[:-1])
            test(c['qStepRef_var'][:-1], ((np.roll(v, -1, axis=1) - np.roll(v, 1, axis=1)) * avg).sum(axis=1)[:-1] / np.sqrt(3))
            r.update(P=p[w].mean(), Q=q[w].mean(), Ptime=c['PstepRef_W'][w].mean(), Qtime=c['qStepRef_var'][w].mean(), P1=pq.real, Q1=pq.imag, PF=pq.real / abs(pq), Pripple=p[w].std(), Qripple=q[w].std(), Perr=rms(p - c['Pexact_W']), Qerr=rms(q - c['qexact_var']), Pabc=mx(p - P), Qabc=mx(q - Q))
    else:
        p, q, pr, qr, cmd = y[:, :5].T
        app = cmd if n == 12 else y[:, 11]
        test(app, np.r_[0, cmd[:-1]] if case in ['Delayed', 'Comp'] else cmd)
        u, v, i = [y[:, k] + 1j * y[:, k + 1] for k in (5, 7, 9)]
        test(v, 3 * np.sqrt(2) * np.exp(100j * np.pi * t))
        test(p + 1j * q, 1.5 * v * i.conj())
        test(pr, np.where(t < 0.029999, 0.5, 1.0))
        test(qr, np.where(t < 0.059999, 0, 0.3))
        a = np.exp(-0.05)
        b = np.exp(1j * np.pi / 100)
        h = (b - a) / (10 + 2j * np.pi)

        def step(i, u, v):
            return a * i + (1 - a) * u / 10 - h * v
        pred = step(i, u, v)
        res = test(pred[:-1], i[1:])
        states = np.arange(8)
        z = np.exp(2j * np.pi / 3)
        vec = 8 * ((states >> 2) + z * ((states >> 1) % 2) + z * z * (states % 2))
        test(vec[app.astype(int)], u)
        # Comp scores the step after the pending command. Other cases score the next step.
        ic, vc = (pred, v * b) if case == 'Comp' else (i, v)
        predpq = 1.5 * b * vc[:, None] * step(ic[:, None], vec, vc[:, None]).conj()
        costs = abs(predpq - (pr + 1j * qr)[:, None]) ** 2
        chosen = costs[np.arange(len(t)), cmd.astype(int)]
        test(chosen, costs.min(axis=1))
        test(chosen, c['Cost'])
        g = arr(c, 'Sa Sb Sc')
        test(g @ [4, 2, 1], app)
        rot = np.exp(2j * np.pi / 3)
        abc = np.real(v[:, None] * np.array([1, rot ** 2, rot]))
        iab = arr(c, 'Ia_A Ib_A Ic_A')
        pabc = (abc * iab).sum(axis=1)
        qabc = ((np.roll(abc, -1, axis=1) - np.roll(abc, 1, axis=1)) * iab).sum(axis=1) / np.sqrt(3)
        test(p, pabc)
        test(q, qabc)
        for col, cnt in zip(['Edges_A', 'Edges_B', 'Edges_C'], np.count_nonzero(np.diff(g[:-1], axis=0), axis=0)):
            r[col] = cnt
        r.update(Pabc=mx(p - pabc), Qabc=mx(q - qabc))
        # Within-step power means by Gauss-Legendre quadrature.
        nodes, weights = np.polynomial.legendre.leggauss(12)
        integ = 0j
        for sec, weight in zip((nodes + 1) * 5e-05, weights / 2):
            decay = np.exp(-500 * sec)
            shift = np.exp(100j * np.pi * sec)
            ii = decay * i + (1 - decay) * u / 10 - (shift - decay) * v / (10 + 2j * np.pi)
            integ += weight * 1.5 * shift * v * ii.conj()
        r['StepIntegralGap'] = test(integ[:-1], (c['Pstep_W'] + 1j * c['qStep_var'])[:-1], 1e-06)
        r.update(CostGap=mx(chosen - costs.min(axis=1)), PlantResidual=res, Changes=sum(np.diff(app) != 0), PeakI=mx(arr(c, 'Ia_A Ib_A Ic_A')))
        for lo, hi in windows:
            w = slice(lo * 10, hi * 10)
            tracks.append(dict(ID=n, Case=case, Capture=tag, Start_ms=lo, End_ms=hi, Pmin=p[w].min(), Pmax=p[w].max(), Qmin=q[w].min(), Qmax=q[w].max(), Pmean=p[w].mean(), Qmean=q[w].mean(), Prmse=rms((p - pr)[w]), Qrmse=rms((q - qr)[w]), Ptime=c['Pstep_W'][w].mean(), Qtime=c['qStep_var'][w].mean()))
    rows.append(r)
    records.append((n, tag, case, r, t, y, j, c))
keys = ['', 'Sine', '', 'Vc_V', 'Current_A', 'Vc_V'] + ['Vout_V IL_A PWM'] * 3 + ['Vab_V Load_A BridgeSign', 'VaN_V VbN_V VcN_V Ia_A Ib_A Ic_A Sa Sb Sc']
keys += [keys[-1] + ' P_W q_var', 'P_W q_var Pref_W qref_var State Ualpha_V Ubeta_V Valpha_V Vbeta_V Ialpha_A Ibeta_A']
keys += [keys[-1].replace('State', 'Command') + ' Applied']
for n, d in sorted(dirs.items()):
    for f in sorted((p for group in ('Data', 'Repeat') for p in (d / group).rglob('Samples.csv'))):
        if not (f.parent / 'Raw.mat').exists():
            continue
        pp = f.relative_to(d).as_posix()
        if 'report_' in pp.lower():
            continue
        mode = next((k for k in ['offline', 'rt', 'jitter'] if re.search('(^|/)' + k + '[/_]', pp)))
        case = next((k for k in ['Comp', 'Delayed', 'Instant'] if k in pp), '')
        tag = ('repeat-' if pp.startswith('Repeat/') else 'early-' if n == 4 and 'Batch_' not in pp else '') + mode
        if n == 5 and mode == 'jitter':
            tag += '-' + str(1 + sum((r['ID'] == '05' and 'jitter' in r['Capture'] for r in rows)))
        c = data(f)
        m = load(f.with_name('Raw.mat'))
        k = next((k for k in m if k.endswith('Data.signals.values') and 'Timestamp' not in k))
        t = c['ModelTime_s']
        y = m[k]
        diff = max(test(t, m[k.split('.')[0] + '.time']), test(y, arr(c, keys[n]).squeeze()))
        e = s = None
        if mode != 'offline':
            e = m['ExecTime.signals.values'][1:] * 1000000.0
            diff = max(diff, test(e, c['PreviousExecution_us'][1:]))
        if mode == 'jitter':
            s = m['TimestampData.signals.values']
            diff = max(diff, test(s, c['Timestamp_s']), test(np.diff(s) * 1000000.0, c['Interval_us'][1:]))
        add(n, tag, f, t, y, e, s, c, case, diff)
    for f in sorted((d / 'Data').rglob('RC_Samples.csv')):
        c = data(f)
        add(n, 'early-offline', f, c['Time_s'], c['Simulink_V'])
    for f in sorted((p for group in ('Data', 'Early') for p in (d / group).rglob('*RawData*.mat'))):
        m = load(f)
        k = 'RCData' if n == 3 else 'SineData'
        t = m[k + '.time']
        y = m[k + '.signals.values']
        add(n, ('early-' if n != 2 else '') + ('jitter' if 'Jitter' in f.name else 'rt'), f, t, y, m['ExecTime.signals.values'][1:] * 1000000.0, m.get('TimestampData.signals.values'))
    for f in sorted(d.glob('Retest/*.csv')):
        c = data(f)
        tag = 'offline' if 'Offline' in f.name else 'jitter' if 'Jitter' in f.name else 'rt'
        add(n, 'retest-' + tag, f, c['t'], c['y'], c['exu'][1:] if tag != 'offline' else None, c['Stamp_s'] if tag == 'jitter' else None)
for f in sorted(E.glob('Test_*/Study/*.csv')):
    c = data(f)
    n = int(f.parents[1].name[5:7])
    T = int(f.stem.split('_')[1][:-2])
    t = c['time_s']
    y = c['simulink']
    z = ref(n, t)
    test(z, c['exact'])
    r = dict(ID=n, Step_us=T, N=len(t), RMSE=rms(y - z), MaxError=mx(y - z), MaxAt_ms=t[np.argmax(abs(y - z))] * 1000, CandidateDiff=mx(c['candidate'] - y), Peak=y.max(), PeakTime_ms=t[y.argmax()] * 1000, File=f.relative_to(F).as_posix())
    ss.append(r)
    studies[n, T] = (r, c)
for n, tag, case, r, t, y, j, c in records:
    if c is not None and (not tag.startswith('early')):
        yo = next((x[5] for x in records if x[:3] == (n, 'offline', case)))
        for k, key in enumerate(keys[n].split()):
            r['OfflineDiff_' + key] = mx(y - yo if y.ndim == 1 and len(y) == len(yo) else y[:len(yo)] - yo if y.ndim == 1 else y[:, k] - yo[:, k])
clock = dirs[2] / 'Clock'
for a in [dirs[2] / 'Data/Check50_Sweep_20261216_190157_fd2a7b/Measurements.csv', dirs[2] / 'ClockCheck/Baseline.csv']:
    assert np.array_equal(data(a), data(clock / 'Earlier_24_trials.csv'))
sine = next((x for x in records if x[:2] == (2, 'jitter')))
test(sine[6] + 50, data(clock / 'Sine_2000_intervals.csv')['Interval_us'])
timers = []
for fi in ['Earlier_24_trials.csv', 'Timer_21_trials.csv']:
    for x in data(clock / fi):
        obs = x['Elapsed_s'] * 1000000.0 / x['Ticks']
        test(obs, x['Observed_us'], 1e-05)
        timers.append(dict(Source=fi, Pass=x['Pass'], Request=x['Requested_us'], Readback=x['Readback_us'], Observed=obs))
for x in data(dirs[2] / 'Data/Check50_Timer_20261216_185501_51e901/TimerCheck.csv'):
    obs = x['Elapsed_s'] * 1000000.0 / x['Ticks']
    test(obs, x['Observed_us'], 1e-05)
    timers.append(dict(Source='TimerCheck.csv', Pass=1, Request=x['Requested_us'], Readback=x['Readback_us'], Observed=obs))
runs = data(E / 'timing/runs.csv')
seconds = data(E / 'timing/seconds.csv')
long = []
for r in runs:
    u = seconds[seconds['Run'] == r['Run']]
    w = u['Steps']
    s = u['Span_s'].sum()
    rec = dict(Steps=w.sum(), Span_s=s, MeanPeriod_us=s * 1000000.0 / w.sum(), Rate_Hz=w.sum() / s, RMS_us=np.sqrt(np.average(u['RMS_us'] ** 2, weights=w)), MeanCompute_us=np.average(u['MeanCompute_us'], weights=w))
    for k in ['OverBudget', 'AbsGt5', 'GapsGe2T']:
        rec[k] = u[k].sum()
    for k in ['MaxAbs_us', 'MaxCompute_us']:
        rec[k] = u[k].max()
    for k, x in rec.items():
        test(x, r[k], 1e-06)
    long.append(dict(Run=r['Run'], **rec))
assert len(rows) == 61 and len(ss) == 8 and (len(timers) == 48)
assert sum((r['MAT_CSV_max'] is not None for r in rows)) == 51
assert len(runs) == 3 and len(seconds) == 180 and all((sum(seconds['Run'] == i) == 60 for i in [1, 2, 3]))
assert all((r.get('NonIncreasing', 0) == 0 for r in rows))
assert all((x['Steps'] == 600000 for x in long))
assert sum((x['GapsGe2T'] for x in long)) == 221 and sum((x['OverBudget'] for x in long)) == 4
assert 99.98 < sine[3]['Mean'] < 99.99
if __name__ == '__main__':
    for name, group in [('Captures', rows), ('Tracking', tracks), ('Phasors', grid), ('Offline_Study', ss), ('Long_Run_Check', long), ('Timer_Check', timers)]:
        write(name, group)
    print(len(rows), 'captures,', len(ss), 'offline comparisons,', len(timers), 'timer trials,', len(long), 'long records.')
