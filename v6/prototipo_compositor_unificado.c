// Prototipo v4: compositor UNIFICADO. No hay rutas por caso (A, B, ...): el compositor recibe un DESCRIPTOR de la tarea
// (rol de cada canal sensor + rasgos) y arma la cadena con una biblioteca de bloques aprendidos:
//   G  gradiente de distancia con memoria (variantes de la base de la caché)   P  pulsar el botón + bandera de puerta abierta
//   M  multiplexor c5 = bandera ? distancia a la meta : distancia al botón     S  señal de parada: capa de reloj (c mod K)<K2  o  contador c<N
//   U  guarda del actualizador: la memoria solo se actualiza si la acción es un movimiento (c7 < 2)
// Cada bloque pide canales sensores (por ROL) y memorias persistentes; si el contrato no alcanza, el compositor lo dice.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
enum {R_DGOAL=1,R_DBTN,R_LAST,R_CLOCK};          // roles de los canales sensores
enum {ST_NONE=0,ST_CLOCK,ST_COUNT};               // fuente de la señal de parada
typedef struct{ int nsens, nmem; int mem[4]; } Contrato;          // sensores disponibles / memorias persistentes
typedef struct{ const char*nombre; int role[4]; int door; int stop; } Descriptor;
typedef struct{ int canal_dg,canal_db,canal_last,canal_clk; int door,stop,K,K2,N,var; int md,mf,mc; } Cadena;
// ---------------- entorno
typedef struct{int L,s,g,B,T;}Ep;
typedef struct{int tipo,P,R,N,M;}Tarea;           // tipo: 0 A, 1 B, 2 D (estático+puerta), 3 E (periódico+puerta)
static int ideal_per(int d,int P,int R,int t0){int t=t0;while(d>0){if((t%P)>=R)d--;t++;}return t;}
static int rojo(const Tarea*k,int t){ if(k->tipo==0||k->tipo==3)return (t%k->P)<k->R; if(k->tipo==2)return t<k->N; return 0;}
static int run(const Tarea*k,const Ep*e,const Cadena*c){
  int pos=e->s,open=0,last=1,D=e->L/2,mem[8]={0},sens[4];
  for(int t=0;t<e->T;t++){
    if(pos==e->g)return 1;
    int dg=abs(pos-e->g),db=abs(pos-e->B);
    int has_door=(k->tipo>=1);
    int roles[4]={0};  // el entorno escribe cada sensor según el rol que le TOCA a ese canal (lo fija el descriptor)
    sens[0]=sens[1]=sens[2]=sens[3]=0;
    extern int ROLE_OF[4];
    for(int ch=0;ch<4;ch++){int r=ROLE_OF[ch]; sens[ch]= r==R_DGOAL?dg: r==R_DBTN?db: r==R_LAST?last: r==R_CLOCK?t:0;}
    // --- cadena
    int stopsig=0;
    if(c->stop==ST_CLOCK) stopsig=(sens[c->canal_clk]%c->K)<c->K2;
    else if(c->stop==ST_COUNT){ stopsig=mem[c->mc]<c->N; mem[c->mc]++; }
    int X,lastv=sens[c->canal_last];
    if(c->door) X=mem[c->mf]?sens[c->canal_dg]:sens[c->canal_db]; else X=sens[c->canal_dg];
    int a;
    if(X<mem[c->md]) a=lastv; else a= c->var==0 ? !lastv : (c->var==1 ? 0 : 1);
    if(c->door && !mem[c->mf] && sens[c->canal_db]==0) a=2;
    if(stopsig) a|=2;
    if(a<2){ mem[c->md]=X; }
    if(c->door) mem[c->mf]|=(sens[c->canal_db]==0);
    if(a<2){ if(rojo(k,t))return 0; int np=pos+(a?1:-1); if(np<0||np>=e->L)np=pos; if(has_door&&np==D&&!open)np=pos; pos=np; last=a; }
    else if(has_door&&pos==e->B)open=1;
  }
  return pos==e->g;
}
static Ep tr[4000],te[4000]; static int ntr,nte;
static void gen(const Tarea*k,int test){
  Ep*s=test?te:tr;int*n=test?&nte:&ntr;*n=0;int door=(k->tipo>=1);
  int L0=door?(test?15:9):(test?12:6),L1=door?(test?17:13):(test?14:9);
  for(int L=L0;L<=L1;L+=(door?2:1)){int D=L/2;
    if(door){ for(int side=0;side<2;side++)for(int st=0;st<D;st++)for(int g=D+1;g<L;g++)for(int B=0;B<D;B++){
        int ss=side?L-1-st:st,gg=side?L-1-g:g,bb=side?L-1-B:B; Ep e={L,ss,gg,bb,0};
        int d1=abs(st-B),d2=abs(B-g)+0;
        int base; if(k->tipo==1)base=d1+1+d2+k->M;
        else if(k->tipo==2)base=k->N+d1+1+d2+k->M;
        else { base=ideal_per(d1,k->P,k->R,0)+1; base=ideal_per(d2,k->P,k->R,base)+k->M; }
        e.T=base; if(*n<3990)s[(*n)++]=e; } }
    else for(int a=0;a<L;a++)for(int g=0;g<L;g++){ if(a==g)continue; Ep e={L,a,g,0,0};
        e.T=ideal_per(abs(a-g)+2,k->P,k->R,0)+k->M; if(*n<3990)s[(*n)++]=e; }
  }}
