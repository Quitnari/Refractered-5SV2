import subprocess, sys, re, os, time
seeds = [int(x) for x in os.environ.get("SEEDS", ",".join(str(i) for i in range(1, 21))).split(",")]
extra = sys.argv[1:]; tot = 0; comp = 0; t0 = time.time()
for s in seeds:
    r = subprocess.run(["python3","ensamblador.py","kernel.asm","/tmp/rc.img","-D",f"SEED0={s}","-D","NMIS=8","-D","MAX_GEN=0"]+extra, capture_output=True, text=True)
    if r.returncode: print(r.stderr); sys.exit(1)
    out = subprocess.run(["/tmp/maquina_c","/tmp/rc.img"], capture_output=True, text=True).stdout
    n = len(re.findall(r"MISIÓN CUMPLIDA", out)); tot += n; comp += (n == 8)
print(f"originales, {len(seeds)} semillas: {tot}/{8*len(seeds)} misiones, {comp} corridas completas  ({time.time()-t0:.0f}s)")
