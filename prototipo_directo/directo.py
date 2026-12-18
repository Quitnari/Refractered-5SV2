# Prototipo aparte: "analizar primero los ejemplos y construir la regla" (sin enumerar programas)
from fractions import Fraction as Fr
from itertools import combinations, product
import random, re, sys
from math import factorial

# ---------- álgebra exacta ----------
def monomios(n, d):
    ms=[]
    def rec(i, rest, cur):
        if i==n: ms.append(tuple(cur)); return
        for e in range(rest+1): rec(i+1, rest-e, cur+[e])
    rec(0, d, [])
    return sorted(ms, key=lambda m:(sum(m),m))
def evalm(m, x):
    r=1
    for e,v in zip(m,x): r*=v**e
    return r
def resolver(A, b):
    """Gauss exacto. devuelve (solucion única | None, consistente)"""
    m=len(A); k=len(A[0]); M=[[Fr(v) for v in row]+[Fr(bb)] for row,bb in zip(A,b)]
    piv=[]; r=0
    for c in range(k):
        p=next((i for i in range(r,m) if M[i][c]!=0),None)
        if p is None: continue
        M[r],M[p]=M[p],M[r]
        M[r]=[v/M[r][c] for v in M[r]]
        for i in range(m):
            if i!=r and M[i][c]!=0:
                f=M[i][c]; M[i]=[a-f*bb for a,bb in zip(M[i],M[r])]
        piv.append(c); r+=1
    if any(all(v==0 for v in M[i][:k]) and M[i][k]!=0 for i in range(r,m)): return None
    if len(piv)<k: return None
    sol=[Fr(0)]*k
    for i,c in enumerate(piv): sol[c]=M[i][k]
    return sol

def fit_poly(datos, n, dmax, holgura=2):
    """polinomio entero de grado mínimo que explica TODOS los datos y sobra al menos `holgura` ecuaciones"""
    for d in range(0, dmax+1):
        ms=monomios(n,d)
        if len(datos) < len(ms)+holgura: break
        sol=resolver([[evalm(m,x) for m in ms] for x,_ in datos],[y for _,y in datos])
        if sol is None: continue
        if any(c.denominator!=1 for c in sol): continue
        return ("poly", n, [(m,int(c)) for m,c in zip(ms,sol) if c!=0])
    return None
def ev_poly(r, x):
    return sum(c*evalm(m,x) for m,c in r[2])
def txt_poly(r):
    nombres="abc"; t=[]
    for m,c in r[2]:
        mono="*".join(f"{nombres[i]}^{e}" if e>1 else nombres[i] for i,e in enumerate(m) if e) or "1"
        t.append(f"{c}*{mono}" if mono!="1" else str(c))
    return " + ".join(t) if t else "0"

