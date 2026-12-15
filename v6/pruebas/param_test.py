import re, subprocess, sys, os, concurrent.futures as cf
base=open('/mnt/user-data/outputs/sistema/kernel.asm',encoding='utf-8').read()
m=re.search(r"CELLN:  \.word ([^\n]+)\n",base); N0=[int(x) for x in m.group(1).split(',')]
def run(cell,val,seed,pb):
    N=N0[:]; N[cell]=val
    s=base.replace(m.group(0),"CELLN:  .word "+", ".join(map(str,N))+"\n")
    tag=f"/tmp/pt_{cell}_{val}_{seed}_{pb}"
    open(tag+".asm","w",encoding='utf-8').write(s)
    r=subprocess.run(["python3","/mnt/user-data/outputs/sistema/ensamblador.py",tag+".asm",tag+".img","-D","MODO=1","-D","NMIS=8","-D","MAX_GEN=6","-D",f"SEED0={seed}","-D",f"FORZAR_CELDA={cell}","-D",f"PISTA_BOTON={pb}"],capture_output=True,text=True)
    if r.returncode: return (cell,val,seed,"ERR "+r.stderr[-200:])
    out=""
    for b in range(12):
        out=subprocess.run(["/tmp/maquina_c",tag+".img","--max-pasos","2000000000"],capture_output=True,text=True,timeout=1500).stdout
        if "todas las misiones cumplidas" in out: break
    ls=[l for l in out.split("diagnóstico por celda")[-1].split("\n") if re.search(r"\d+/\d+",l) and "retoques" not in l and "búsqueda" not in l]
    res=[l.strip() for l in ls if not l.strip().startswith("0/0")]
    for f in (tag+".asm",tag+".img"):
        try: os.remove(f)
        except: pass
    return (cell,val,seed,[l for l in res if re.search(r"/",l)][cell:cell+1] or res[-1:])
jobs=[]
for cell in (2,8,16):
    for v in (2,3,5,6,7): jobs.append((cell,v,1,1))
for cell in (12,):
    for v in (2,3,5,6,7): jobs.append((cell,v,1,0))
per=[(2,1),(5,2),(6,1),(7,3),(8,4),(8,7)]
for cell in (19,21,23):
    for P,R in per: jobs.append((cell,R+16*P,1,1))
for P,R in per: jobs.append((25,R+16*P,1,0))
with cf.ThreadPoolExecutor(2) as ex:
    for r in ex.map(lambda j: run(*j),jobs):
        c,v,sd,res=r; extra=f"P={v>>4} R={v&15}" if c>=19 else f"N={v}"
        print(c,extra,res[0][:90] if res and isinstance(res,list) else res, flush=True)
