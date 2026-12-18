# Prototipo aparte: síntesis directa (analizar los ejemplos y construir la regla)

No toca `main`. Python puro (+numpy). Archivos: `directo.py` (álgebra exacta), `directo2.py` (método), `medir.py` (compara contra tk29 con los mismos bancos A–H, que viven en /tmp/bm).

Idea: en vez de generar programas y filtrar, se lee la tabla x->y:
- sistema exacto sobre monomios (polinomio con coeficientes racionales; sobran ecuaciones para verificar)
- sistema lineal módulo P (P leído de max(y)) para `(poly) mod P`
- rasgos mod/div y persecución de términos (OMP) con verificación exacta
- señales derivadas (max, min, |a-b|, xor...) + ajuste exacto
- análisis bit a bit (and/or/xor con constantes)
- a trozos: leyes locales por interpolación de pocos puntos, agrupar ejemplos, y separador leído de los datos (paridad, umbral en el hueco entre valores observados, a<b, ==v)

## Resultados (generalización: 6 entradas nuevas por tarea)
| Banco | tk29 | directo |
|---|---|---|
| A–G (168 tareas, usadas para ajustar el prototipo) | 156 | 163 |
| H (24 tareas NUEVAS, escritas antes de correr) | 20 | 21 |

Tiempo máximo del prototipo: 0.15 s por tarea.

## Ronda 2 (tras la revisión de la otra IA)
Cambios: módulos compuestos por teorema chino del resto (`(a*a+b) mod 6` ahora sale), `fit_bits` con ancho según los datos, grados de libertad en trozos (cada rama exige params+1 puntos propios), lectura estricta del kernel (se verificó: ninguna tarea cayó en el valor por defecto), y **pregunta activa**: si quedan reglas igual de simples que coinciden en los datos, se pide un ejemplo donde discrepen.

| Banco | tk29 | directo | directo + pregunta activa |
|---|---|---|---|
| A–G (168) | 156 | 162 | 164 |
| H (24 nuevas) | 20 | 22 | 24 |
Preguntas hechas: 24 en 13 tareas (≈2 por tarea ambigua). Fallos que quedan: factorial, `a mayor que 5` (a div 6 coincide con los datos), `a+2c-b` con piso en 0, `si a<4: a*a+1 sino 2a` (pocos puntos en una rama).

## Lo que no resuelve
- umbral ambiguo: si entre dos ejemplos hay hueco, elige el punto medio (a veces acierta, a veces no). Haría falta pedir un ejemplo más (aprendizaje activo).
- `(a*a+b) mod 6`, factorial (recursión), mod compuesto con muchos términos.
- Más de 2 trozos, o trozos con ley no afín.
