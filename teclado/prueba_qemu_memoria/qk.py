import socket, subprocess, time, sys, os
def sesion(img, lineas, serial, espera_fin=120):
    sock="/tmp/mon.sock"
    if os.path.exists(sock): os.remove(sock)
    open(serial,"w").close()
    p=subprocess.Popen(["qemu-system-i386","-drive",f"file={img},format=raw,if=ide","-serial",f"file:{serial}","-display","none","-no-reboot","-m","32","-monitor",f"unix:{sock},server,nowait"],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
    for _ in range(50):
        if os.path.exists(sock): break
        time.sleep(0.1)
    s=socket.socket(socket.AF_UNIX); s.connect(sock); s.settimeout(2)
    try: s.recv(4096)
    except: pass
    def key(k): s.send(f"sendkey {k}\n".encode()); time.sleep(0.06)
    def esperar(txt,t=60):
        t0=time.time()
        while time.time()-t0<t:
            if txt in open(serial,errors="replace").read(): return True
            if p.poll() is not None: return txt in open(serial,errors="replace").read()
            time.sleep(0.3)
        return False
    m={" ":"spc","\n":"ret"}
    for esp,txt in lineas:   # esp: texto que hay que ver antes de escribir
        if esp and not esperar(esp): print("TIMEOUT esperando:",esp); break
        for c in txt: key(m.get(c,c))
    t0=time.time()
    while p.poll() is None and time.time()-t0<espera_fin: time.sleep(0.5)
    if p.poll() is None: p.kill(); print("(qemu no terminó solo; se mató)")
    s.close()
    return open(serial,errors="replace").read()
