import json,sys
# usage: gen.py spec.json out.tex [mode]  mode: color (measure) | final
spec=json.load(open(sys.argv[1])); out=sys.argv[2]; mode=sys.argv[3]
k=72/300; H=340.157
L=[r"\RequirePackage{fix-cm}",r"\documentclass{standalone}",r"\usepackage{tikz}",r"\definecolor{bgm}{RGB}{253,253,253}",r"\begin{document}",r"\begin{tikzpicture}[x=1bp,y=1bp]"]
if spec.get('base') and mode!='labelonly':
    L.append(r"\node[anchor=south west,inner sep=0] at (0,0) {\includegraphics{%s}};"%spec['base'])
else:
    L.append(r"\path (0,0) rectangle (595.276,340.157);")
for x0,y0,x1,y1 in spec['boxes']:
    if mode!='labelonly': L.append(r"\fill[%s] (%.3f,%.3f) rectangle (%.3f,%.3f);"%(spec['fill'],x0*k,H-y0*k,x1*k,H-y1*k))
cols={'i':'red','star':'green!60!black','sub':'blue'}
for c in spec['comps']:
    col=cols[c['role']] if mode=='color' else 'black'
    txt=r"$%s$"%c['tex']
    node=r"\node[inner sep=0,anchor=%s,text=%s,font=\fontsize{%.2f}{%.2f}\selectfont] at (%.3f,%.3f) {%s};"
    if mode=='final' and spec.get('ghost'):
        dx,dy,w=spec['ghost']
        L.append(node%(c['anchor'],col,c['size'],c['size'],c['x']*k,H-c['y']*k,txt))
        L.append(node%(c['anchor'],col,c['size'],c['size'],c['x']*k+dx,H-c['y']*k+dy,r"\pdfliteral direct{0 G 1 Tr %.3f w}"%w+txt+r"\pdfliteral direct{0 Tr}"))
    elif mode=='final' and spec.get('soft'):
        ink,halo,wi,wh=spec['soft']  # gray levels 0..1 and stroke widths in bp
        lit=lambda g,w: r"\pdfliteral direct{%.3f g %.3f G 2 Tr %.3f w 1 j}"%(g,g,w)+txt+r"\pdfliteral direct{0 Tr}"
        L.append(node%(c['anchor'],col,c['size'],c['size'],c['x']*k,H-c['y']*k,lit(halo,wh)))
        L.append(node%(c['anchor'],col,c['size'],c['size'],c['x']*k,H-c['y']*k,lit(ink,wi)))
    else:
        L.append(node%(c['anchor'],col,c['size'],c['size'],c['x']*k,H-c['y']*k,txt))
L+=[r"\end{tikzpicture}",r"\end{document}"]
open(out,'w').write('\n'.join(L))
