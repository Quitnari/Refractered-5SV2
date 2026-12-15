import re,random,sys
def gen(src,dst,idx,fn,seed=5):
    random.seed(seed)
    L=open(src).read().split('\n')
    i=next(k for k,l in enumerate(L) if re.match(r'\s*\.word mi_%d,'%idx,l))
    nin,tr,te=[int(x) for x in L[i].split(',')[1:4]]
    j=i+1
    while j<len(L) and L[j].strip().startswith('.word') and 'mi_' not in L[j]: j+=1
    total=sum(len(l.split(',')) for l in L[i+1:j]) if False else sum(len(L[k].strip()[5:].split(',')) for k in range(i+1,j))
    ex=[]
    for k in range(tr+te):
        rng=10 if k<tr else (10 if k%2==0 else 3)
        x=[random.randrange(rng) for _ in range(nin)]
        if k%3==0 and 'sorted' in fn.__name__: x=sorted(x)
        ex.append(x+[fn(x)])
    flat=[v for e in ex for v in e]; flat+=[0]*(total-len(flat))
    rows=[]; p=0
    for k in range(i+1,j):
        n=len(L[k].strip()[5:].split(',')); rows.append("    .word "+",".join(map(str,flat[p:p+n]))); p+=n
    L[i+1:j]=rows
    open(dst,'w').write('\n'.join(L))
def lelast(x): return int(all(v<=x[-1] for v in x[:-1]))
def gtfirst(x): return sum(v>x[0] for v in x[1:])
if __name__=="__main__":
    src=sys.argv[1]; dst=sys.argv[2]
    gen(src,'/tmp/_t.asm',19,lelast); gen('/tmp/_t.asm',dst,17,gtfirst)