static int todos(const Tarea*k,Ep*s,int n,const Cadena*c){for(int i=0;i<n;i++)if(!run(k,&s[i],c))return 0;return 1;}
// ---------------- el compositor (único para todas las tareas)
int ROLE_OF[4];
static int canal_de(const Descriptor*d,int nsens,int rol){for(int ch=0;ch<nsens;ch++)if(d->role[ch]==rol)return ch;return -1;}
static long compuesto(const Tarea*k,const Descriptor*d,const Contrato*ct,int verbose){
  Cadena c; memset(&c,0,sizeof c);
  c.canal_dg=canal_de(d,ct->nsens,R_DGOAL); c.canal_db=canal_de(d,ct->nsens,R_DBTN);
  c.canal_last=canal_de(d,ct->nsens,R_LAST); c.canal_clk=canal_de(d,ct->nsens,R_CLOCK);
  c.door=d->door; c.stop=d->stop;
  // 1) ¿cada bloque encuentra sus roles en los canales del contrato?
  if(c.canal_dg<0||c.canal_last<0||(c.door&&c.canal_db<0)||(c.stop==ST_CLOCK&&c.canal_clk<0)){
    printf("  %-34s NO CABE: faltan canales sensores para los roles (contrato con %d sensores)\n",d->nombre,ct->nsens);return 0;}
  // 2) memorias: gradiente 1, bandera de puerta 1, contador 1
  int need=1+(c.door?1:0)+(c.stop==ST_COUNT?1:0);
  if(need>ct->nmem){ printf("  %-34s NO CABE: necesita %d memorias persistentes y el contrato da %d\n",d->nombre,need,ct->nmem);return 0;}
  int u=0; c.md=ct->mem[u++]; if(c.door)c.mf=ct->mem[u++]; if(c.stop==ST_COUNT)c.mc=ct->mem[u++];
  for(int ch=0;ch<4;ch++)ROLE_OF[ch]=ch<ct->nsens?d->role[ch]:0;
  gen(k,0);gen(k,1);
  long cand=0;int ok=0;
  int nK = c.stop==ST_CLOCK?7:1, nN = c.stop==ST_COUNT?8:1;
  for(c.var=0;c.var<3&&!ok;c.var++)for(int ik=0;ik<nK&&!ok;ik++){int K=c.stop==ST_CLOCK?ik+2:1;
    for(c.K2=(c.stop==ST_CLOCK?1:0);c.K2<=(c.stop==ST_CLOCK?K-1:0)&&!ok;c.K2++)
    for(c.N=(c.stop==ST_COUNT?1:0);c.N<=(c.stop==ST_COUNT?8:0)&&!ok;c.N++){ c.K=K; cand++;
      if(todos(k,tr,ntr,&c)){ int t2=todos(k,te,nte,&c);
        printf("  %-34s RESUELTA tras %ld candidatos (train %d ep, test %d ep: %s)  variante T1=%d K=%d K2=%d N=%d\n",d->nombre,cand,ntr,nte,t2?"OK":"FALLA",c.var,c.K,c.K2,c.N);
        if(t2)ok=1; } } }
  if(!ok)printf("  %-34s sin solución en %ld candidatos\n",d->nombre,cand);
  return ok?cand:-cand;
}
int main(){
  Contrato v3={3,2,{4,6,0,0}}, v4={4,3,{4,6,1,0}};   // v4 hipotético: un sensor más (c3 = reloj) y una memoria más
  Descriptor DA={"A periódico+distancia (reloj)",{R_DGOAL,R_LAST,R_CLOCK,0},0,ST_CLOCK};
  Descriptor DB={"B puerta+distancia",{R_DBTN,R_LAST,R_DGOAL,0},1,ST_NONE};
  Descriptor DD={"D semáforo estático+puerta+dist.",{R_DBTN,R_LAST,R_DGOAL,0},1,ST_COUNT};
  Descriptor DE={"E periódico+puerta+distancia",{R_DBTN,R_LAST,R_DGOAL,R_CLOCK},1,ST_CLOCK};
  Tarea tA={0,3,1,0,3}, tB={1,0,0,0,4}, tD={2,0,0,3,4}, tE={3,3,1,0,8};
  const char*nom[2]={"CONTRATO v3 (3 sensores, 2 memorias)","CONTRATO v4 hipotético (4 sensores, 3 memorias)"};
  for(int v=0;v<2;v++){ const Contrato*ct=v?&v4:&v3; printf("%s\n",nom[v]);
    compuesto(&tA,&DA,ct,0); compuesto(&tB,&DB,ct,0); compuesto(&tD,&DD,ct,0); compuesto(&tE,&DE,ct,0); }
  // barrido de parámetros (contrato v4): el compositor tiene que ENCONTRAR K,K2,N, no traerlos
  printf("BARRIDO (contrato v4)\n"); int PR[][2]={{2,1},{4,2},{5,1},{6,3},{8,4}}; int ok1=0,ok2=0,ok3=0,n1=0,n2=0,n3=0; long c1=0,c2=0,c3=0;
  for(int i=0;i<5;i++){ Tarea a={0,PR[i][0],PR[i][1],0,PR[i][0]*2}; long r=compuesto(&a,&DA,&v4,0); n1++; if(r>0){ok1++;c1+=r;}
                         Tarea e={3,PR[i][0],PR[i][1],0,PR[i][0]*3+4}; r=compuesto(&e,&DE,&v4,0); n2++; if(r>0){ok2++;c2+=r;} }
  for(int N=1;N<=8;N+=2){ Tarea d={2,0,0,N,4}; long r=compuesto(&d,&DD,&v4,0); n3++; if(r>0){ok3++;c3+=r;} }
  printf("A %d/%d (candidatos medios %ld)  E %d/%d (%ld)  D %d/%d (%ld)\n",ok1,n1,ok1?c1/ok1:0,ok2,n2,ok2?c2/ok2:0,ok3,n3,ok3?c3/ok3:0);
  return 0;}
