import subprocess,random,re,shutil
from math import factorial
K="./maquina_k"; IMG="disco_teclado.img"   # correr dentro de sistema_teclado/ (gcc -O2 -o maquina_k maquina.c); tarda unos minutos
T=[ # nombre, nin, f, rango
("suma de dos",2,lambda a,b:a+b,20),("resta a-b (a>=b)",2,lambda a,b:a-b,20),("producto",2,lambda a,b:a*b,12),
("maximo de 3",3,lambda a,b,c:max(a,b,c),30),("minimo de 2",2,lambda a,b:min(a,b),30),
("promedio entero de 2",2,lambda a,b:(a+b)//2,30),("cuadrado",1,lambda a:a*a,15),("cubo",1,lambda a:a**3,10),
("es par",1,lambda a:1-a%2,30),("resto de dividir por 3",1,lambda a:a%3,30),("a mayor que b",2,lambda a,b:int(a>b),20),
("a igual b",2,lambda a,b:int(a==b),6),("distancia |a-b|",2,lambda a,b:abs(a-b),20),("2a+3b",2,lambda a,b:2*a+3*b,15),
("(a+b)*c",3,lambda a,b,c:(a+b)*c,8),("a*a+b*b",2,lambda a,b:a*a+b*b,10),("triple mas 1",1,lambda a:3*a+1,30),
("suma 1..x",1,lambda a:a*(a+1)//2,12),("factorial",1,lambda a:factorial(a),8),("doble de a+b",2,lambda a,b:2*(a+b),15),
("a-b o 0 (resta saturada)",2,lambda a,b:max(a-b,0),20),("el del medio de 3",3,lambda a,b,c:sorted([a,b,c])[1],20),
("a/2 entero",1,lambda a:a//2,40),("a ^ b (xor)",2,lambda a,b:a^b,15),("cuantos de 3 son pares",3,lambda a,b,c:3-(a%2+b%2+c%2),20),
]
def ent(n,r,rnd):
    return tuple(rnd.randint(0,r) for _ in range(n))
res=[]
for (nom,n,f,r) in T:
    rnd=random.Random(7)
    ok=False; xs=set()
    while len(xs)<min(12,(r+1)**n-(1 if (nom.startswith('suma 1') or nom=='factorial') else 0)): 
        x=ent(n,r,rnd)
        if nom.startswith("resta a-b") : x=tuple(sorted(x,reverse=True))
        if nom.startswith("suma 1..x") or nom=="factorial": x=(max(1,x[0]),)
        xs.add(x)
    # ejemplos variados: si la salida toma pocos valores, se exigen al menos 3 ejemplos de cada valor
    def variados(xs):
        vals={}
        for x in xs: vals.setdefault(f(*x),[]).append(x)
        return all(len(v)>=3 for v in vals.values()) if len(vals)<=3 else len(vals)>=5
    tries=0
    while not variados(xs) and tries<400:
        xs=set()
        while len(xs)<min(12,(r+1)**n-(1 if (nom.startswith('suma 1') or nom=='factorial') else 0)):
            x=ent(n,r,rnd)
            if nom.startswith("resta a-b"): x=tuple(sorted(x,reverse=True))
            if nom.startswith("suma 1..x") or nom=="factorial": x=(max(1,x[0]),)
            xs.add(x)
        tries+=1
    xs=sorted(xs); rnd.shuffle(xs)
    nuevo=[]
    for _ in range(6):
        x=ent(n,r,rnd)
        if nom.startswith("resta a-b"): x=tuple(sorted(x,reverse=True))
        if nom.startswith("suma 1..x") or nom=="factorial": x=(max(1,x[0]),)
        nuevo.append(x)
    keys=f"{n}\n"+"".join(" ".join(map(str,x))+" "+str(f(*x))+"\n" for x in xs)+"\n"+"".join(" ".join(map(str,x))+"\n\n" for x in nuevo)+"\n"
    shutil.copy(IMG,"/tmp/bm_t.img")
    out=subprocess.run([K,"/tmp/bm_t.img","--teclas",keys],capture_output=True,text=True).stdout
    if "No encontre" in out: res.append((nom,"no encontro",0)); continue
    outs=re.findall(r"^= (\d+)",out,re.M)
    good=sum(1 for x,o in zip(nuevo,outs) if int(o)==f(*x))
    res.append((nom,"regla",good))
for nom,e,g in res: print(f"{nom:28s} {e:12s} {g}/6" if e=="regla" else f"{nom:28s} {e}")
enc=[r for r in res if r[1]=="regla"]
print("encontro regla:",len(enc),"/",len(res)," generaliza 6/6:",sum(1 for r in enc if r[2]==6))
