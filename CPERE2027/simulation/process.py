"""Turn the .mat files of run_tests.m into the plot data (csv) and print every number quoted in the paper.
usage: python process.py <folder with r_smpc_*.mat> <folder with r_spi_*.mat> <csv output folder>"""
import sys, pathlib, json, numpy as np
from scipy.io import loadmat
M, P, out = map(pathlib.Path, sys.argv[1:4]); out.mkdir(parents=True, exist_ok=True)
TS = 2e-6; A = np.exp(2j*np.pi/3)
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
    return dict(Ik=h[1, k], pfa=p.mean()/np.sqrt((v[sl(a, b)]**2).mean(0)*(i[sl(a, b)]**2).mean(0)).sum(), thd=thd(1000).max(), low=thd(50).max(), I1=h[1].max(), I1min=h[1].min(),
                neg=100*abs(Y@[1, A**2, A])/abs(Y@[1, A, A**2]), P=p.mean(), P100=pw[2*c], Q=q.mean(), pf=p.mean()/s,
                dVdc=np.ptp(d[sl(a, b)])/2, phi=phi.round(1).tolist(), harm=(100*h[:32, k]/h[1, k]))
def csv(name, cols, *x): np.savetxt(out/f'{name}.csv', np.column_stack(x), fmt='%.5g', delimiter=',', header=','.join(cols), comments='')
def wave(name, x, a, b, dec): s = slice(round(a/TS), round(b/TS)+1, dec); t = np.arange(x[s].shape[0])*TS*dec*1e3; csv(name, 'tabc', t, x[s])
R = {}
for us in (1000, 500):
    for L, t in ((20, 'bal'), (20, 'mild'), (20, 'severe'), (30, 'bal'), (10, 'bal')):
        for c in 'pm':
            z = load(c, L, t, us)
            if z is None: continue
            r = R[us, L, t, c] = metrics(*z, .3, .5)
            print(f"{us/1000:g} us  L={L} {t} {'PI  ' if c=='p' else 'M2PC'} THD {r['thd']:.2f}  2-50 {r['low']:.2f}  I1 {r['I1min']:.3f}-{r['I1']:.3f}  neg {r['neg']:.2f}%  pf {r['pfa']:.4f} (effective {r['pf']:.4f})  I1(worst phase) {r['Ik']:.2f}  Q {r['Q']:.1f}  P100 {r['P100']:.0f} W  dVdc {r['dVdc']:.2f}  h5 {r['harm'][5]:.2f} h7 {r['harm'][7]:.2f} h11 {r['harm'][11]:.2f} h13 {r['harm'][13]:.2f} h3 {r['harm'][3]:.2f}")
            if us == 1000: wave(f'{t}{L}_{c}', z[1], .46, .50, 5); wave(f'{t}_v', z[0], .46, .50, 50)
odd = [1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23, 25]
if (1000, 20, 'mild', 'm') in R and (1000, 20, 'mild', 'p') in R:
    csv('spec', ['n', 'p30', 'm30'], range(len(odd)), *[[R[1000, 20, 'mild', c]['harm'][o] for o in odd] for c in 'pm'])
z = load('m', 20, 'start')                  # empty capacitor at t = 0
if z:
    f = mean100(z[2][:, None])[:, 0]; s = slice(50, round(.4/TS)+51, 200); csv('start', ['t', 'v'], np.arange(len(f[s]))*TS*200e3, f[s]); f0 = f[100:-100]
    print('start: within 1 %% after %.0f ms, max %.1f V, 537 V after %.1f ms, peak current %.1f A' % (1e3*TS*(np.nonzero(abs(f0-600) > 6)[0][-1]+100), f0.max(), 1e3*TS*np.argmax(z[2] > 537), abs(z[1]).max()))
LS = {n: {c: load(c, 20, t) for c in 'pm'} for n, t in ((400, 'bal'), (200, 'l200'))}      # load steps from 300 ohm at 0.5 s
if all(all(b.values()) for b in LS.values()):
    s = slice(round(.45/TS), round(.80/TS)+1, 125); cols = []
    for n, b in LS.items():
        f = {c: mean100(b[c][2][:, None])[:, 0] for c in b}; cols += [f['p'][s], f['m'][s]]
        for c in 'pm':
            w = f[c][sl(.5, 1.09)]-600; o = lambda tol: 1e3*TS*np.nonzero(abs(w) > tol)[0][-1]; r = metrics(*b[c], .9, 1.1); k = abs(w).argmax()
            print('load step to %d ohm' % n, c, 'largest deviation %+.2f V (%.2f %% of 600 V) at %.0f ms, within 1 V after %.0f ms, never outside 2 %%: %s, std before the step %.3f V; steady state: THD %.2f (2-50 %.2f), I1 %.2f A, THD of the 300-ohm current %.2f, P %.0f W, largest phase current after the step %.2f A' % (w[k], abs(w[k])/6, 1e3*TS*k, o(1), bool(abs(w).max() < 12), f[c][sl(.4, .49)].std(), r['thd'], r['low'], r['I1'], r['thd']*r['I1']/R[1000, 20, 'bal', c]['I1'], r['P'], abs(b[c][1][sl(.5, .7)]).max()))
    csv('load', ['t', 'pi', 'm', 'pi2', 'm2'], -50+np.arange(len(cols[0]))*TS*125e3, *cols)
p = {c: load(c, 20, 'pstep') for c in 'pm'}
if all(p.values()):                         # 0 to 1220 W at 0.410 s and back at 0.425 s, 100-us moving average as in the other power values
    n0, k, f = round(.005/TS), round(.41/TS), round(.425/TS); cols = []
    for c in 'pm':
        v, i, d = p[c]; w = mean100((v*i).sum(1)[:, None])[:, 0]; cols.append(w[k-n0:k+round(.028/TS)]); m = lambda a: w[a+5000:a+7450].mean()
        print('power step', c, 'rise: 90%% of 1220 W after %.2f ms, mean error 10 to 15 ms later %.1f W; fall: 90%% after %.2f ms, mean error 10 to 15 ms later %.1f W; Vdc %.1f..%.1f' % (1e3*TS*np.argmax(w[k:] >= 1098), abs(1220-m(k)), 1e3*TS*np.argmax(w[f:] <= 122), abs(m(f)), d[k-n0:k+14000].min(), d[k-n0:k+14000].max()))
    q = slice(0, None, 10); t = (np.arange(len(cols[0]))[q]-n0)*TS*1e3; csv('step', ['t', 'pp', 'pm', 'ref'], t, *[x[q] for x in cols], np.where((t >= 0) & (t < 15), 1220, 0))
if (1000, 30, 'bal', 'm') in R:             # labels in the figures
    g = lambda L, t, c: R[1000, L, t, c]
    lab = [('THDbm', g(20, 'bal', 'm')['thd']), ('IAp', g(20, 'mild', 'p')['Ik']), ('IAm', g(20, 'mild', 'm')['Ik'])]
    lab += [('THD'+n+c, g(L, t, c)['thd']) for n, L, t in (('u', 20, 'mild'), ('s', 20, 'severe'), ('l', 30, 'bal'), ('k', 10, 'bal')) for c in 'pm' if (1000, L, t, c) in R]
    (out.parent/'values.tex').write_text(''.join('\\newcommand{\\%s}{%.2f}' % x for x in lab)+'\n')
