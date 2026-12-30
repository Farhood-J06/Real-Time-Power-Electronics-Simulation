"""Check principal decimal result tables in the 13 original PDF files."""
from recompute import *
from pypdf import PdfReader
from decimal import Decimal
checks = []

def rec(n, mode, case=''):
    return next((q for q in records if q[:3] == (n, mode, case)))
for n in range(1, 14):
    pdf = next((E / 'docs/reports').glob(f'test-{n:02}*'))
    tokens = re.findall('[+-]?[0-9]+\\.[0-9]+(?:e-[0-9]+)?', ' '.join((p.extract_text() for p in PdfReader(pdf).pages)))

    def check(token, key, value):
        gap = abs(float(token) - value)
        tol = 0.50001 * float(Decimal(10) ** Decimal(token).as_tuple().exponent)
        state = 'Within printed precision' if gap <= tol else 'Floating-point scale' if gap < 1e-14 else 'Review'
        checks.append(dict(ID=f'{n:02}', Source=pdf.name, Metric=key, Printed=token, Recomputed=value, AbsDifference=gap, Disposition=state))

    def batch(tt, vals):
        assert len(tt) == len(vals), (n, len(tt), len(vals))
        for tok, (k, v) in zip(tt, vals):
            check(tok, k, v)
    if n == 13:
        vals = []
        for l, h in [(10, 30), (30, 35), (40, 60), (60, 65), (80, 100), (0, 100)]:
            for case in ['Instant', 'Delayed', 'Comp', 'Reduction_pct']:
                for key in ['Prmse', 'Qrmse']:

                    def val(c):
                        return next((r[key] for r in tracks if r['ID'] == 13 and r['Case'] == c and (r['Start_ms'] == l) and (r['End_ms'] == h) and (r['Capture'] == 'offline')))
                    vals.append((f'{case} {l}-{h} ms {key}', 100 * (1 - val('Comp') / val('Delayed')) if case == 'Reduction_pct' else val(case)))
        batch(tokens[:48], vals)
        batch(tokens[-15:], [(k + ' ' + key, rec(n, m, k)[3][key]) for k in ['Instant', 'Delayed', 'Comp'] for m, key in [('rt', 'ExecMean'), ('rt', 'ExecMax'), ('jitter', 'RMS'), ('jitter', 'P99'), ('jitter', 'Peak')]])
        continue
    rt = rec(n, 'rt')[3]
    st = rec(n, 'jitter-1' if n == 5 else 'jitter')[3]
    if n == 2:
        u = load(F / rt['File'])['ExecTime.signals.values'][1:] * 1000000.0

        def times(q):
            return [(q['Capture'] + ' ' + k, v) for k, v in zip(['mean', 'peak', 'mean_pct', 'peak_pct', 'margin'], [q['ExecMean'], q['ExecMax'], 2 * q['ExecMean'], 2 * q['ExecMax'], 50 - q['ExecMax']])]
        batch(tokens[:8] + tokens[9:22], times(rt) + [('min', min(u)), ('median', np.median(u)), ('P99', stat(u, 0.99)), ('P999', stat(u, 0.999)), ('RMSE', rt['RMSE']), ('max error', rt['MaxError'])] + times(st) + [('Mean', st['Mean']), ('kHz', st['Rate_Hz'] / 1000), ('Bias', st['Bias']), ('SD', st['SD']), ('span', st['Span_s'])])
        vals = []
        for req in [200, 150, 125, 110, 100, 90, 75, 50]:
            z = [q['Observed'] for q in timers if q['Request'] == req and q['Source'] == 'Earlier_24_trials.csv']
            v = np.median(z)
            vals.extend([(str(req) + ' ' + l, p) for l, p in zip(['1', '2', '3', 'median', 'kHz', 'error_pct'], z + [v, 1000 / v, 100 * (v / req - 1)])])
        batch(tokens[22:], vals)
        continue
    if n == 5:
        z = [rec(n, 'jitter-' + str(i))[3] for i in range(1, 5)]
        batch(tokens[:-2], [('RMSE10_uV', q['RMSE10'] * 1000000.0) for q in [rec(5, 'offline')[3], rt, st]] + [('Max_mV', q['MaxError'] * 1000) for q in [rec(5, 'offline')[3], rt, st]] + [('RT mean', rt['ExecMean']), ('pooled mean', np.mean([q['ExecMean'] for q in z])), ('RT max', rt['ExecMax']), ('pooled max', max((q['ExecMax'] for q in z)))] + [(q['Capture'] + ' ' + k, q[k]) for k in ['Mean', 'Min', 'Max', 'RMS', 'P99', 'Peak'] for q in z])
        continue
    modes = ['offline', 'rt', 'jitter']
    recs = [rec(n, m) for m in modes]
    if n <= 4:
        vals = []
        for x in recs:
            _, m, _, r, t, y, j, c = x
            if n == 1:
                vals.extend([(m + ' ' + k, v) for k, v in zip(['rms', 'amplitude', 'mean', 'RMSE', 'MaxError'], [rms(y[:-1]), abs(2 * np.mean(y[:-1] * np.exp(-100j * np.pi * t[:-1]))), y[:-1].mean(), rms(c['Error']), r['MaxError']])])
            else:
                vals.extend([(m + ' ' + k, v) for k, v in zip(['1ms', '10ms', '100ms', 'RMSE10', 'RMSE', 'MaxError'], [y[10], y[100], y[1000], r['RMSE10'], r['RMSE'], r['MaxError']])])
        batch(tokens[:len(vals)], vals)
        vals = [(q['Capture'] + ' ' + k, q[k]) for q in [rt, st] for k in ['ExecMean', 'ExecP99', 'ExecMax']] + [(k, st[k]) for k in ['Min', 'Mean', 'Max', 'RMS', 'P99', 'Peak']]
        batch(tokens[-12:], vals)
        continue
    vals = [(q['Capture'] + ' ' + k, q[k]) for k in ['ExecMean', 'ExecP99', 'ExecMax'] for q in [rt, st]]
    if n <= 9:
        vals.extend([(q['Capture'] + ' compute %', q['ExecMean']) for q in [rt, st]] + [(q['Capture'] + ' margin', 100 - q['ExecMax']) for q in [rt, st]])
    vals.extend([(k, st[k]) for k in ['Mean', 'Min', 'Max', 'RMS', 'P99', 'Peak']])
    batch(tokens[-len(vals):], vals)
    head = tokens[:-len(vals)]
    if n <= 8:
        batch(head, [(x[1] + ' ' + k, x[3][k] * scale) for k, scale in zip(['VMean', 'IMean', 'VRipple', 'IRipple', 'VRMSE', 'IRMSE'], [1, 1, 1000 if n == 6 else 1, 1000, 1000000.0, 1000000000.0]) for x in recs])
    if n == 9:
        batch(head[1:], [(x[1] + ' ' + k, next((z[k] for z in grid if z['ID'] == 9 and z['Capture'] == x[1])) if k in ['Vrms', 'V50', 'Irms', 'I50', 'Lag_deg'] else x[3][k] * 1000000000.0) for k in ['Vrms', 'V50', 'Irms', 'I50', 'Lag_deg', 'IRMSE', 'IMaxErr'] for x in recs])
    if n == 10:
        batch(head[1:], [(z['Phase'] + ' ' + key, z[key] * (1000 if 'offset' in key else 1)) for key in ['Vrms', 'V50', 'LineRMS', 'Line50', 'Irms', 'I50', 'Voffset', 'Ioffset', 'Lag_deg'] for z in grid if z['ID'] == 10 and z['Capture'] == 'offline'])
    if n == 11:
        batch(head[1:], [(x[1] + ' ' + k, x[3][k] * (1000000000.0 if k.endswith('err') else 1)) for k in ['P', 'Q', 'Ptime', 'Qtime', 'P1', 'Q1', 'PF', 'Perr', 'Qerr'] for x in recs])
    if n == 12:
        batch(head, [(str(l) + 'ms ' + k, np.mean(recs[0][5][l * 10:h * 10, 2 if k == 'Pref' else 3]) if k.endswith('ref') else next((q[k] for q in tracks if q['ID'] == 12 and q['Capture'] == 'offline' and (q['Start_ms'] == l) and (q['End_ms'] == h)))) for k in ['Pref', 'Qref', 'Pmean', 'Qmean', 'Prmse', 'Qrmse', 'Ptime', 'Qtime'] for l, h in windows[:3]])
write('Original_Table_Check', checks)
print(len(checks), sum((q['Disposition'] == 'Floating-point scale' for q in checks)), [(q['ID'], q['Metric'], q['Printed'], q['Recomputed']) for q in checks if q['Disposition'] == 'Review'][:12])
assert len(checks) == 506 and (not any((q['Disposition'] == 'Review' for q in checks)))
