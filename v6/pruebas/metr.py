import subprocess,re,sys
kern=sys.argv[1]; extra=sys.argv[2:]
R=I=0; sigs=set(); tot=0; lev=0; bucle=0; nin1=0
for s in range(1,11):
    subprocess.run(["python3","ensamblador.py",kern,"m.img","-D",f"SEED0={s}"]+extra,capture_output=True)
    out=subprocess.run(["/tmp/maquina_c","m.img"],capture_output=True,text=True).stdout
    m=re.search(r"misiones inventadas \(resueltas/intentadas\): (.*)",out)
    for a,b in re.findall(r"(\d+)/(\d+)",m.group(1)) if m else []: R+=int(a); I+=int(b)
    for blk in re.findall(r"receta oculta, solo para el informe:\n((?:   slot.*\n)+)",out):
        tot+=1; sigs.add(blk)
        if "pieza levantada" in blk: lev+=1
print(f"recetas {tot} únicas {len(sigs)} con levantamiento {lev}; resueltas {R}/{I} = {100*R/max(I,1):.0f}%")
