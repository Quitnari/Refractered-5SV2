import sys; sys.path.insert(0,"/tmp/qk")
from qk import sesion
import shutil
shutil.copy("arranque_teclado.img","/tmp/mem_hw.img")
ej=["1 1","2 8","3 27","4 64","5 125","6 216","7 343","8 512"]
L=[("Cuantas entradas","1\n")]
for i,e in enumerate(ej): L.append((f"Ejemplo {i+1} ",e+"\n"))
L.append((f"Ejemplo {len(ej)+1} ","\n"))
L.append(("Probame","3\n"))
L.append(("= 27","\n"))   # confirma
L.append(("Probame","\n"))
out=sesion("/tmp/mem_hw.img",L,"/tmp/s1.txt")
print(out[out.find("== modo"):])
