// Prototipo del punto 4: composición de programas aprendidos.
// 1) Aprende desde cero (enumeración ascendente con equivalencia observacional) tres programas: T1 línea+solo distancia,
//    T2 semáforo periódico con reloj (sensor de dirección), T3 puerta sin pista (sensores de dirección).
// 2) Para tareas nuevas (A: periódico + solo distancia; B: puerta + solo distancia) NO enumera programas nuevos:
//    sustituye sensores de un programa ya aprendido (Q) por adaptadores sacados de otro (T1: "seguir el gradiente de una distancia"
//    y "estoy en la meta = distancia 0") y fusiona las actualizaciones de memoria rama por rama.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
enum {CH,CONST,Z,LT,MODK,ITE,OR};
typedef struct{int op,k,a,b,c,sz;}N;
static N *nd; static int nn=0;
static int mk(int op,int k,int a,int b,int c){N n={op,k,a,b,c,1};
  if(op==Z||op==MODK)n.sz=1+nd[a].sz; else if(op==LT||op==OR)n.sz=1+nd[a].sz+nd[b].sz; else if(op==ITE)n.sz=1+nd[a].sz+nd[b].sz+nd[c].sz;
  nd[nn]=n;return nn++;}
static int ev(int e,const int*c){N*n=&nd[e];switch(n->op){case CH:return c[n->k];case CONST:return n->k;case Z:return ev(n->a,c)==0;
 case LT:return (unsigned)ev(n->a,c)<(unsigned)ev(n->b,c);case MODK:return ev(n->a,c)%n->k;case ITE:return ev(n->a,c)?ev(n->b,c):ev(n->c,c);
 default:return ev(n->a,c)|ev(n->b,c);}}
static void pr(int e){N*n=&nd[e];switch(n->op){case CH:printf("c%d",n->k);break;case CONST:printf("%d",n->k);break;
 case Z:printf("(");pr(n->a);printf("==0)");break;case LT:printf("(");pr(n->a);printf("<");pr(n->b);printf(")");break;
 case MODK:printf("(");pr(n->a);printf(" mod %d)",n->k);break;case ITE:printf("(");pr(n->a);printf(" ? ");pr(n->b);printf(" : ");pr(n->c);printf(")");break;
 default:printf("(");pr(n->a);printf("|");pr(n->b);printf(")");}}
static int sub(int e,const int*m){N*n=&nd[e];switch(n->op){case CH:return (n->k<8&&m[n->k]>=0)?m[n->k]:e;case CONST:return e;
 case Z:return mk(Z,0,sub(n->a,m),0,0);case MODK:return mk(MODK,n->k,sub(n->a,m),0,0);case LT:return mk(LT,0,sub(n->a,m),sub(n->b,m),0);
 case OR:return mk(OR,0,sub(n->a,m),sub(n->b,m),0);default:return mk(ITE,0,sub(n->a,m),sub(n->b,m),sub(n->c,m));}}
static int usa(int e,int k){N*n=&nd[e];switch(n->op){case CH:return n->k==k;case CONST:return 0;case Z:case MODK:return usa(n->a,k);
 case LT:case OR:return usa(n->a,k)||usa(n->b,k);default:return usa(n->a,k)||usa(n->b,k)||usa(n->c,k);}}
// ---------------- entornos
static int LAST0=0,ALLOWSTB=0;
typedef struct{int L,s,g,B,T;}Ep;
typedef struct{int tipo,P,R,M;}Tarea; // tipo 1 T1, 2 T2, 3 T3, 4 A, 5 B
typedef struct{int pol,upd[8];}Prog;
static int ideal_per(int d,int P,int R){int t=0;while(d>0){if((t%P)>=R)d--;t++;}return t;}
static int run(const Tarea*tk,const Ep*e,const Prog*p){
  int pos=e->s,open=0,last=0,c[8]={0},D=e->L/2;
  for(int t=0;t<e->T;t++){
    memset(c,0,sizeof c); // las memorias se conservan aparte
    return 0;}
  return 0;}
