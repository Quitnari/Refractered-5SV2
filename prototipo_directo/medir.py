import re, random, subprocess, sys, time
sys.path.insert(0,'/tmp/sandbox')
from math import factorial
from directo2 import sintetizar,sintetizar_activo
FILES={"A":"b_ho29.py","B":"b_hoB29.py","C":"b_hoC29.py","D":"b_hoD29.py","E":"b_hoE29.py","F":"b_hoF29.py","G":"b_hoG29.py","H":"b_hoH29.py"}
def cargar(fn):
    s=open('/tmp/bm/'+fn).read()
    a=s.index("T=["); b=s.index("]\ndef ent")
    return eval(s[a+2:b+1], {"factorial":factorial})
def ent(n,r,rnd): return tuple(rnd.randint(0,r) for _ in range(n))
def datos_tarea(nom,n,f,r):
    rnd=random.Random(7)
    esp=lambda x:(nom.startswith("resta a-b") and tuple(sorted(x,reverse=True))) or ((nom.startswith("suma 1..x") or nom=="factorial") and (max(1,x[0]),)) or x
    tope=lambda:min(12,(r+1)**n-(1 if (nom.startswith('suma 1') or nom=='factorial') else 0))
    def gen():
        xs=set()
        while len(xs)<tope(): xs.add(esp(ent(n,r,rnd)))
        return xs
    def variados(xs):
        vals={}
        for x in xs: vals.setdefault(f(*x),[]).append(x)
        return all(len(v)>=3 for v in vals.values()) if len(vals)<=3 else len(vals)>=5
    xs=gen(); tries=0
    while not variados(xs) and tries<400: xs=gen(); tries+=1
    xs=sorted(xs); rnd.shuffle(xs)
    nuevo=[esp(ent(n,r,rnd)) for _ in range(6)]
    return xs,nuevo
import json,os
def kernel_resultados(fn):
    cp='/tmp/sandbox/kr_'+fn+'.json'
    if os.path.exists(cp): return json.load(open(cp))
    r=_kr(fn); json.dump(r,open(cp,'w')); return r
def _kr(fn):
    out=subprocess.run(["python3","/tmp/bm/"+fn],capture_output=True,text=True).stdout
    res={}
    for l in out.splitlines():
        m=re.match(r"(.+?)\s+(regla|no encontro)\s*(\d)?",l)
        if m: res[m.group(1).strip()]=(m.group(3)=="6")
    return res
ACT=[];tot_p=tot_k=tot=0; filas=[]
import sys
for k,fn in ([(k,v) for k,v in FILES.items() if k in sys.argv[1]] if len(sys.argv)>1 else FILES.items()):
    T=cargar(fn); kr=kernel_resultados(fn)
    for (nom,n,f,r) in T:
        xs,nuevo=datos_tarea(nom,n,f,r)
        datos=[(x,f(*x)) for x in xs]
        t0=time.time(); sol=sintetizar(datos,n); dt=time.time()-t0
        solA,nq=sintetizar_activo(datos,n,f,r)
        ok=False; txt="no encontro"
        if sol:
            txt=sol[0]+': '+sol[1]
            try: ok=all(sol[2](x)==f(*x) for x in nuevo)
            except Exception: ok=False
        okA=bool(solA) and all(solA[2](x)==f(*x) for x in nuevo)
        ACT.append((okA,nq))
        kok=kr[nom]
        filas.append((k,nom,ok,kok,txt,dt)); tot+=1; tot_p+=ok; tot_k+=kok
for k,nom,ok,kok,txt,dt in filas:
    if ok!=kok or not ok: print(f"{k} {nom:30s} directo={'OK' if ok else '--'} kernel={'OK' if kok else '--'}  {txt[:60]}")
print("TOTAL",tot,"directo",tot_p,"kernel(tk29)",tot_k)
print("tiempo máx directo: %.2f s"%max(f[5] for f in filas))
print("con pregunta activa:",sum(a for a,_ in ACT),"/",len(ACT)," preguntas hechas:",sum(q for _,q in ACT)," tareas con pregunta:",sum(1 for _,q in ACT if q))
