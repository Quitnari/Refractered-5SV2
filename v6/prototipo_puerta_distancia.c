// Prototipo: puerta + SOLO DISTANCIA.  c0=|pos-B|, c2=|pos-g|, c1=ultima accion (no se actualiza al quedarse), memorias c6 (y c4).
// Gramatica como buscar_cond: c7 = cond1?A:[cond2?B:]C ; actualizadores de memoria (8 opciones por memoria).
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
typedef struct {int L,s,g,B,T;} Ep;
static Ep tr[4000], te[4000]; static int ntr, nte;
static int NMEM; // 1: solo c6 ; 2: c6 y c4
static int src[5]={0,1,2,6,4}; static int ns;
static int mems[2]={6,4};
static int ncondA, nvals;
static int cond(int id,const int*c){
  if(id<ns) return c[src[id]]!=0; id-=ns;
  if(id<ns*(ns-1)){int a=id/(ns-1),b=id%(ns-1); if(b>=a)b++; return c[src[a]]<c[src[b]];}
  id-=ns*(ns-1); int m=id/8,k=id%8+1; return c[mems[m]]<k;}
static int val(int id,const int*c){ if(id<ns) return c[src[id]]; id-=ns; if(id==0)return 0; if(id==1)return 1; if(id==2)return 2; return !c[1];}
static int upd(int u,int m,const int*c){ // nuevo valor de la memoria m (indice de canal)
  switch(u){case 0:return c[m]; case 1:return c[0]; case 2:return c[2]; case 3:return c[1]; case 4:return c[m]+1;
    case 5:return c[m]|c[1]; case 6:return c[m]|(c[0]==0); default:return c[m]|(c[2]==0);} }
static int nb; static int I1,A,B_,C,I2; static int U6,U4;
static int run(const Ep*e){
  int pos=e->s,open=0,last=0,c[8]={0}; int D=e->L/2;
  for(int t=0;t<e->T;t++){
    c[0]=abs(pos-e->B); c[2]=abs(pos-e->g); c[1]=last;
    int a; if(cond(I1,c)) a=val(A,c); else if(nb==2 && cond(I2,c)) a=val(B_,c); else a=val(C,c);
    int n6=upd(U6,6,c), n4=NMEM==2?upd(U4,4,c):0; c[6]=n6; c[4]=n4;
    if(a<2){ last=a; int np=pos+(a?1:-1); if(np<0||np>=e->L)np=pos; if(np==D&&!open)np=pos; pos=np; }
    else if(pos==e->B) open=1;
    if(pos==e->g) return 1;
  }
  return 0;}
static int hand(const Ep*e){
  int pos=e->s,open=0,last=0,c[8]={0}; int D=e->L/2;
  for(int t=0;t<e->T;t++){
    c[0]=abs(pos-e->B); c[2]=abs(pos-e->g); c[1]=last; int a;
    if(c[4]) a=(c[2]<c[6])?c[1]:!c[1]; else a=(c[0]==0)?2:((c[0]<c[6])?c[1]:!c[1]);
    int n6=c[4]?c[2]:c[0]; int n4=c[4]|(c[0]==0); c[6]=n6; c[4]=n4;
    if(a<2){ last=a; int np=pos+(a?1:-1); if(np<0||np>=e->L)np=pos; if(np==D&&!open)np=pos; pos=np; }
    else if(pos==e->B) open=1;
    if(pos==e->g) return 1; }
  return 0;}
static int score(Ep*s,int n){int k=0;for(int i=0;i<n;i++)k+=run(&s[i]);return k;}
static int all(Ep*s,int n){for(int i=0;i<n;i++) if(!run(&s[i])) return 0; return 1;}
static void gen(Ep*s,int*n,int L0,int L1){ *n=0;
  for(int L=L0;L<=L1;L++){int D=L/2;
    for(int mir=0;mir<2;mir++) for(int st=0;st<D;st++) for(int g=D+1;g<L;g++) for(int Bp=0;Bp<D;Bp++){
      if(st==Bp||st==g) continue; // arranque sobre el boton: se omite como en los casos base
      Ep e; if(!mir){e.L=L;e.s=st;e.g=g;e.B=Bp;} else {e.L=L;e.s=L-1-st;e.g=L-1-g;e.B=L-1-Bp; if((L-1-D)!=D) {} }
      e.T=6*L+10; if(mir && (L%2==0)) continue; // espejo exacto solo con L impar (puerta en el centro)
      s[(*n)++]=e; if(*n>=3990)return; } } }
int main(int argc,char**argv){
  NMEM=atoi(argv[1]); ns=NMEM==2?5:4; ncondA=ns+ns*(ns-1)+8*NMEM; nvals=ns+4;
  gen(tr,&ntr,9,13); gen(te,&nte,15,17);
  printf("memorias=%d  fuentes=%d condiciones=%d valores=%d  episodios train=%d test=%d\n",NMEM,ns,ncondA,nvals,ntr,nte);
  {int k=0;for(int i=0;i<ntr;i++)k+=hand(&tr[i]); printf("politica a mano (3 ramas, c6 condicionado por c4): %d/%d train\n",k,ntr);}
  int best=0; long cand=0,sol=0; int shown=0;
  for(U6=0;U6<8;U6++) for(U4=0;U4<(NMEM==2?8:1);U4++){
    for(nb=1;nb<=2;nb++)
     for(I1=0;I1<ncondA;I1++) for(A=0;A<nvals;A++) for(C=0;C<nvals;C++){
      if(A==C) continue; if(argc>2 && nb==1){int sc=score(tr,ntr); if(sc>best){best=sc;}}
      if(nb==1){cand++; if(all(tr,ntr)){ int ok=all(te,nte); sol++; if(shown<8){shown++;printf("SOL 1 rama U6=%d U4=%d cond=%d A=%d C=%d test=%s\n",U6,U4,I1,A,C,ok?"ok":"FALLA");}}}
      else for(I2=0;I2<ns;I2++){ if(I2==I1)continue; for(B_=0;B_<nvals;B_++){ if(B_==A||B_==C)continue; cand++;
        if(all(tr,ntr)){int ok=all(te,nte); sol++; if(shown<8){shown++;printf("SOL 2 ramas U6=%d U4=%d c1=%d A=%d c2=%d B=%d C=%d test=%s\n",U6,U4,I1,A,I2,B_,C,ok?"ok":"FALLA");}}}}
    }}
  printf("mejor puntaje 1 rama: %d/%d\n",best,ntr); printf("candidatos=%ld soluciones=%ld\n",cand,sol); return 0;}