static int run2(const Tarea*tk,const Ep*e,const Prog*p){
  int pos=e->s,open=0,last=LAST0,D=e->L/2; int mem[8]={0}; int c[8];
  for(int t=0;t<e->T;t++){
    for(int i=0;i<8;i++)c[i]=mem[i];
    switch(tk->tipo){
     case 1: c[0]=abs(pos-e->g);c[1]=last;c[2]=0;break;
     case 2: c[0]=pos<e->g;c[1]=0;c[2]=t;break;
     case 3: c[1]=(pos==e->B);c[2]=pos<e->g;c[0]=pos<e->B;break;
     case 4: c[0]=abs(pos-e->g);c[1]=last;c[2]=t;break;
     default:c[0]=abs(pos-e->B);c[1]=last;c[2]=abs(pos-e->g);break;}
    int a=ev(p->pol,c); c[7]=a;
    int nm[8];for(int i=0;i<8;i++)nm[i]=(p->upd[i]>=0)?ev(p->upd[i],c):mem[i];
    for(int i=0;i<8;i++)mem[i]=nm[i];
    if(a<2){ if((tk->tipo==2||tk->tipo==4)&&(t%tk->P)<tk->R)return 0; last=a; int np=pos+(a?1:-1);
      if(np<0||np>=e->L)np=pos; if((tk->tipo==3||tk->tipo==5)&&np==D&&!open)np=pos; pos=np;}
    else if((tk->tipo==3||tk->tipo==5)&&pos==e->B)open=1;
    if(pos==e->g)return 1;}
  return 0;}
static Ep tr[6][4000],te[6][4000];static int ntr[6],nte[6];
static void gen(int tipo,Tarea*tk){
  for(int pass=0;pass<2;pass++){Ep*s=pass?te[tipo]:tr[tipo];int*n=pass?&nte[tipo]:&ntr[tipo];*n=0;
    int L0=pass?15:9,L1=pass?17:13; if(tipo==1||tipo==2||tipo==4){L0=pass?12:6;L1=pass?14:9;}
    for(int L=L0;L<=L1;L++){int D=L/2;
      if(tipo==3||tipo==5){for(int st=0;st<D;st++)for(int g=D+1;g<L;g++)for(int B=0;B<D;B++){if(st==B&&!ALLOWSTB)continue;Ep e={L,st,g,B,0};
          int d1=abs(st-B),d2=abs(B-g);e.T=d1+1+d2+tk->M;s[(*n)++]=e;if(*n>3990)goto next;}}
      else for(int a=0;a<L;a++)for(int g=0;g<L;g++){if(a==g)continue;Ep e={L,a,g,0,0};int d=abs(a-g);
          e.T=(tipo==2||tipo==4)?ideal_per(d,tk->P,tk->R)+tk->M:d+tk->M;s[(*n)++]=e;if(*n>3990)goto next;}}
    next:;}}
static int allep(const Tarea*tk,Ep*s,int n,const Prog*p){for(int i=0;i<n;i++)if(!run2(tk,&s[i],p))return 0;return 1;}
// ---------------- enumeración ascendente con equivalencia observacional
#define NS 128
typedef struct{int e;int8_t v[NS];}Ex;
static Ex *pool; static int np_=0; static int sz_ini[16];
static int samp[NS][8];
static uint64_t *hs; static uint64_t HM;
static uint64_t hsig(const int8_t*v){uint64_t h=1469598103934665603ULL;for(int i=0;i<NS;i++){h^=(uint8_t)v[i];h*=1099511628211ULL;}return h|1;}
static int ins(int e){int8_t v[NS];for(int i=0;i<NS;i++){int x=ev(e,samp[i]);if(x>100)x=100;if(x<-100)x=-100;v[i]=(int8_t)x;}
  uint64_t h=hsig(v);uint64_t i=h&HM;while(hs[i]){if(hs[i]==h)return 0;i=(i+1)&HM;}hs[i]=h;pool[np_].e=e;memcpy(pool[np_].v,v,NS);np_++;return 1;}
