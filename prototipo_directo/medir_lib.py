import re, random, subprocess, sys, time
sys.path.insert(0,'/tmp/sandbox')
from math import factorial
from directo2 import sintetizar
FILES={"A":"b_ho29.py","B":"b_hoB29.py","C":"b_hoC29.py","D":"b_hoD29.py","E":"b_hoE29.py","F":"b_hoF29.py","G":"b_hoG29.py"}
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
