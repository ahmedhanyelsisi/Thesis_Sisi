"""Runs every case of the paper for PI-VOC and the proposed controller, writes the figure data and prints all quoted numbers.
Use: python run_all.py [table] [sweep] [steady] [start] [load] [step] [extra]   (no name: everything)"""
import sys
from afe import *
OUT = os.path.join(HERE, '..', 'pictures', 'source', 'data'); os.makedirs(OUT, exist_ok=True)
# PI-VOC with a 100 Hz current loop, dead-beat M2PC-PQ; xi0 starts the voltage loop at its steady state
C = {'pi': {**CTRL['PI100'], 'xi0': 1203}, 'db': {**CTRL['DB'], 'xi0': 1273}}
def csv(name, head, cols): np.savetxt(os.path.join(OUT, name + '.csv'), np.column_stack(cols), fmt='%.5g', delimiter=',', header=head, comments='')
def avg(y, n=100): m = len(y) // n * n; return y[:m].reshape(-1, n).mean(1)      # mean over one switching period
def want(n): return len(sys.argv) == 1 or n in sys.argv
def pq(x, dv=0):
    e = ab(grid(len(x), dv)); i = x[:, :2]; return 1.5 * (e * i).sum(1), 1.5 * (e[:, 1] * i[:, 0] - e[:, 0] * i[:, 1])
def pf(x, dv, n=200000):
    I, e = abc(x[-n:, :2]), grid(n, dv); return (e * I).sum(1).mean() / (np.sqrt((e**2).mean(0)) * np.sqrt((I**2).mean(0))).sum()
def last(v, band): o = np.nonzero(abs(v - 600) > band)[0]; return (o.max() + 1) * 1e-6 if len(o) else 0

if want('table'):       # steady state, Table II and spectrum
    for dv in (0, 30, 76):
        for n, c in C.items():
            x, _, _ = sim(dv=dv, **c); m = metrics(x, dv); h = m['H'].max(1)
            print(f"dV {dv:2d} {n}: THD {m['thd']:.2f} THD50 {m['thd50']:.2f} h5 {h[5]:.2f} h7 {h[7]:.2f} neg. seq. {m['unb']:.2f} % PF {pf(x, dv):.4f} P {m['P']:.0f} W, 100 Hz {m['P2']:.0f} W")
            if dv == 30: C[n]['h'] = h[2:51]
    H = np.array([5, 7, 11, 13, 17, 19, 23, 25, 29, 31]); csv('specbar', 'n,h,pi,db', [np.arange(len(H)), H] + [C[n].pop('h')[H - 2] for n in C])

if want('sweep'):       # THD over unbalance, dead time and inductance error
    S = dict(dv=[0, 10, 20, 30, 40, 50, 60, 70, 80, 85, 90], td=[0, .5, 1, 1.5, 2, 2.5, 3], kl=[.5, .6, .7, .8, .9, 1, 1.1, 1.2, 1.3, 1.4, 1.5])
    q = many({f'{s} {v} {n}': {'dv': 30, **C[n], s: v} for s in S for v in S[s] for n in C})
    for s in S:
        d = {n: [q[f'{s} {v} {n}']['thd'] for v in S[s]] for n in C}; csv('sw_' + s, 'x,pi,db', [S[s], d['pi'], d['db']])
        print(s, S[s], *(f'{n}: ' + ' '.join('%.2f' % v for v in d[n]) for n in C), sep='\n  ')

if want('steady'):      # two grid cycles of voltages and currents
    for dv in (0, 30, 76):
        for n, c in C.items():
            x, l, _ = sim(log=True, dv=dv, **c); a, b = 540000, 580000; e, I = grid(len(x), dv), abc(x[:, :2]); P, Q = pq(x, dv); t = np.arange(40000) * 1e-3
            csv(f'e{dv}', 't,a,b,c', [t[::200], *e[a:b:200].T]); csv(f'i{dv}_{n}', 't,a,b,c', [t[::10], *I[a:b:10].T])
            print(f'dV {dv} {n}: Vdc {x[a:b, 2].min():.2f} to {x[a:b, 2].max():.2f} V, P* - P = {l[a // 100:b // 100, 1].mean() - P[a:b].mean():.0f} W')

if want('start'):       # start from the DC link charged by the diodes to the peak line voltage, power reference limited to 2.4 kW
    x, _, _ = sim(T=.6, v0=537, pmax=2440, **{**C['db'], 'xi0': 0}); v = x[:, 2]; csv('start', 't,v', [np.arange(600), avg(v, 1000)])
    print('start db: max %.1f V, within 1 %% after %.0f ms' % (v.max(), 1e3 * last(v, 6)))

if want('load'):        # load disturbance of the earlier paper, 300 to 450 ohm at 0.1 s
    r = {}
    for n, c in C.items():
        x, _, _ = sim(T=1.8, tl=.8, rl2=450, **c); v = x[800000:, 2]; m = metrics(x); r[n] = avg(x[700000:1400000, 2], 1000); v0 = x[780000:800000, 2].mean()
        print(f"load {n}: before {v0:.2f} V, overshoot {v.max() - 600:.2f} V, back within 1 V after {last(v, 1):.3f} s, THD at 450 ohm {m['thd']:.2f} %, of the rated current {m['thd'] * m['I1'].mean() / 2.6:.2f} %")
    csv('load', 't,pi,db', [np.arange(700) * 1e-3, r['pi'], r['db']])

if want('step'):        # power reference +600 W at 1 ms and back at 9 ms, voltage loop held; settling measured with 20 ms per step
    r = {}
    for n, c in C.items():
        x, _, _ = sim(T=.42, hold=.398, tp=.4, tp2=.408, **c); r[n] = avg(pq(x)[0])[3990:4150] / 1e3
        x, _, _ = sim(T=.44, hold=.398, tp=.4, tp2=.42, **c); y = avg(pq(x)[0])[3980:4400]; s = y[:18].mean()
        t = [(np.nonzero(abs(e) > 30)[0].max() + 1) * .1 for e in (y[20:220] - s - 600, y[220:] - s)]; print(f'step {n}: within 5 % after {t[0]:.1f} ms up, {t[1]:.1f} ms down')
    csv('step', 't,pi,db', [np.arange(160) * .1, r['pi'], r['db']])

if want('extra'):       # 50 mA rms of current noise, limit of the inductance error
    J = {f'{n} noise': dict(dv=30, ni=.05, **C[n]) for n in C} | {f'db L^ = {k} L': dict(dv=30, kl=k, **C['db']) for k in (1.95, 2.05)}
    for k, m in many(J).items(): print(f"{k}: THD {m['thd']:.2f}")
