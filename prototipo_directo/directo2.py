# Síntesis directa v2: se ANALIZAN los datos y se RESUELVE la regla (sistemas exactos, lectura de parámetros).
from fractions import Fraction as Fr
from itertools import combinations, product
from math import gcd, log2
import numpy as np
from directo import monomios, evalm, resolver

def txtm(m,nom):
    t="*".join(f"{nom[i]}^{e}" if e>1 else nom[i] for i,e in enumerate(m) if e); return t or "1"
def txtpoly(ms,cs,nom):
    return " + ".join(f"{c}*{txtm(m,nom)}" if sum(m) else str(c) for m,c in zip(ms,cs) if c!=0) or "0"

# ---- 1. polinomio exacto con coeficientes racionales (y = P(x)/d) ----
def _ms_dispersos(n,d):
    # monomios completos hasta grado 2 + potencias puras y productos de todas las variables hasta grado d
    base=set(monomios(n,min(d,2)))
    for e in range(3,d+1):
        for i in range(n):
            m=[0]*n; m[i]=e; base.add(tuple(m))
    if n>=2:
        base.add(tuple([1]*n))
        if n==3:
            for i in range(n):
                m=[1]*n; m[i]=2; base.add(tuple(m))
    return sorted(base,key=lambda m:(sum(m),m))
def fit_poly_q(D,n,dmax):
    dmax=4 if n==1 else 3
    for d in range(0,dmax+1):
        ms=monomios(n,d) if (n==1 or d<=2) else _ms_dispersos(n,d)
        if d==3 and n==1: ms=monomios(n,d)
        if len(D)<len(ms)+2: break
        sol=resolver([[evalm(m,x) for m in ms] for x,_ in D],[y for _,y in D])
        if sol is None: continue
        den=1
        for c in sol: den=den*c.denominator//gcd(den,c.denominator)
        cs=[int(c*den) for c in sol]
        f=lambda x,ms=ms,cs=cs,den=den: sum(c*evalm(m,x) for m,c in zip(ms,cs))//den
        t=txtpoly(ms,cs,"abc"); t=f"({t}) div {den}" if den>1 else t
        return t,f
    return None

# ---- 2. resolver módulo P (sistema lineal en Z_P) ----
def solve_modp(A,b,p):
    m=len(A);k=len(A[0]);M=[[v%p for v in r]+[bb%p] for r,bb in zip(A,b)];r=0;piv=[]
    for c in range(k):
        pr=next((i for i in range(r,m) if M[i][c]%p),None)
        if pr is None: continue
        M[r],M[pr]=M[pr],M[r];iv=pow(M[r][c],-1,p);M[r]=[v*iv%p for v in M[r]]
        for i in range(m):
            if i!=r and M[i][c]%p:
                f=M[i][c];M[i]=[(a-f*bb)%p for a,bb in zip(M[i],M[r])]
        piv.append(c);r+=1
    if any(all(v==0 for v in M[i][:k]) and M[i][k] for i in range(r,m)): return None
    sol=[0]*k
    for i,c in enumerate(piv): sol[c]=M[i][k]   # variables libres = 0
    return sol
def _factores(P):
    f=[];q=2
    while q*q<=P:
        e=0
        while P%q==0: P//=q;e+=1
        if e: f.append((q,e))
        q+=1
    if P>1: f.append((P,1))
    return f
def esprimo(p): return p>1 and all(p%q for q in range(2,int(p**.5)+1))
def fit_modular(D,n):
    ys=[y for _,y in D]; ymin,ymax=min(ys),max(ys)
    for e in range(0,min(ymin,12)+1):
        for P in range(ymax-e+1, ymax-e+4):
            if P<2 or P>40: continue
            for deg in (1,2):
                if deg==2 and n>2: continue
                ms=monomios(n,deg)
                if len(D)<len(ms)+2: continue
                A=[[evalm(m,x) for m in ms] for x,_ in D]; b=[y-e for _,y in D]
                cs=None
                if esprimo(P): cs=solve_modp(A,b,P)
                elif _factores(P) and all(esprimo(q) for q,_ in _factores(P)) and all(e==1 for _,e in _factores(P)):
                    sols=[solve_modp(A,b,q) for q,_ in _factores(P)]
                    if all(x is not None for x in sols):
                        cs=[]
                        for j in range(len(ms)):
                            r=0
                            for (q,_),sl in zip(_factores(P),sols):
                                Mq=P//q; r+=sl[j]*Mq*pow(Mq,-1,q)
                            cs.append(r%P)
                elif P**len(ms)<=20000:
                    for cand in product(range(P),repeat=len(ms)):
                        if all(sum(c*a for c,a in zip(cand,row))%P==bb%P for row,bb in zip(A,b)): cs=list(cand);break
                if cs is None: continue
                f=lambda x,ms=ms,cs=cs,P=P,e=e:(sum(c*evalm(m,x) for m,c in zip(ms,cs))%P)+e
                return f"({txtpoly(ms,cs,'abc')}) mod {P}"+(f" + {e}" if e else ""),f
    return None

