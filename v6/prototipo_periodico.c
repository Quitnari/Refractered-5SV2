// Semáforo PERIÓDICO: rojo R turnos, verde G turnos, y se repite (empieza en rojo). Moverse en rojo = multa. Se ve solo la dirección de la meta (c0 = pos<g).
// Busca políticas "cond ? A : B" + actualizador de c6, con los ingredientes actuales y con una condición extra "(cA mod K) < K2".
#include <stdio.h>
#include <stdlib.h>
static unsigned long long rs=88172645463325252ULL;
static int rn(int n){ rs^=rs<<13; rs^=rs>>7; rs^=rs<<17; return (int)(rs%n); }
static int ab(int x){return x<0?-x:x;}
typedef struct{int L,s,g;} Ep; static Ep E[20]; static int P,R,CLK;
static int red(int t){ return (t%P)<R; }
static int cap_of(const Ep*e){ int t=0,pos=e->s; while(pos!=e->g){ if(red(t)){t++;continue;} pos+= e->g>pos?1:-1; t++; } return t; }
// cond: t 0 cX,1 cA<cB,2 c6<k,3 (cA mod K)<K2 ; fuentes 0 c0,1 c1,2 c2,3 c6
typedef struct{int t,a,b,k,k2;} Cd;
static int cv(const Cd*c,int*x){ switch(c->t){case 0:return x[c->a]!=0; case 1:return x[c->a]<x[c->b]; case 2:return x[3]<c->k; default:return (x[c->a]%c->k)<c->k2;} }
static int vv(int v,int*x){ if(v<4) return x[v]; if(v==4) return 0; if(v==5) return 1; if(v==6) return 2; return x[1]==0; }
static int up(int u,int*x){ switch(u){case 0:return x[3]; case 1:return x[3]|x[1]; case 2:return x[3]+1; case 3:return x[0]; case 4:return x[3]|x[0]; case 5:return x[1]; default:return x[3]+x[1];} }
static int run(const Ep*e,const Cd*c1,int va,int vb,int u){
  int pos=e->s,g=e->g,c6=0,last=1,cap=cap_of(e),viol=0;
  for(int t=0;t<cap;t++){ if(pos==g) break;
    int x[4]={pos<g, 0, CLK?t:0, c6}; x[1]=0; (void)last;
    int a=cv(c1,x)?vv(va,x):vv(vb,x);
    c6=up(u,x);
    if(red(t)&&a<2) viol=1;
    int np=pos; if(a==0)np=pos-1; else if(a==1)np=pos+1; if(np<0||np>=e->L)np=pos; pos=np; }
  return ab(pos-g)+10*viol; }
static int ok(const Cd*c,int va,int vb,int u,int f,int t){ for(int i=f;i<t;i++) if(run(&E[i],c,va,vb,u)) return 0; return 1; }
static const char*VN[8]={"c0","c1","c2","c6","0","1","2","!c1"};
int main(){
  for(int clk=0;clk<=1;clk++) for(P=3;P<=5;P+=1) for(int r=1;r<=2;r++){ R=r; CLK=clk;
    for(int i=0;i<20;i++){ E[i].L=8+rn(9); do{E[i].s=rn(E[i].L);E[i].g=rn(E[i].L);}while(E[i].s==E[i].g); }
    for(int ext=0;ext<=1;ext++){
      Cd cds[400]; int n=0;
      for(int a=0;a<4;a++) cds[n++]=(Cd){0,a,0,0,0};
      for(int a=0;a<4;a++)for(int b=0;b<4;b++) if(a!=b) cds[n++]=(Cd){1,a,b,0,0};
      for(int k=1;k<=8;k++) cds[n++]=(Cd){2,0,0,k,0};
      if(ext) for(int a=2;a<4;a+=1) for(int k=2;k<=8;k++) for(int k2=1;k2<k;k2++) cds[n++]=(Cd){3,a,0,k,k2};
      long cand=0,sol=0; Cd fc; int fa=0,fb=0,fu=0,have=0;
      for(int i=0;i<n;i++)for(int a=0;a<8;a++)for(int b=0;b<8;b++){ if(a==b) continue; for(int u=0;u<7;u++){ cand++;
        if(!ok(&cds[i],a,b,u,0,8)) continue; if(!ok(&cds[i],a,b,u,8,20)) continue; sol++; if(!have){have=1;fc=cds[i];fa=a;fb=b;fu=u;} } }
      printf("reloj=%d P=%d R=%d ingredientes %s: %ld cand, %ld soluciones",clk,P,R,ext?"+mod":"actuales",cand,sol);
      if(have){ printf("  ej: ((t=%d a=%d b=%d k=%d k2=%d) ? %s : %s), upd %d",fc.t,fc.a,fc.b,fc.k,fc.k2,VN[fa],VN[fb],fu); }
      printf("\n"); } }
}