static void enumerar(int maxs){
  for(int i=0;i<NS;i++){int c0=rand()%13;samp[i][0]=c0;samp[i][1]=rand()%2;samp[i][2]=rand()%30;samp[i][4]=rand()%3;
    int r=rand()%12;samp[i][6]=(r<2)?c0:(r<3)?c0+1:(r<4&&c0>0)?c0-1:(r<7)?0:(r<9)?1:rand()%13;samp[i][3]=samp[i][5]=samp[i][7]=0;}
  int chs[]={0,1,2,4,6};sz_ini[1]=0;
  for(int i=0;i<5;i++)ins(mk(CH,chs[i],0,0,0));for(int k=0;k<3;k++)ins(mk(CONST,k,0,0,0));
  sz_ini[2]=np_;
  for(int s=2;s<=maxs;s++){
    int cnt_before=np_; // los de tamaño s se agregan al final; sz_ini[s] marca el comienzo
    // unarios
    for(int i=sz_ini[s-1];i<sz_ini[s];i++){int e=pool[i].e;ins(mk(Z,0,e,0,0));
      if(nd[e].op==CH&&nd[e].sz==1&&s==2)for(int K=2;K<=8;K++)ins(mk(MODK,K,e,0,0));}
    // binarios y ITE: recorren combinaciones de tamaños
    for(int sa=1;sa<s-1;sa++){int sb=s-1-sa;if(sb<1)continue;
      for(int i=sz_ini[sa];i<sz_ini[sa+1];i++)for(int j=sz_ini[sb];j<sz_ini[sb+1];j++){int a=pool[i].e,b=pool[j].e;
        ins(mk(LT,0,a,b,0)); if(i<j)ins(mk(OR,0,a,b,0));}}
    for(int sa=1;sa<=s-3;sa++)for(int sb=1;sa+sb<=s-2;sb++){int sc=s-1-sa-sb;
      for(int i=sz_ini[sa];i<sz_ini[sa+1];i++)for(int j=sz_ini[sb];j<sz_ini[sb+1];j++)for(int k=sz_ini[sc];k<sz_ini[sc+1];k++){
        if(j==k)continue;ins(mk(ITE,0,pool[i].e,pool[j].e,pool[k].e));}}
    sz_ini[s+1]=np_;(void)cnt_before;
    fprintf(stderr,"  tamaño %d: %d expresiones distintas (acumulado %d)\n",s,sz_ini[s+1]-sz_ini[s],np_);}
}
int main(int argc,char**argv){
  int MAXS=argc>1?atoi(argv[1]):7; srand(7);
  nd=malloc(sizeof(N)*40000000);pool=malloc(sizeof(Ex)*6000000);HM=(1ULL<<24)-1;hs=calloc(HM+1,8);
  if(getenv("LAST0"))LAST0=atoi(getenv("LAST0")); if(getenv("ALLOWSTB"))ALLOWSTB=atoi(getenv("ALLOWSTB"));
  int MA=getenv("MA")?atoi(getenv("MA")):6, MB=getenv("MB")?atoi(getenv("MB")):12;
  Tarea tk[6]={{0},{1,0,0,3},{2,3,1,0},{3,0,0,2},{4,3,1,MA},{5,0,0,MB}};
  for(int t=1;t<=5;t++)gen(t,&tk[t]);
  printf("episodios train/test: T1 %d/%d T2 %d/%d T3 %d/%d A %d/%d B %d/%d\n",ntr[1],nte[1],ntr[2],nte[2],ntr[3],nte[3],ntr[4],nte[4],ntr[5],nte[5]);
  if(getenv("REGLA")){
    int c0=mk(CH,0,0,0,0),c1=mk(CH,1,0,0,0),c2=mk(CH,2,0,0,0),c4=mk(CH,4,0,0,0),c6=mk(CH,6,0,0,0),c7=mk(CH,7,0,0,0),k2=mk(CONST,2,0,0,0);
    int vars=atoi(getenv("REGLA"));
    for(int dest=4;dest<=5;dest++){Prog q;for(int i=0;i<8;i++)q.upd[i]=-1;
      if(dest==4){ int t1=(vars==0)?mk(ITE,0,mk(LT,0,c0,c6,0),c1,mk(Z,0,c1,0,0)):mk(ITE,0,c1,mk(LT,0,c0,c6,0),mk(Z,0,c6,0,0));
        q.pol=mk(ITE,0,mk(MODK,3,c2,0,0),t1,k2); q.upd[6]=mk(ITE,0,mk(LT,0,c7,k2,0),c0,c6);}
      else { int d=mk(ITE,0,c6,c2,c0); int t1=(vars==0)?mk(ITE,0,mk(LT,0,d,c4,0),c1,mk(Z,0,c1,0,0)):mk(ITE,0,c1,mk(LT,0,d,c4,0),mk(Z,0,c4,0,0));
        int press=mk(ITE,0,c6,mk(CONST,0,0,0,0),mk(Z,0,c0,0,0));
        q.pol=mk(ITE,0,press,k2,t1); q.upd[4]=mk(ITE,0,mk(LT,0,c7,k2,0),d,c4); q.upd[6]=mk(OR,0,c6,mk(Z,0,c0,0,0),0);}
      printf("%s variante %d: train %d/%d  test %d/%d\n",dest==4?"A":"B",vars,0,0,0,0);
      int tp=0,tt=0;for(int i=0;i<ntr[dest];i++)tp+=run2(&tk[dest],&tr[dest][i],&q);for(int i=0;i<nte[dest];i++)tt+=run2(&tk[dest],&te[dest][i],&q);
      printf("   train %d/%d  test %d/%d\n",tp,ntr[dest],tt,nte[dest]);}
    return 0;}
  enumerar(MAXS);
  int nbase=nn; (void)nbase;
  if(argc>2){Prog q;for(int i=0;i<8;i++)q.upd[i]=-1;
    int c6=mk(CH,6,0,0,0),c1=mk(CH,1,0,0,0),c2=mk(CH,2,0,0,0),c0=mk(CH,0,0,0,0),k2=mk(CONST,2,0,0,0);
    q.pol=mk(ITE,0,c6,c2,mk(ITE,0,c1,k2,c0));q.upd[6]=mk(OR,0,c6,c1,0);
    int bad=0;for(int i=0;i<ntr[3]&&bad<4;i++)if(!run2(&tk[3],&tr[3][i],&q)){bad++;printf("falla L=%d s=%d g=%d B=%d T=%d\n",tr[3][i].L,tr[3][i].s,tr[3][i].g,tr[3][i].B,tr[3][i].T);}
    printf("manual T3 pasa train: %d\n",allep(&tk[3],tr[3],ntr[3],&q));}
  static Prog solv[4][80]; int nsol[4]={0}; long primero[4]={0};
  for(int t=1;t<=3;t++){
    long cand=0; Prog p; for(int i=0;i<8;i++)p.upd[i]=-1;
    int nu=sz_ini[4];
    for(int ip=0;ip<sz_ini[MAXS+1];ip++){p.pol=pool[ip].e;
      int rango=(t==2)?1:nu+1;
      for(int iu=0;iu<rango;iu++){p.upd[6]=(t==2||iu==nu)?-1:pool[iu].e; cand++;
        if(allep(&tk[t],tr[t],ntr[t],&p)&&allep(&tk[t],te[t],nte[t],&p)){ if(nsol[t]==0)primero[t]=cand; if(nsol[t]<80)solv[t][nsol[t]++]=p;}}}
    printf("T%d aprendida desde cero: %s; primera solución tras %ld candidatos (se revisaron %ld; %d variantes guardadas)\n",t,nsol[t]?"SÍ":"NO",primero[t],cand,nsol[t]);
    if(nsol[t]){printf("   política: ");pr(solv[t][0].pol);printf("   c6 := ");if(solv[t][0].upd[6]>=0)pr(solv[t][0].upd[6]);else printf("(sin cambio)");printf("\n");}
  }
  if(!(nsol[1]&&nsol[2]&&nsol[3])){printf("faltan programas base\n");return 1;}
  for(int dest=4;dest<=5;dest++){
    int Qi=(dest==4)?2:3; int mfresh=(dest==4)?6:4;
    printf("\nTarea %s: composición de variantes de T%d con adaptadores de variantes de T1\n",dest==4?"A (periódico + solo distancia, con reloj)":"B (puerta + solo distancia)",Qi);
    long cand=0;int ok=0;
    for(int vq=0;vq<nsol[Qi]&&!ok;vq++)for(int v1=0;v1<nsol[1]&&!ok;v1++){
    const Prog*Q=&solv[Qi][vq]; const Prog*P1=&solv[1][v1];
    int usados[3];for(int k=0;k<3;k++)usados[k]=usa(Q->pol,k)||(Q->upd[6]>=0&&usa(Q->upd[6],k));
    int ch[3];
    for(ch[0]=0;ch[0]<(usados[0]?5:1)&&!ok;ch[0]++)for(ch[1]=0;ch[1]<(usados[1]?5:1)&&!ok;ch[1]++)for(ch[2]=0;ch[2]<(usados[2]?5:1)&&!ok;ch[2]++){
      int sg[8];for(int i=0;i<8;i++)sg[i]=-1;
      int upd_i[3];
      for(int k=0;k<3;k++){int a=ch[k];if(a==0)continue;int X=(a==1||a==3)?0:2;
        if(a<=2){int m[8];for(int i=0;i<8;i++)m[i]=-1;m[0]=mk(CH,X,0,0,0);m[6]=mk(CH,mfresh,0,0,0);
          sg[k]=sub(P1->pol,m); upd_i[k]=sub(P1->upd[6],m);}
        else {int cx=mk(CH,X,0,0,0);sg[k]=mk(Z,0,cx,0,0);upd_i[k]=-1;}}
      Prog c;for(int i=0;i<8;i++)c.upd[i]=-1;
      c.pol=sub(Q->pol,sg); if(Q->upd[6]>=0)c.upd[6]=sub(Q->upd[6],sg);
      int keep=mk(CH,mfresh,0,0,0);
      int rec(int e){N n=nd[e]; if(n.op==ITE)return mk(ITE,0,sub(n.a,sg),rec(n.b),rec(n.c));
        if(n.op==CH&&n.k<3&&ch[n.k]>=1&&ch[n.k]<=2)return upd_i[n.k]; return keep;}
      int hayg=(ch[0]>=1&&ch[0]<=2)||(ch[1]>=1&&ch[1]<=2)||(ch[2]>=1&&ch[2]<=2);
      if(hayg)c.upd[mfresh]=rec(Q->pol);
      cand++;
      if(allep(&tk[dest],tr[dest],ntr[dest],&c)){int t2=allep(&tk[dest],te[dest],nte[dest],&c);
        printf("  candidato %ld (variantes Q#%d P1#%d): entrena OK, prueba %s\n    política: ",cand,vq,v1,t2?"OK":"FALLA");pr(c.pol);printf("\n");
        for(int i=0;i<8;i++)if(c.upd[i]>=0){printf("    c%d := ",i);pr(c.upd[i]);printf("\n");}
        if(t2)ok=1;}}}
    printf("  candidatos evaluados: %ld  -> %s\n",cand,ok?"RESUELTA":"sin solución");
  }
  return 0;}
