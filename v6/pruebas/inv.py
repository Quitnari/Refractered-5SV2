import subprocess,re,sys
extra=sys.argv[1:]; R=I=0
for s in range(1,11):
    subprocess.run(["python3","ensamblador.py","kernel.asm","i.img","-D",f"SEED0={s}","-D","MIS_INICIO=21"]+extra,capture_output=True)
    out=subprocess.run(["/tmp/maquina_c","i.img"],capture_output=True,text=True).stdout
    m=re.search(r"misiones inventadas \(resueltas/intentadas\): (.*)",out)
    nums=re.findall(r"(\d+)/(\d+)",m.group(1)) if m else []
    r=sum(int(a) for a,b in nums); i=sum(int(b) for a,b in nums); R+=r; I+=i
    print(s,r,i)
print("inventadas",R,"/",I)
