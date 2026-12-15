#include <stdio.h>
#include <stdlib.h>
static unsigned long long rs=88172645463325252ULL;
static int rn(int n){ rs^=rs<<13; rs^=rs>>7; rs^=rs<<17; return (int)(rs%n); }
static int ab(int x){return x<0?-x:x;}
// semáforo + solo distancia. keep_last=1: c1 = última acción (no cambia al quedarse quieto, como V_ILAST del kernel); 0: c1 = 0 siempre
static int run(int L,int s,int g,int N,int keep_last,int *viol){
  int pos=s,last=1,c6=0,c4=0,cap=ab(s-g)+N+3; *viol=0;
  for(int T=0;T<cap;T++){
    int d=ab(pos-g); if(!d) break;
    int c0=d,c1=keep_last?last:0;
    int a=(c0<c6)?c1:!c1;          // base: línea sin reloj
    int c3=(c4<N)?2:0; a|=c3;       // capa de espera (c4 = contador)
    c6=c0; c4=c4+1;
    if(T<N && a<2) *viol=1;
    int np=pos; if(a==0) np=pos-1; else if(a==1) np=pos+1;
    if(np<0||np>=L) np=pos;
    pos=np; if(a<2) last=(a==1);   // quedarse quieto NO toca ILAST
  }
  return ab(pos-g)+10**viol;
}
int main(){
  for(int keep=1;keep>=0;keep--){ int bad=0,tot=0;
    for(int N=1;N<=8;N++) for(int r=0;r<400;r++){ int L=8+rn(9),s=rn(L),g; do g=rn(L); while(g==s); int v; tot++; if(run(L,s,g,N,keep,&v)) bad++; }
    printf("c1=%s: fallos %d/%d\n",keep?"última acción (V_ILAST)":"0 forzado",bad,tot); }
}
