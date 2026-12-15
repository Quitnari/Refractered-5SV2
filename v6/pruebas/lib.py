import subprocess,re
need={"suma2":"c1 ADD c0 -> c7","dif2":"c1 SUB c0 -> c7","max2":"máx(c1, c0) -> c7","prod2":"c0 MUL c1 -> c7","paridad":"c0 AND 1 -> c7","ord2b":"c7 SLT 3 -> c7","bucle1..x":"acc=0 ; repetir c0 veces: acc ADD contador -> c7"}
tot={k:0 for k in need}; N=20
for s in range(1,N+1):
    subprocess.run(["python3","ensamblador.py","kernel.asm","t.img","-D",f"SEED0={s}","-D","NMIS=19","-D","MAX_GEN=0"],capture_output=True)
    out=subprocess.run(["/tmp/maquina_c","t.img"],capture_output=True,text=True).stdout
    lib=out.split("biblioteca de habilidades:")[-1]
    n=len(re.findall(r"pieza \d+",lib)); hit=[k for k,v in need.items() if v in lib]
    for k in hit: tot[k]+=1
    print(s,n,hit)
print({k:f"{v}/{N}" for k,v in tot.items()})
