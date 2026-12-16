# Modo teclado (rama experimental)

Una persona da ejemplos por el teclado y el sistema busca la regla, la prueba y la recuerda entre sesiones.
Basado en v6.2. No está en main: falta probarlo en una PC real.

- sistema_teclado/ : kernel (-D TECLADO=1), simulador con teclado, probar.sh. Ver su README.md.
- teclado_hw_x86/ : capa de teclado para el arranque en PC x86 (boot2.asm, hw.c). Ver su README.md.
- Las imágenes de arranque (arranque_*.img) no se suben: se generan con build.sh.
- Con TECLADO=0 el kernel es idéntico a v6.2.
