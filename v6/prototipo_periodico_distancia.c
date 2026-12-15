// Prototipo: semáforo PERIÓDICO + SOLO DISTANCIA (línea). c0=|pos-g|, c1=última acción (no cambia al quedarse), c2=reloj (si con reloj), memorias c6 [y c4].
// Rojo cuando (t mod P) < R: moverse en rojo = violación. Tope = ideal + M.
#include <stdio.h>
#include <stdlib.h>
typedef struct{int L,s,g,T;}Ep;
static Ep tr[3000],te[3000];static int ntr,nte;
static int P,R,M,CLK,NMEM; static int src[6],ns; static int mems[2]={6,4};
static int modsrc[3],nmodsrc; static int nbase,ncond,nvals;
static int mk[200],mk2[200],ms[200];
static int cond(int id,const int*c){
  if(id<ns) return c[src[id]]!=0; id-=ns;
  if(id<ns*(ns-1)){int a=id/(ns-1),b=id%(ns-1); if(b>=a)b++; return c[src[a]]<c[src[b]];}
  id-=ns*(ns-1);
  if(id<8*NMEM){int m=id/8,k=id%8+1;return c[mems[m]]<k;}
  id-=8*NMEM; return (c[ms[id]]%mk[id])<mk2[id];}
static int val(int id,const int*c){if(id<ns)return c[src[id]];id-=ns;if(id==0)return 0;if(id==1)return 1;if(id==2)return 2;return !c[1];}
static int upd(int u,int m,const int*c){switch(u){case 0:return c[m];case 1:return c[0];case 2:return c[2];case 3:return c[1];case 4:return c[m]+1;case 5:return c[m]|c[1];case 6:return c[m]|(c[0]==0);default:return c[m]|(c[2]==0);}}
static int nb,I1,I2,A,B_,C,U6,U4;
static int run(const Ep*e){
  int pos=e->s,last=0,c[8]={0};
  for(int t=0;t<e->T;t++){
    c[0]=abs(pos-e->g); c[1]=last; c[2]=CLK?t:0;
    int a; if(cond(I1,c))a=val(A,c); else if(nb==2&&cond(I2,c))a=val(B_,c); else a=val(C,c);
    int n6=upd(U6,6,c),n4=NMEM==2?upd(U4,4,c):0; c[6]=n6;c[4]=n4;
    if(a<2){ if((t%P)<R) return 0; last=a; int np=pos+(a?1:-1); if(np<0||np>=e->L)np=pos; pos=np; }
    if(pos==e->g)return 1;
  } return 0;}
static int all(Ep*s,int n){for(int i=0;i<n;i++)if(!run(&s[i]))return 0;return 1;}
static int ideal(int d){int t=0;while(d>0){if((t%P)>=R)d--;t++;}return t;}
static void gen(Ep*s,int*n,int L0,int L1){*n=0;for(int L=L0;L<=L1;L++)for(int a=0;a<L;a++)for(int g=0;g<L;g++){if(a==g)continue;Ep e={L,a,g,ideal(abs(a-g))+M};s[(*n)++]=e;if(*n>2990)return;}}
int main(int argc,char**argv){
  CLK=atoi(argv[1]);NMEM=atoi(argv[2]);P=atoi(argv[3]);R=atoi(argv[4]);M=atoi(argv[5]);
  ns=0;src[ns++]=0;src[ns++]=1;if(CLK)src[ns++]=2;src[ns++]=6;if(NMEM==2)src[ns++]=4;
  nmodsrc=0;if(CLK)modsrc[nmodsrc++]=2;modsrc[nmodsrc++]=6;if(NMEM==2)modsrc[nmodsrc++]=4;
  int nm=0;for(int q=0;q<nmodsrc;q++)for(int K=2;K<=8;K++)for(int K2=1;K2<K;K2++){ms[nm]=modsrc[q];mk[nm]=K;mk2[nm]=K2;nm++;}
  ncond=ns+ns*(ns-1)+8*NMEM+nm; nvals=ns+4;
  gen(tr,&ntr,6,9);gen(te,&nte,12,14);
  printf("clk=%d mem=%d P=%d R=%d M=%d | conds=%d vals=%d train=%d test=%d\n",CLK,NMEM,P,R,M,ncond,nvals,ntr,nte);
  long cand=0,sol=0;int shown=0;
  for(U6=0;U6<8;U6++)for(U4=0;U4<(NMEM==2?8:1);U4++){
    for(nb=1;nb<=2;nb++)for(I1=0;I1<ncond;I1++)for(A=0;A<nvals;A++)for(C=0;C<nvals;C++){
      if(A==C)continue;
      if(nb==1){cand++;if(all(tr,ntr)){sol++;if(shown<5){shown++;printf(" SOL1 U6=%d U4=%d cond=%d A=%d C=%d test=%s\n",U6,U4,I1,A,C,all(te,nte)?"ok":"FALLA");}}}
      else for(I2=0;I2<ncond;I2++){if(I2==I1)continue;for(B_=0;B_<nvals;B_++){if(B_==A||B_==C)continue;cand++;
        if(all(tr,ntr)){sol++;if(shown<5){shown++;printf(" SOL2 U6=%d U4=%d c1=%d A=%d c2=%d B=%d C=%d test=%s\n",U6,U4,I1,A,I2,B_,C,all(te,nte)?"ok":"FALLA");}}}}
    }}
  printf(" candidatos=%ld soluciones=%ld\n",cand,sol);return 0;}
