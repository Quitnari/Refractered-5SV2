// Prototipo MODO=0: LEVANTAMIENTO POR ARIDAD sobre la biblioteca (P_LIB), sin cand_fold / cand_suma / cand_bf.
// Biblioteca = piezas ya resueltas ANTES de los acertijos objetivo (8 suma2, 9 diferencia, 10 máx2, 14 prod2, 16 paridad, 18 ordenados2, 3 bucle 1+..+x).
// Operadores generales (no hay uno por acertijo):
//   MAPRED(f1, op2)    : op2 plegado sobre f1(c0), f1(c1), ..., f1(c_{n-1})
//   PARES(f2, op2)     : op2 plegado sobre f2(c0,c1), f2(c1,c2), ..., f2(c_{n-2},c_{n-1})
//   BUCLE(pieza, filtro, polaridad): el bucle de la biblioteca (acc += i) con el cuerpo condicionado por un predicado de la biblioteca
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
typedef int (*F1)(int); typedef int (*F2)(int,int);
static int id1(int x){return x;} static int par1(int x){return x&1;}
static int sum2(int a,int b){return a+b;} static int dif2(int a,int b){return b>a?b-a:0;}
static int max2(int a,int b){return a>b?a:b;} static int mul2(int a,int b){return a*b;}
static int ord2(int a,int b){return !(b<a);}
typedef struct{const char*n;F1 f;int tam;}P1; typedef struct{const char*n;F2 f;int tam;}P2;   // tam = instrucciones estimadas de la pieza
static P1 L1[]={{"id",id1,0},{"paridad",par1,1}};
static P2 L2[]={{"suma2",sum2,1},{"dif2",dif2,3},{"max2",max2,4},{"prod2",mul2,1},{"ord2",ord2,2}};
#define N1 2
#define N2 5
// objetivos
static int t_sum4(const int*c){return c[0]+c[1]+c[2]+c[3];}
static int t_max3(const int*c){int m=c[0];for(int i=1;i<3;i++)if(c[i]>m)m=c[i];return m;}
static int t_imp4(const int*c){int s=0;for(int i=0;i<4;i++)s+=c[i]&1;return s;}
static int t_ord4(const int*c){for(int i=0;i<3;i++)if(c[i+1]<c[i])return 0;return 1;}
static int t_pares(const int*c){int s=0;for(int i=2;i<=c[0];i+=2)s+=i;return s;}
static int t_arit(const int*c){return c[2]+(c[1]-c[0]);}
static int t_geo(const int*c){return c[2]*(c[1]/(c[0]?c[0]:1));}
typedef struct{const char*n;int id,nin;int(*f)(const int*);int maxv;}Obj;
static Obj OBJ[]={{"11 suma de 4",11,4,t_sum4,9},{"12 máximo de 3",12,3,t_max3,9},{"17 impares entre 4",17,4,t_imp4,9},
  {"19 ordenados (4)",19,4,t_ord4,9},{"20 suma de pares hasta x",20,1,t_pares,12},{"13 siguiente aritmética",13,3,t_arit,9},{"15 siguiente geométrica",15,3,t_geo,5}};
// candidato
typedef struct{int kind,a,b,c,d;}Cand;   // kind 0 MAPRED(a=f1,b=op2) 1 PARES(a=f2,b=op2) 2 BUCLE(a=filtro f1,b=polaridad)
static int evalc(const Cand*k,const int*c,int nin){
  if(k->kind==0){int acc=L1[k->a].f(c[0]);for(int i=1;i<nin;i++)acc=L2[k->b].f(acc,L1[k->a].f(c[i]));return acc;}
  if(k->kind==1){if(nin<3)return -1;int acc=L2[k->a].f(c[0],c[1]);for(int i=1;i<nin-1;i++)acc=L2[k->b].f(acc,L2[k->a].f(c[i],c[i+1]));return acc;}
  int acc=0;for(int i=1;i<=c[0];i++){int p=L1[k->a].f(i);if(k->a==0)p=1;  // filtro id = sin filtro
    if(k->a!=0 && k->b)p=!p; if(p)acc+=i;} return acc;}
static int tam(const Cand*k,int nin){
  if(k->kind==0)return nin*(1+L1[k->a].tam)+(nin-1)*L2[k->b].tam+2;
  if(k->kind==1)return (nin-1)*(2+L2[k->a].tam)+(nin-2)*L2[k->b].tam+2;
  return 9+L1[k->a].tam;}                // bucle 1+..+x de la biblioteca (~9) + el predicado
