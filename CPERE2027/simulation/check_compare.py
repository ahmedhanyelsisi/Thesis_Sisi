"""Compares the Simulink check (check_simulink.m) with afe.exe at the same cases and stop time."""
import sys, glob
from scipy.io import loadmat
from afe import *
M = {0: 'DB', 1: 'PI100', 2: 'PI500', 3: 'RATIO'}
for f in sorted(glob.glob(os.path.join(sys.argv[1], 'x*.mat'))):
    d = loadmat(f); md, dv, T = d['x'][0]; I = d['iabc'][:-1]; x = np.c_[ab(I), d['vdc'][:-1]]
    a = metrics(x, dv); b = metrics(sim(dv=dv, T=T, **CTRL[M[int(md)]])[0], dv)
    print(f"{M[int(md)]:6s} {dv:3.0f} V   Simulink / C:  THD {a['thd']:.2f} / {b['thd']:.2f}   THD50 {a['thd50']:.2f} / {b['thd50']:.2f}   unb {a['unb']:.2f} / {b['unb']:.2f}   P2 {a['P2']:.0f} / {b['P2']:.0f}   Vdc {a['V']:.2f} / {b['V']:.2f}   N {len(x)}")
