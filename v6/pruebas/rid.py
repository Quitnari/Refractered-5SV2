import subprocess,re,sys
extra=sys.argv[1:]
tot=0;N=10
for s in range(1,N+1):
    subprocess.run(["python3","ensamblador.py","kernel.asm","r.img","-D",f"SEED0={s}"]+extra,capture_output=True)
    out=subprocess.run(["/tmp/maquina_c","r.img"],capture_output=True,text=True).stdout
    got={int(x) for x in re.findall(r"MISIÓN CUMPLIDA: (\d+)",out)}
    n=len([m for m in got if 8<=m<=20]); tot+=n
    at=re.findall(r"\[(ok|fallo)\]",out); 
    print(s,n,"autotests ok:",at.count("ok"),"/",len(at),"pend:",[m for m in range(8,21) if m not in got])
print("acertijos",tot,"/",13*N)
