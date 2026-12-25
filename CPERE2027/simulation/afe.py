"""Runs afe.exe and evaluates the grid currents independently of the controllers.
Build it first, in this folder:  gcc -O2 -o afe afe.c -lm"""
import numpy as np, subprocess, os, tempfile
from concurrent.futures import ThreadPoolExecutor
HERE = os.path.dirname(os.path.abspath(__file__)); F1 = 50; E = 310.27
CTRL = {'PI100': dict(ctrl=1, fc=100), 'PI500': dict(ctrl=1, fc=500), 'FCS': dict(ctrl=2),
        'RATIO': dict(ctrl=3), 'DB': dict(ctrl=0)}

def sim(log=False, **k):
    """returns i_alpha, i_beta, v_dc at 1 us (and the control log), average switching frequency"""
    d = tempfile.mkdtemp(); o, l = os.path.join(d, 'o'), os.path.join(d, 'l')
    a = [os.path.join(HERE, 'afe.exe'), 'out=' + o] + (['log=' + l] if log else []) + [f'{p}={q}' for p, q in k.items()]
    f = float(subprocess.run(a, check=True, capture_output=True, text=True).stdout)
    x = np.fromfile(o).reshape(-1, 3); c = np.fromfile(l).reshape(-1, 12) if log else None
    for q in (o, l):
        if os.path.exists(q): os.remove(q)
    os.rmdir(d); return x, c, f

def grid(n, dv=0, fg=50, t0=0, tsag=-1):
    t = t0 + np.arange(n) * 1e-6; w = 2 * np.pi * fg; d = np.where(t < tsag, 0, dv)
    return np.c_[E * np.sin(w * t), (E - d) * np.sin(w * t - 2 * np.pi / 3), (E + d) * np.sin(w * t + 2 * np.pi / 3)]

def abc(i): return np.c_[i[:, 0], -i[:, 0] / 2 + 3**.5 / 2 * i[:, 1], -i[:, 0] / 2 - 3**.5 / 2 * i[:, 1]]
def ab(v): return np.c_[(2 * v[:, 0] - v[:, 1] - v[:, 2]) / 3, (v[:, 1] - v[:, 2]) / 3**.5]

def metrics(x, dv=0, cyc=10):
    """last cyc grid periods; THD to 50 kHz and to order 50, worst phase, in % of the fundamental"""
    n = cyc * 20000; i = x[-n:, :2]; I = abc(i); e = ab(grid(n, dv))          # window starts at a multiple of 20 ms
    H = np.abs(np.fft.rfft(I, axis=0)) / n * 2; h1 = H[cyc]
    b = np.arange(len(H)); hi = (b <= 50000 * n * 1e-6) & (b != cyc) & (b > 0)
    f = np.fft.fft(i[:, 0] + 1j * i[:, 1]) / n; P = 1.5 * (e * i).sum(1); Q = 1.5 * (e[:, 1] * i[:, 0] - e[:, 0] * i[:, 1])
    t = np.arange(n) * 1e-6; a2 = lambda y: 2 * abs(np.mean(y * np.exp(-2j * np.pi * 100 * t)))
    return dict(thd=(100 * np.sqrt((H[hi]**2).sum(0)) / h1).max(), thd50=(100 * np.sqrt((H[2*cyc:50*cyc+1:cyc]**2).sum(0)) / h1).max(),
                unb=100 * abs(f[-cyc]) / abs(f[cyc]), P=P.mean(), Q=Q.mean(), P2=a2(P), V=x[-n:, 2].mean(), V2=a2(x[-n:, 2]),
                H=100 * H[::cyc] / h1, I1=h1)

def many(jobs, w=8):
    """jobs: name -> dict of afe parameters; returns name -> metrics (with fsw)"""
    def go(j):
        x, _, f = sim(**j[1]); m = metrics(x, j[1].get('dv', 0)); m['fsw'] = f; return j[0], m
    with ThreadPoolExecutor(w) as p: return dict(p.map(go, jobs.items()))