# ---- 3. poly div d (y = floor(h/d)), h entero: se lee d y se redondea la solución de mínimos cuadrados ----
def fit_div(D,n):
    ms=monomios(n,2 if n<=2 else 1)
    if n==2: ms=ms+[(2,1) ,(1,2)][:0]
    if len(D)<len(ms)+2: return None
    A=np.array([[evalm(m,x) for m in ms] for x,_ in D],float); ys=np.array([y for _,y in D],float)
    for d in range(2,13):
        for off in ((d-1)/2,0,d-1):
            sol,*_=np.linalg.lstsq(A,d*ys+off,rcond=None)
            cs=[int(round(v)) for v in sol]
            f=lambda x,ms=ms,cs=cs,d=d:sum(c*evalm(m,x) for m,c in zip(ms,cs))//d
            if all(f(x)==y for x,y in D): return f"({txtpoly(ms,cs,'abc')}) div {d}",f
    return None

# ---- 4. regresión exacta sobre rasgos de "dígitos" (mod P, div P): y = c0 + sum ci*rasgo ----
def fit_digitos(D,n):
    if len(D)<5: return None
    cols=[]  # (nombre, fn)
    for P in range(2,17):
        cols_P=[("1",lambda x:1)]
        for i in range(n):
            cols_P.append((f"{'abc'[i]} mod {P}",lambda x,i=i,P=P:x[i]%P))
            cols_P.append((f"{'abc'[i]} div {P}",lambda x,i=i,P=P:x[i]//P))
        fam=[cols_P]
        if n==1:
            m=lambda x,P=P:x[0]%P; d=lambda x,P=P:x[0]//P
            fam.append(cols_P+[(f"(a mod {P})^2",lambda x,m=m:m(x)**2),(f"(a div {P})^2",lambda x,d=d:d(x)**2),(f"(a mod {P})(a div {P})",lambda x,m=m,d=d:m(x)*d(x))])
            fam.append([cols_P[0],(f"(a mod {P})^2",lambda x,m=m:m(x)**2)])
            fam.append([cols_P[0],(f"(a mod {P})",m),(f"(a mod {P})^2",lambda x,m=m:m(x)**2)])
        for F in fam:
            r=_ajusta(D,F)
            if r: return r
    if n==1:  # dos divisores / dos módulos distintos
        for kind in ("div","mod"):
            for p,q in combinations(range(2,17),2):
                g=(lambda x,p=p:x[0]//p) if kind=="div" else (lambda x,p=p:x[0]%p)
                h=(lambda x,q=q:x[0]//q) if kind=="div" else (lambda x,q=q:x[0]%q)
                r=_ajusta(D,[("1",lambda x:1),(f"a {kind} {p}",g),(f"a {kind} {q}",h)])
                if r: return r
    return None
def _ajusta(D,F):
    if len(D)<len(F)+3: return None
    sol=resolver([[f(x) for _,f in F] for x,_ in D],[y for _,y in D])
    if sol is None or any(c.denominator!=1 for c in sol): return None
    cs=[int(c) for c in sol]
    if sum(1 for c in cs if c)>4: return None
    t=" + ".join(f"{c}*{nm}" if nm!="1" else str(c) for c,(nm,_) in zip(cs,F) if c)
    return t or "0",(lambda x,cs=cs,F=F:sum(c*f(x) for c,(_,f) in zip(cs,F)))

# ---- 5. análisis bit a bit: cada bit de y = constante, copia/negación de un bit de x, o puerta de dos bits ----
def fit_bits(D,n,B=None):
    B=B or max(1,max(max(x) for x,_ in D).bit_length(),max(y for _,y in D).bit_length())
    srcs=[(f"{'abc'[i]}{k}",i,k) for i in range(n) for k in range(B)]
    bit=lambda v,k:(v>>k)&1
    plan=[]
    for j in range(max(y for _,y in D).bit_length()+1):
        yb=[bit(y,j) for _,y in D]; sel=None
        if all(v==0 for v in yb): sel=("c",0)
        elif all(v==1 for v in yb): sel=("c",1)
        else:
            for nm,i,k in srcs:
                s=[bit(x[i],k) for x,_ in D]
                if s==yb: sel=("b",i,k,0);break
                if [1-v for v in s]==yb: sel=("b",i,k,1);break
            if sel is None:
                for (n1,i1,k1),(n2,i2,k2) in combinations(srcs,2):
                    s1=[bit(x[i1],k1) for x,_ in D];s2=[bit(x[i2],k2) for x,_ in D]
                    for op,g in (("xor",lambda p,q:p^q),("and",lambda p,q:p&q),("or",lambda p,q:p|q)):
                        if [g(p,q) for p,q in zip(s1,s2)]==yb: sel=("g",op,i1,k1,i2,k2);break
                    if sel:break
        if sel is None: return None
        plan.append(sel)
    G={"xor":lambda p,q:p^q,"and":lambda p,q:p&q,"or":lambda p,q:p|q}
    def f(x):
        y=0
        for j,s in enumerate(plan):
            if s[0]=="c": v=s[1]
            elif s[0]=="b": v=bit(x[s[1]],s[2])^s[3]
            else: v=G[s[1]](bit(x[s[2]],s[3]),bit(x[s[4]],s[5]))
            y|=v<<j
        return y
    return "bits:"+",".join(str(p[:2]) for p in plan[:3])+"...",f

# ---- 6. señales derivadas (max, min, |a-b|, xor...) + ajuste exacto de y como polinomio ≤2 de 1-2 señales ----
def señales(n):
    S=[(f"{'abc'[i]}",lambda x,i=i:x[i]) for i in range(n)]
    if n>=2:
        S+=[("max",lambda x:max(x)),("min",lambda x:min(x)),("|a-b|",lambda x:abs(x[0]-x[1])),("a xor b",lambda x:x[0]^x[1]),
            ("a and b",lambda x:x[0]&x[1]),("a or b",lambda x:x[0]|x[1]),("a*b",lambda x:x[0]*x[1]),
            ("[a<b]",lambda x:int(x[0]<x[1])),("[a<=b]",lambda x:int(x[0]<=x[1])),("[a>b]",lambda x:int(x[0]>x[1])),("[a>=b]",lambda x:int(x[0]>=x[1])),("[a==b]",lambda x:int(x[0]==x[1]))]
    if n==3: S+=[("max-min",lambda x:max(x)-min(x)),("mediana",lambda x:sorted(x)[1])]
    return S
def fit_señales(D,n):
    S=señales(n)
    if n==1: return None
    for k in (1,2):
        for sub in combinations(S,k):
            cols=[f for _,f in sub]
            for deg in ((1,2) if k==1 else (1,)):
                ms=monomios(k,deg)
                if len(D)<len(ms)+2: continue
                sol=resolver([[evalm(m,[c(x) for c in cols]) for m in ms] for x,_ in D],[y for _,y in D])
                if sol is None or any(c.denominator!=1 for c in sol): continue
                cs=[int(c) for c in sol]
                f=lambda x,cols=cols,ms=ms,cs=cs:sum(c*evalm(m,[g(x) for g in cols]) for m,c in zip(ms,cs))
                return txtpoly(ms,cs,[nm for nm,_ in sub]),f
    return None

# ---- 7. a trozos, n entradas: leyes locales por interpolación exacta de pocos puntos + separador leído de los datos ----
def modelos(D,n):
    pts=list(range(len(D))); M={}
    def add(nom,cost,f,k=1):
        v=tuple(f(x) for x,_ in D)
        if v not in M or M[v][0]>cost: M[v]=(cost,nom,f,k)
    ys=set(y for _,y in D)
    for y in ys: add(str(y),1,lambda x,y=y:y)
    k=n+1
    for deg in ((1,2) if n==1 else (1,)):
        ms=monomios(n,deg); kk=len(ms)
        for sub in combinations(pts,kk):
            sol=resolver([[evalm(m,D[i][0]) for m in ms] for i in sub],[D[i][1] for i in sub])
            if sol is None or any(c.denominator!=1 for c in sol): continue
            cs=[int(c) for c in sol]
            cost=sum(1+0.15*log2(abs(c)+1) for c in cs if c)+(0.5 if deg==2 else 0)
            add(txtpoly(ms,cs,"abc"),cost,lambda x,ms=ms,cs=cs:sum(c*evalm(m,x) for m,c in zip(ms,cs)),kk)
    if n==1:
        for d in range(2,17):
            add(f"a div {d}",2,lambda x,d=d:x[0]//d); add(f"a mod {d}",2,lambda x,d=d:x[0]%d)
    return list(M.values())
def separadores(D,n):
    X=[x for x,_ in D]; S=[]
    for i in range(n): S.append((f"{'abc'[i]} impar",1,lambda x,i=i:x[i]%2==1))
    sig=señales(n)
    for nm,g in sig:
        vs=sorted(set(g(x) for x in X))
        for lo,hi in zip(vs,vs[1:]):
            for t in range(lo+1,hi+1):   # (se afina luego por continuidad)
                S.append((f"{nm}<{t}",(1.2 if nm in "abc" else 1),lambda x,g=g,t=t:g(x)<t))
        for v in vs: S.append((f"{nm}=={v}",2,lambda x,g=g,v=v:g(x)==v))
    if n>=2:
        S+= [("a<b",1,lambda x:x[0]<x[1]),("a<=b",1,lambda x:x[0]<=x[1]),("a==b",1,lambda x:x[0]==x[1])]
    return S
def fit_trozos(D,n):
    global EMPATES
    EMPATES=[]
    Ms=modelos(D,n); N=len(D)
    expl=[]
    for cost,nom,f,kpar in Ms:
        s=frozenset(i for i,(x,y) in enumerate(D) if f(x)==y)
        if len(s)>=1: expl.append((cost,nom,f,s,kpar))
    todos=frozenset(range(N)); best=None
    seps=separadores(D,n)
    sv={nm:(c,tuple(bool(sp(x)) for x,_ in D)) for nm,c,sp in seps}
    cand=[(c1+c2,a,b) for a,b in combinations(expl,2) for c1,c2 in [(a[0],b[0])] if a[3]|b[3]==todos and a[3]-b[3] and b[3]-a[3]]
    cand.sort(key=lambda t:t[0])
    cand=[c for c in cand if len(c[1][3])>=max(3,n+1) or len(c[2][3])>=max(3,n+1)]
    for cost,a,b in cand[:2000]:
        if best and cost>best[0]+1e-9: break
        for sn,_c,sp in seps:
            sc,vec=sv[sn]
            if best and cost+sc>best[0]+1e-9: continue
            if min(len(a[3]-b[3]),len(b[3]-a[3]))<max(3,n+1)-0 and not (sn.find('==')>0 and min(len(a[3]-b[3]),len(b[3]-a[3]))>=1): 
                if min(len(a[3]-b[3]),len(b[3]-a[3]))<2: continue
            ea,eb=len(a[3]-b[3]),len(b[3]-a[3])
            if not ((sn.find('==')>0 and min(ea,eb)>=1 and max(ea,eb)>=a[4]+1) or (ea>=a[4]+1 and eb>=b[4]+1)): continue
            ok1=all(vec[i] for i in a[3]-b[3]) and all(not vec[i] for i in b[3]-a[3])
            ok2=all(not vec[i] for i in a[3]-b[3]) and all(vec[i] for i in b[3]-a[3])
            if ok1 or ok2:
                fa,fb=(a[2],b[2]) if ok1 else (b[2],a[2]); na,nb=(a[1],b[1]) if ok1 else (b[1],a[1])
                cand_=(cost+sc,f"si {sn}: {na} sino {nb}",(lambda sp,fa,fb:lambda x:fa(x) if sp(x) else fb(x))(sp,fa,fb))
                if not best or cand_[0]<best[0]-1e-9: best=cand_; EMPATES=[cand_]
                elif abs(cand_[0]-best[0])<=1e-9: EMPATES.append(cand_)
    return (best[1],best[2]) if best else None
EMPATES=[]

def diccionario(n):
    cols=[]
    for d in range(1,5 if n==1 else 4):
        for m in monomios(n,d):
            if sum(m)==d and (n==1 or len([e for e in m if e])>=1) and (sum(m)<=3 or n==1): cols.append((txtm(m,'abc'),(lambda x,m=m:evalm(m,x))))
    if n==1:
        for P in range(2,17):
            for nm,g in ((f"(a div {P})",lambda x,P=P:x[0]//P),(f"(a mod {P})",lambda x,P=P:x[0]%P)):
                cols.append((nm,g)); cols.append((nm+"^2",lambda x,g=g:g(x)**2))
    return cols
def omp(D,cols,maxk=3,target=None,den=1):
    y=np.array([t for t in (target if target is not None else [yy for _,yy in D])],float)
    X=np.array([[1.0]+[f(x) for _,f in cols] for x,_ in D],float)
    sel=[0]; res=y.copy()
    for _ in range(maxk):
        nrm=np.linalg.norm(X,axis=0)+1e-9; sc=np.abs(X.T@res)/nrm
        sc[sel]=-1; j=int(np.argmax(sc)); sel.append(j)
        sol,*_=np.linalg.lstsq(X[:,sel],y,rcond=None); res=y-X[:,sel]@sol
        cs=[int(round(v)) for v in sol]
        yield sel[:],cs
def fit_omp(D,n):
    cols=diccionario(n)
    if len(D)<7: return None
    for sel,cs in omp(D,cols,maxk=3):
        if len(D)<len(sel)+3: break
        sol=resolver([[ ([1]+[f(x) for _,f in cols])[j] for j in sel] for x,_ in D],[y for _,y in D])
        if sol is None or any(c.denominator!=1 for c in sol): continue
        ci=[int(c) for c in sol]
        names=["1"]+[nm for nm,_ in cols]
        fs=[lambda x:1]+[f for _,f in cols]
        f=lambda x,sel=sel,ci=ci,fs=fs:sum(c*fs[j](x) for c,j in zip(ci,sel))
        return " + ".join(f"{c}*{names[j]}" if j else str(c) for c,j in zip(ci,sel) if c) or "0",f
    return None
def fit_div_omp(D,n):
    cols=diccionario(n)[:] if n>1 else [c for c in diccionario(n) if "div" not in c[0] and "mod" not in c[0]]
    if len(D)<7: return None
    for d in range(2,13):
        tgt=[d*y+(d-1)/2 for _,y in D]
        for sel,cs in omp(D,cols,maxk=3,target=tgt):
            fs=[lambda x:1]+[f for _,f in cols]; names=["1"]+[nm for nm,_ in cols]
            f=lambda x,sel=sel,cs=cs,fs=fs,d=d:sum(c*fs[j](x) for c,j in zip(cs,sel))//d
            if all(f(x)==y for x,y in D):
                return "("+" + ".join(f"{c}*{names[j]}" if j else str(c) for c,j in zip(cs,sel) if c)+f") div {d}",f
    return None

def sintetizar(D,n):
    ys={y for _,y in D}
    if len(ys)==1: v=next(iter(ys)); return "const",str(v),lambda x:v
    for nombre,fn in (("poly",lambda:fit_poly_q(D,n,3 if n==1 else 2)),("señales",lambda:fit_señales(D,n)),
                      ("modular",lambda:fit_modular(D,n)),("omp",lambda:fit_omp(D,n)),("trozos",lambda:fit_trozos(D,n)),("divomp",lambda:fit_div_omp(D,n)),("digitos",lambda:fit_digitos(D,n)),("div",lambda:fit_div(D,n)),
                      ("bits",lambda:fit_bits(D,n))):
        r=fn()
        if r: return nombre,r[0],r[1]
    return None

import random as _r
def sintetizar_activo(D,n,oracle,rango,maxq=4,semilla=1):
    """igual que sintetizar, pero si quedan reglas igual de simples que coinciden en los datos, pide un ejemplo donde discrepen"""
    D=list(D); preguntas=0; rnd=_r.Random(semilla)
    for _ in range(maxq+1):
        r=sintetizar(D,n)
        if not r or r[0]!="trozos" or len(EMPATES)<2 or preguntas>=maxq: return r,preguntas
        hip=[e[2] for e in EMPATES]
        vistos={x for x,_ in D}
        if (rango+1)**n<=2000: grid=[x for x in product(range(rango+1),repeat=n)]
        else: grid=[tuple(rnd.randint(0,rango) for _ in range(n)) for _ in range(1500)]
        dis=[x for x in grid if x not in vistos and len({h(x) for h in hip})>1]
        if not dis: return r,preguntas
        x=dis[len(dis)//2]
        D.append((x,oracle(*x))); preguntas+=1
    return sintetizar(D,n),preguntas
