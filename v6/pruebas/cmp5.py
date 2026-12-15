import subprocess,re
def run(k,s,extra):
    subprocess.run(["python3","ensamblador.py",k,"x.img","-D",f"SEED0={s}"]+extra,capture_output=True)
    return subprocess.run(["/tmp/maquina_c","x.img"],capture_output=True,text=True).stdout
def norm(o): return re.sub(r"en el ciclo \d+","",re.sub(r"\d+ ciclos?","",o))
iguales=0;tot=0
for s in (1,2,3,4,5):
    for extra in ([],["-D","MIS_INICIO=21"]):
        a=run("k_v5.asm",s,extra); b=run("kernel.asm",s,extra); tot+=1
        sa=re.findall(r"MISIÓN CUMPLIDA: (\d+)",a); sb=re.findall(r"MISIÓN CUMPLIDA: (\d+)",b)
        ia=re.search(r"inventadas \(resueltas/intentadas\): (.*)",a); ib=re.search(r"inventadas \(resueltas/intentadas\): (.*)",b)
        print(s,extra,"cumplidas",len(sa),len(sb),"| v5:",ia.group(1) if ia else None,"| nuevo:",ib.group(1) if ib else None)
