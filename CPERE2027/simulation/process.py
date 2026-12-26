"""Turn the .mat files of run_tests.m into the plot data (csv) and print every number quoted in the paper.
usage: python process.py <folder with r_smpc_*.mat> <folder with r_spi_*.mat> <csv output folder>"""
import sys, pathlib, json, numpy as np
from scipy.io import loadmat
M, P, out = map(pathlib.Path, sys.argv[1:4]); out.mkdir(parents=True, exist_ok=True)
TS = 2e-6; A = np.exp(2j*np.pi/3); I_RATED = 2.62
def load(c, L, test, us=1000):
    f = (M if c == 'm' else P) / f"r_{'smpc' if c == 'm' else 'spi'}_L{L}_{test}_{us}.mat"
    if not f.exists(): return None
    d = loadmat(f); return d['v'].astype(float), d['i'].astype(float), d['d'].astype(float).ravel()
sl = lambda a, b: slice(round(a/TS), round(b/TS))
def mean100(x, n=50):                       # 100 us moving average removes the switching ripple
    k = np.ones(n)/n; return np.apply_along_axis(lambda q: np.convolve(q, k, 'same'), 0, x)
def metrics(v, i, d, a, b):
    X = np.fft.rfft(i[sl(a, b)], axis=0)*2/round((b-a)/TS); c = round((b-a)*50); h = np.abs(X[::c])   # c bins per harmonic order
    thd = lambda m: 100*np.sqrt((h[2:m+1]**2).sum(0))/h[1]
    k = int(np.argmax(thd(1000))); Y = X[c]; p = (v*i)[sl(a, b)].sum(1); pw = np.abs(np.fft.rfft(p))*2/len(p)
    V = np.fft.rfft(v[sl(a, b)], axis=0)[c]; phi = np.degrees(np.angle(Y/V))
    q = ((v[:, [1, 2, 0]]-v[:, [2, 0, 1]])*i)[sl(a, b)].sum(1)/np.sqrt(3)
    s = np.sqrt((v[sl(a, b)]**2).mean(0).sum()*(i[sl(a, b)]**2).mean(0).sum())
    return dict(thd=thd(1000).max(), low=thd(50).max(), I1=h[1].max(), I1min=h[1].min(), tdd=100*np.sqrt((h[2:51, :]**2).sum(0)).max()/I_RATED,
                tddall=100*np.sqrt((h[2:1001, :]**2).sum(0)).max()/I_RATED, neg=100*abs(Y@[1, A**2, A])/abs(Y@[1, A, A**2]), P=p.mean(), P100=pw[2*c], Q=q.mean(), pf=p.mean()/s,
                dVdc=np.ptp(d[sl(a, b)])/2, phi=phi.round(1).tolist(), harm=(100*h[:32, k]/h[1, k]))
def csv(name, cols, *x): np.savetxt(out/f'{name}.csv', np.column_stack(x), fmt='%.5g', delimiter=',', header=','.join(cols), comments='')
def wave(name, x, a, b, dec): s = slice(round(a/TS), round(b/TS)+1, dec); t = np.arange(x[s].shape[0])*TS*dec*1e3; csv(name, 'tabc', t, x[s])
R = {}
for us in (1000, 500):
    for L, t in ((20, 'bal'), (20, 'u30'), (20, 'u76'), (30, 'bal')):
        for c in 'pm':
            z = load(c, L, t, us)
            if z is None: continue
            r = R[us, L, t, c] = metrics(*z, .3, .5)
            print(f"{us/1000:g} us  L={L} {t} {'PI  ' if c=='p' else 'M2PC'} THD {r['thd']:.2f}  2-50 {r['low']:.2f}  I1 {r['I1min']:.3f}-{r['I1']:.3f}  neg {r['neg']:.2f}%  pf {r['pf']:.4f}  Q {r['Q']:.1f}  P100 {r['P100']:.0f} W  dVdc {r['dVdc']:.2f}  h5 {r['harm'][5]:.2f} h7 {r['harm'][7]:.2f} h11 {r['harm'][11]:.2f} h13 {r['harm'][13]:.2f} h3 {r['harm'][3]:.2f}")
            if us == 1000: wave(f'{t}{L}_{c}', z[1], .46, .50, 5); wave(f'{t}_v', z[0], .46, .50, 50)
odd = [3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23, 25]
if (1000, 20, 'u30', 'm') in R and (1000, 20, 'u30', 'p') in R:
    csv('spec', ['n', 'p30', 'm30'], range(len(odd)), *[[R[1000, 20, 'u30', c]['harm'][o] for o in odd] for c in 'pm'])
b = {c: load(c, 20, 'bal') for c in 'pm'}
if all(b.values()):
    f = {c: mean100(b[c][2][:, None])[:, 0] for c in b}
    s = slice(50, round(.4/TS)+51, 200); csv('start', ['t', 'v'], np.arange(len(f['m'][s]))*TS*200e3, f['m'][s])
    f0 = f['m'][100:round(.45/TS)]; print('start: within 1 %% after %.0f ms, max %.1f V, peak current %.2f A' % (1e3*TS*(np.nonzero(abs(f0-600) > 6)[0][-1]+100), f0.max(), abs(b['m'][1][:round(.3/TS)]).max()))
    s = slice(round(.45/TS), round(.80/TS), 125); t = -50+np.arange(len(f['m'][s]))*TS*125e3; csv('load', ['t', 'pi', 'm'], t, f['p'][s], f['m'][s])
    for c in 'pm':
        w = f[c][sl(.5, 1.09)]; o = lambda tol: 1e3*TS*np.nonzero(abs(w-600) > tol)[0][-1]
        r = metrics(*b[c], .9, 1.1); print('load step', c, 'rise %.2f V at %.0f ms, within 1 V after %.0f ms, within 0.5 V %.0f ms; 450 ohm THD %.2f (2-50 %.2f), of rated current %.2f (2-50 %.2f)' % (w.max()-600, 1e3*TS*w.argmax(), o(1), o(.5), r['thd'], r['low'], r['tddall'], r['tdd']))
p = {c: load(c, 20, 'pstep') for c in 'pm'}
if all(p.values()):
    cols = []
    for c in 'pm':
        v, i, _ = p[c]; pw = mean100((v*i).sum(1)[:, None])[:, 0]; q = mean100((((v[:, [1, 2, 0]]-v[:, [2, 0, 1]])*i).sum(1)/np.sqrt(3))[:, None])[:, 0]
        s = slice(round(.333/TS), round(.3585/TS), 5); cols += [pw[s], q[s]]
        for t0, t1, e in ((.335, .35, 1), (.35, .359, -1)):
            p0 = pw[sl(t0-.004, t0)].mean(); w = pw[sl(t0, t1)]; g = (w-p0)*e/600; at = lambda y: 1e3*TS*np.nonzero(g >= y)[0][0]
            print('power step', c, 'up  ' if e > 0 else 'down', 'from %.0f W: 10%% %.2f ms, 90%% %.2f ms, 95%% %.2f ms; max %.0f %%; |Q| max %.0f var; mean of last 5 ms %.0f W' % (p0, at(.1), at(.9), at(.95), 100*g.max(), abs(q[sl(t0, t1)]).max(), w[-2500:].mean()))
    t = -2+np.arange(len(cols[0]))*TS*5e3; csv('step', ['t', 'pp', 'qp', 'pm', 'qm', 'ref'], t, *cols, 1221+600*((t >= 0) & (t < 15)))
