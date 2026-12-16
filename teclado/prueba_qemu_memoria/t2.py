import sys; sys.path.insert(0,"/tmp/qk")
from qk import sesion
ej=["1 2 9","2 3 35","3 1 28","0 4 64","5 5 250","2 2 16","3 4 91","1 1 2","4 0 64","2 5 133"]
L=[("Cuantas entradas","2\n")]
for i,e in enumerate(ej): L.append((f"Ejemplo {i+1} ",e+"\n"))
L.append((f"Ejemplo {len(ej)+1} ","\n"))
L.append(("Probame","3 3\n"))
L.append(("= 54","\n"))
L.append(("Probame","1 4\n"))
L.append(("= 65","\n"))
L.append(("Probame","\n"))
out=sesion("/tmp/mem_hw.img",L,"/tmp/s2.txt")
print(out[out.find("== modo"):])