static void nombre(const Cand*k,char*s){
  if(k->kind==0)sprintf(s,"MAPRED(%s, %s)",L1[k->a].n,L2[k->b].n);
  else if(k->kind==1)sprintf(s,"PARES(%s, %s)",L2[k->a].n,L2[k->b].n);
  else sprintf(s,"BUCLE(filtro=%s%s)",L1[k->a].n,k->b?" negado":"");}
static int muestras(const Obj*o,int train,int c[][8],int*y){
  srand(train?5:77);int n=0;
  while(n<(train?60:200)){ for(int i=0;i<o->nin;i++)c[n][i]=rand()%(o->maxv+1);
    if(o->id==19&&(rand()&1))for(int i=0;i<3;i++)if(c[n][i+1]<c[n][i]){int t=c[n][i];c[n][i]=c[n][i+1];c[n][i+1]=t;} // la mitad ordenados
    if(o->id==13){int a=rand()%5,d=rand()%4;c[n][0]=a;c[n][1]=a+d;c[n][2]=a+2*d;}
    if(o->id==15){int a=1+rand()%3,k=1+rand()%3;c[n][0]=a;c[n][1]=a*k;c[n][2]=a*k*k;}
    y[n]=o->f(c[n]);n++;} return n;}
static int ok(const Cand*k,const Obj*o,int c[][8],int*y,int n){for(int i=0;i<n;i++)if(evalc(k,c[i],o->nin)!=y[i])return 0;return 1;}
static int enumera(Cand*out){int n=0;
  for(int a=0;a<N1;a++)for(int b=0;b<N2;b++){out[n++]=(Cand){0,a,b,0,0};}
  for(int a=0;a<N2;a++)for(int b=0;b<N2;b++){out[n++]=(Cand){1,a,b,0,0};}
  for(int a=0;a<N1;a++)for(int b=0;b<2;b++){out[n++]=(Cand){2,a,b,0,0};}
  return n;}
int main(){
  static Cand C[200];int nc=enumera(C);printf("Espacio de candidatos por LEVANTAMIENTO: %d (MAPRED %d + PARES %d + BUCLE %d)\n\n",nc,N1*N2,N2*N2,N1*2);
  static int ctr[300][8],cte[300][8],ytr[300],yte[300];
  for(int oi=0;oi<7;oi++){const Obj*o=&OBJ[oi];int ntr=muestras(o,1,ctr,ytr),nte=muestras(o,0,cte,yte);
    int hallado=0;char s[80];
    for(int i=0;i<nc;i++){ if(C[i].kind==1&&o->nin<3)continue; if(C[i].kind==2&&o->nin!=1)continue; if(C[i].kind!=2&&o->nin==1)continue;
      if(ok(&C[i],o,ctr,ytr,ntr)){int t=ok(&C[i],o,cte,yte,nte);nombre(&C[i],s);
        printf("%-26s RESUELTO tras %3d candidatos: %-32s test %s, ~%d instrucciones %s\n",o->n,i+1,s,t?"OK":"FALLA",tam(&C[i],o->nin),tam(&C[i],o->nin)<=16?"(1 módulo)":"(más de 1 slot)");
        hallado=t;break;}}
    if(!hallado)printf("%-26s sin solución por levantamiento (%d candidatos): hace falta una pieza nueva\n",o->n,nc);}
  // ---- generar_mision con la biblioteca: misiones inventadas por levantamiento, con los filtros del kernel (no constante, no identidad, rango)
  printf("\nMISIONES INVENTADAS componiendo la biblioteca:\n");
  int vistos=0,validos=0,multi=0;static unsigned long long sig[300];
  for(int nin=2;nin<=4;nin++)for(int i=0;i<nc;i++){ if(C[i].kind==2)continue; if(C[i].kind==1&&nin<3)continue; vistos++;
    srand(9);int mx=0,cte_=1,ident=0,first=-2;unsigned long long h=1469598103934665603ULL;int idc[4]={1,1,1,1};
    for(int s=0;s<40;s++){int c[8];for(int j=0;j<nin;j++)c[j]=rand()%10;int y=evalc(&C[i],c,nin);if(y>mx)mx=y;if(first==-2)first=y;else if(y!=first)cte_=0;
      for(int j=0;j<nin;j++)if(y!=c[j])idc[j]=0; h=(h^(unsigned)y)*1099511628211ULL;}
    for(int j=0;j<nin;j++)ident|=idc[j];
    if(cte_||ident||mx>=3000||mx<1)continue; int dup=0;for(int q=0;q<validos;q++)if(sig[q]==(h^(unsigned)nin))dup=1; if(dup)continue;
    sig[validos++]=h^(unsigned)nin; if(tam(&C[i],nin)>16)multi++; }
  printf("  candidatos probados %d, misiones válidas y distintas %d (de ellas %d necesitan más de un slot)\n",vistos,validos,multi);
  return 0;}