# ---------- modelos de una pieza (1 entrada) ----------
def modelos_pieza(datos):
    """cada modelo = (texto, función); salen de los datos: ajuste exacto por pares/ternas de puntos o un parámetro leído de los datos"""
    out=[]
    xs=[(x[0],y) for x,y in datos]
    # constante / afín / cuadrática por interpolación exacta de pocos puntos
    for deg in (0,1,2):
        seen=set()
        for pts in combinations(xs, deg+1):
            if len({p[0] for p in pts})<deg+1: continue
            sol=resolver([[p[0]**e for e in range(deg+1)] for p in pts],[p[1] for p in pts])
            if sol is None: continue
            key=tuple(sol)
            if key in seen: continue
            seen.add(key)
            if any(c.denominator!=1 for c in sol): continue
            co=[int(c) for c in sol]
            out.append((f"poly{co}", (lambda co: lambda a: sum(c*a**e for e,c in enumerate(co)))(co)))
    for d in range(2,17):
        out.append((f"a div {d}", (lambda d: lambda a: a//d)(d)))
        out.append((f"a mod {d}", (lambda d: lambda a: a%d)(d)))
    return out

def separadores(xs_vals):
    """predicados leídos de los propios datos: paridad, umbrales entre valores observados, igualdad con un valor observado, resto mod 3"""
    vs=sorted(set(xs_vals)); seps=[("impar", lambda a:a%2==1)]
    for m in (3,4):
        for r in range(m): seps.append((f"a mod {m}=={r}", (lambda m,r: lambda a:a%m==r)(m,r)))
    for lo,hi in zip(vs,vs[1:]):
        t=(lo+hi+1)//2
        seps.append((f"a<{t}", (lambda t: lambda a:a<t)(t)))
    for v in vs: seps.append((f"a=={v}", (lambda v: lambda a:a==v)(v)))
    return seps

def fit_a_trozos(datos):
    mods=modelos_pieza(datos)
    expl=[]
    for nom,f in mods:
        s=frozenset(i for i,(x,y) in enumerate(datos) if f(x[0])==y)
        if len(s)>=3: expl.append((nom,f,s))
    todos=frozenset(range(len(datos)))
    # un modelo solo
    for nom,f,s in expl:
        if s==todos: return ("pieza",nom,f)
    # dos modelos que cubran todo; la condición sale de separar los grupos
    mejores=[]
    for (n1,f1,s1),(n2,f2,s2) in combinations(expl,2):
        if s1|s2!=todos: continue
        solo1=s1-s2; solo2=s2-s1
        if not solo1 or not solo2: continue
        mejores.append((len(s1&s2),n1,f1,s1,n2,f2,s2))
    mejores.sort(key=lambda t:t[0])
    seps=separadores([x[0] for x,_ in datos])
    for _,n1,f1,s1,n2,f2,s2 in mejores[:300]:
        for sn,sp in seps:
            ok1=all(sp(datos[i][0][0]) for i in s1-s2); ok2=all(not sp(datos[i][0][0]) for i in s2-s1)
            if ok1 and ok2:
                return ("trozos",f"si {sn}: {n1} sino {n2}",(lambda sp,f1,f2:lambda a:f1(a) if sp(a) else f2(a))(sp,f1,f2))
            ok1=all(not sp(datos[i][0][0]) for i in s1-s2); ok2=all(sp(datos[i][0][0]) for i in s2-s1)
            if ok1 and ok2:
                return ("trozos",f"si {sn}: {n2} sino {n1}",(lambda sp,f1,f2:lambda a:f2(a) if sp(a) else f1(a))(sp,f1,f2))
    return None

# ---------- afín módulo P (cualquier nº de entradas <= 2), leyendo P de los datos ----------
def fit_mod(datos, n):
    ymax=max(y for _,y in datos)
    for P in range(max(2,ymax+1), 60):
        if n==1:
            for c in range(P):
                d=(datos[0][1]-c*datos[0][0][0])%P
                if all((c*x[0]+d)%P==y for x,y in datos): return ("mod",P,(c,),d)
        elif n==2:
            x0,y0=datos[0]
            for c1 in range(P):
                for c2 in range(P):
                    d=(y0-c1*x0[0]-c2*x0[1])%P
                    if all((c1*x[0]+c2*x[1]+d)%P==y for x,y in datos): return ("mod",P,(c1,c2),d)
    return None

# ---------- inversión directa de operaciones sencillas ----------
def fit_directo(datos, n):
    ys=[y for _,y in datos]
    for i in range(n):
        if all(y==x[i] for x,y in datos): return ("sel",f"x{i}",lambda x,i=i:x[i])
    ops={"xor":lambda p,q:p^q,"and":lambda p,q:p&q,"or":lambda p,q:p|q,"min":min,"max":max,"|a-b|":lambda p,q:abs(p-q)}
    if n==2:
        for nom,f in ops.items():
            if all(f(x[0],x[1])==y for x,y in datos): return ("op2",nom,lambda x,f=f:f(x[0],x[1]))
    if n==3:
        for nom in ("min","max"):
            f=ops[nom]
            if all(f(*x)==y for x,y in datos): return ("op3",nom,lambda x,f=f:f(*x))
        if all(max(x)-min(x)==y for x,y in datos): return ("rango","max-min",lambda x:max(x)-min(x))
    if n==2 and all(max(x)+2*min(x)==y for x,y in datos): return ("op2","max+2min",lambda x:max(x)+2*min(x))
    # y = x_i OP k con k leída de los datos
    for i in range(n):
        ks={y^x[i] for x,y in datos}
        if len(ks)==1: k=ks.pop(); return ("xork",f"x{i} xor {k}",lambda x,i=i,k=k:x[i]^k)
        k=0
        for x,y in datos: k|=y
        if all((x[i]|k)==y for x,y in datos) and False: pass
    return None

def resolver_tarea(datos, n):
    ys={y for _,y in datos}
    if len(ys)==1:
        v=next(iter(ys)); return ("const",str(v),lambda x:v)
    r=fit_directo(datos,n)
    if r: return (r[0],r[1],r[2])
    p=fit_poly(datos,n,3 if n==1 else 2)
    if p: return ("poly",txt_poly(p),lambda x,p=p:ev_poly(p,x))
    m=fit_mod(datos,n)
    if m:
        return ("mod",f"({'+'.join(str(c)+'*x'+str(i) for i,c in enumerate(m[2]))}+{m[3]}) mod {m[1]}",lambda x,m=m:(sum(c*v for c,v in zip(m[2],x))+m[3])%m[1])
    if n==1:
        t=fit_a_trozos(datos)
        if t: return ("trozos",t[1],lambda x,f=t[2]:f(x[0]))
    return None
