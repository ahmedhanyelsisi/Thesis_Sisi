"""Build the figures of the paper: python build.py [name ...]  ->  ../<name>.pdf and ../<name>.eps"""
import subprocess, sys, pathlib, shutil, concurrent.futures as cf
here = pathlib.Path(__file__).resolve().parent
names = sys.argv[1:] or [p.stem for p in here.glob('*.tex') if p.stem not in ('style', 'values')]
def one(n):
    r = subprocess.run(['pdflatex', '-interaction=nonstopmode', '-halt-on-error', n + '.tex'], cwd=here, capture_output=True, text=True, errors='replace')
    if r.returncode: return f'{n}: FAILED\n' + '\n'.join(l for l in r.stdout.splitlines() if l[:1] in '!l')[:600]
    shutil.move(here / f'{n}.pdf', here.parent / f'{n}.pdf')
    r = subprocess.run(['pdftops', '-eps', '-level3', str(here.parent / f'{n}.pdf'), str(here.parent / f'{n}.eps')], capture_output=True, text=True)
    for e in ('.aux', '.log'): (here / (n + e)).unlink(missing_ok=True)
    return f'{n}: ok' + ('' if r.returncode == 0 else ' (EPS FAILED: ' + r.stderr[:200] + ')')
with cf.ThreadPoolExecutor(3) as ex: print('\n'.join(ex.map(one, names)))
