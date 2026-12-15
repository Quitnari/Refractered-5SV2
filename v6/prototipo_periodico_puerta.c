// Prototipo: semáforo PERIÓDICO + PUERTA por composición de capa:  base de puerta (cadena heredada) + capa  c7 |= 2*((c4 mod K)<K2) ; c4++
#include <stdio.h>
#include <stdlib.h>
typedef struct{int L,s,g,B,T;}Ep;
static Ep tr[4000];static int ntr; static int P,R,SINP,KK,KK2,MODOCAPA;
static int ideal(const Ep*e){ // política ideal: caminar (solo en verde) a B, 1 turno quieto, caminar a g
  int t=0,pos=e->s,D=e->L/2; (void)D;
  while(pos!=e->B){ if((t%P)>=R) pos+=(e->B>pos)?1:-1; t++; }
  t++; // pulsar
  while(pos!=e->g){ if((t%P)>=R) pos+=(e->g>pos)?1:-1; t++; }
  return t;}
static int run(const Ep*e){
  int pos=e->s,open=0,c[8]={0},D=e->L/2;
  for(int t=0;t<e->T;t++){
    int onB=(pos==e->B);
    c[1]=onB; c[2]=(pos<e->g); c[0]=(SINP||!onB)?(pos<e->B):2;
    int a=c[6]?c[2]:(SINP&&c[1]?2:c[0]);
    int nc6=c[6]|c[1];
    int red=MODOCAPA? ((c[4]%KK)<KK2) : (c[4]<KK2);
    if(red) a|=2;
    c[4]++; c[6]=nc6;
    if(a<2){ if((t%P)<R) return 0; int np=pos+(a?1:-1); if(np<0||np>=e->L)np=pos; if(np==D&&!open)np=pos; pos=np; }
    else if(pos==e->B) open=1;
    if(pos==e->g) return 1;
  } return 0;}
int main(int argc,char**argv){
  SINP=atoi(argv[1]);P=atoi(argv[2]);R=atoi(argv[3]);int Mg=atoi(argv[4]);
  for(int L=9;L<=13;L++){int D=L/2;for(int st=0;st<D;st++)for(int g=D+1;g<L;g++)for(int B=0;B<D;B++){if(st==B)continue;Ep e={L,st,g,B,0};e.T=ideal(&e)+Mg;tr[ntr++]=e;}}
  printf("sin_pista=%d P=%d R=%d margen=%d episodios=%d\n",SINP,P,R,Mg,ntr);
  for(MODOCAPA=0;MODOCAPA<2;MODOCAPA++){int sol=0;
    for(KK=(MODOCAPA?2:1);KK<=8;KK++)for(KK2=1;KK2<(MODOCAPA?KK:9);KK2++){int ok=1;for(int i=0;i<ntr&&ok;i++)ok=run(&tr[i]);
      if(ok){sol++;printf("  capa %s: K=%d K2=%d resuelve\n",MODOCAPA?"modular (c4 mod K)<K2":"retardo c4<k",KK,KK2);}}
    printf("  %s: %d soluciones\n",MODOCAPA?"capa modular":"capa actual (c4<k)",sol);}
  return 0;}
