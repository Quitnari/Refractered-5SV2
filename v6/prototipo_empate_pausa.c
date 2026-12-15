#include <stdio.h>
#include <stdlib.h>
static int P,R;
static int ideal(int d){int t=0;while(d>0){if((t%P)>=R)d--;t++;}return t;}
// variante 0: c6=c0 siempre (empate tras la pausa invierte); variante 1: c6 solo se actualiza si no es rojo (ideal, NO expresable hoy)
static int run(int L,int s,int g,int T,int var,int*turns){
  int pos=s,last=0,c6=0;
  for(int t=0;t<T;t++){int c0=abs(pos-g);int red=(t%P)<R;int a=red?2:((c0<c6)?last:!last);
    int n6=c0; if(var==1&&red) n6=c6;
    c6=n6; if(a<2){if(red)return 0;last=a;int np=pos+(a?1:-1);if(np<0||np>=L)np=pos;pos=np;}
    if(pos==g){*turns=t+1;return 1;}} return 0;}
int main(int argc,char**argv){P=atoi(argv[1]);R=atoi(argv[2]);
  for(int var=0;var<2;var++)for(int M=0;M<=12;M+=6){int ok=0,n=0,viol=0;
    for(int L=6;L<=9;L++)for(int s=0;s<L;s++)for(int g=0;g<L;g++){if(s==g)continue;n++;int tt;ok+=run(L,s,g,ideal(abs(s-g))+M,var,&tt);}
    printf("P=%d R=%d variante=%d margen=%d: %d/%d\n",P,R,var,M,ok,n);}
  return 0;}
