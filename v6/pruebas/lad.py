import subprocess, sys, re, os, time
seeds = [int(x) for x in os.environ.get("SEEDS","1,2,3,4,5,6,7,8,9,10").split(",")]
extra = sys.argv[1:]; res = {k: 0 for k in range(8, 21)}; por = []; t0 = time.time()
for s in seeds:
    r = subprocess.run(["python3","ensamblador.py","kernel.asm","/tmp/ld.img","-D",f"SEED0={s}","-D","MIS_INICIO=8","-D","MAX_GEN=0"]+extra, capture_output=True, text=True)
    if r.returncode: print(r.stderr); sys.exit(1)
    out = subprocess.run(["/tmp/maquina_c","/tmp/ld.img"], capture_output=True, text=True).stdout
    h = {int(k) for k, c in re.findall(r"MISIÓN CUMPLIDA: (\d+) en el ciclo (\d+)", out)}
    for k in h:
        if 8 <= k <= 20: res[k] += 1
    por.append(len([k for k in h if 8 <= k <= 20]))
print(f"acertijos, {len(seeds)} semillas ({time.time()-t0:.0f}s): por semilla {por} | total {sum(por)}/{13*len(seeds)} | sin resolver: {[k-8 for k,v in res.items() if v < len(seeds)//2]}")
