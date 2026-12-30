"""Makes src/albumin.json. Usage: python3 molecule.py FOLDER, where FOLDER holds 1AO6.pdb and 1E7I.pdb
from https://files.rcsb.org/download/. The two shapes are laid over each other on domain II."""
import numpy as np,json,sys
D=sys.argv[1].rstrip('/')+'/'
def ca(f):
    r={}
    for l in open(D+f):
        if l.startswith('ATOM') and l[12:16].strip()=='CA' and l[21]=='A' and l[16] in ' A': r[int(l[22:26])]=np.array([float(l[30+8*i:38+8*i]) for i in range(3)])
        if l.startswith('ENDMDL'): break
    return r
A,B=ca('1AO6.pdb'),ca('1E7I.pdb'); ids=sorted(set(A)&set(B)); print('residues',len(ids),ids[0],ids[-1],'gaps',[i for i in range(ids[0],ids[-1]) if i not in ids])
a=np.array([A[i] for i in ids]); b=np.array([B[i] for i in ids]); I=np.array(ids)
lig={}
for l in open(D+'1E7I.pdb'):
    if l.startswith('HETATM') and l[17:20]=='STE' and l[21]=='A': lig.setdefault(int(l[22:26]),[]).append([float(l[30+8*i:38+8*i]) for i in range(3)])
hel=[]
for l in open(D+'1AO6.pdb'):
    if l.startswith('HELIX') and l[19]=='A': hel.append((int(l[21:25]),int(l[33:37])))
def fit(P,Q):
    cp,cq=P.mean(0),Q.mean(0); U,S,Vt=np.linalg.svd((P-cp).T@(Q-cq)); d=np.sign(np.linalg.det(Vt.T@U.T)); R=Vt.T@np.diag([1,1,d])@U.T; return R,cp,cq
m=(I>=196)&(I<=383); R,cb,caa=fit(b[m],a[m]); f=lambda x:(np.asarray(x)-cb)@R.T+caa
b=f(b); L=[f(v) for k,v in sorted(lig.items())]
print('rmsd II %.2f all %.2f max %.1f'%(np.sqrt(((a[m]-b[m])**2).sum(1).mean()),np.sqrt(((a-b)**2).sum(1).mean()),np.linalg.norm(a-b,axis=1).max()))
c=a.mean(0); _,_,V=np.linalg.svd(a-c); 
if np.linalg.det(V)<0: V[2]*=-1
g=lambda x:np.round(((x-c)@V.T)*10).astype(int)
ss=np.zeros(len(ids),int)
for s,e in hel: ss[(I>=s)&(I<=e)]=1
out=dict(first=ids[0],ids=ids if len(ids)!=ids[-1]-ids[0]+1 else None,a=g(a).ravel().tolist(),b=g(b).ravel().tolist(),h=''.join(map(str,ss)),lig=[g(x).ravel().tolist() for x in L])
json.dump(out,open(D+'albumin.json','w'),separators=(',',':'))
print('helical %.0f%%'%(ss.mean()*100),'ligands',len(L),[len(x) for x in L],'extent',np.ptp(g(a),0)/10)
