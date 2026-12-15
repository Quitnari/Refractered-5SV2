// Prototipo: descubrimiento de operadores por "estencilas". Un operador = (estencila, f, combinador).
// Estencila = qué tuplas de entradas se le dan a la pieza f; el combinador pliega los términos.
// Los 3 operadores del kernel son 2 estencilas (SINGLE, ADJ); aquí se enumeran 6 y se mide qué más resuelven.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
typedef int (*F2)(int,int);
static int p_add(int a,int b){return a+b;} static int p_sub(int a,int b){return a-b;}
static int p_mul(int a,int b){return a*b;} static int p_max(int a,int b){return a>b?a:b;}
static int p_lt(int a,int b){return a<b;}  static int p_le(int a,int b){return !(b<a);}
static int p_eq(int a,int b){return a==b;} static int p_neq(int a,int b){return a!=b;}
static int u_id(int a,int b){(void)b;return a;} static int u_par(int a,int b){(void)b;return a&1;}
typedef struct{const char*n;F2 f;int cost;}Piece; // cost = instrucciones por término (LD,LD,OP[,extra])
static Piece BIN[]={{"suma",p_add,3},{"resta",p_sub,3},{"prod",p_mul,3},{"max",p_max,6},{"menor",p_lt,3},{"menorIgual",p_le,4},{"igual",p_eq,3},{"distinto",p_neq,4}};
static Piece UNA[]={{"id",u_id,1},{"paridad",u_par,2}};
static Piece COMB[]={{"suma",p_add,1},{"prod",p_mul,1},{"max",p_max,4}};
#define NB 8
#define NU 2
#define NC 3
static const char*SN[]={"SINGLE","ADJ","SKIP2","FIRST","LAST","ALLPAIRS"};
// términos de una estencila
static int terms(int s,int n,int t[][2]){int k=0,i,j;
 switch(s){case 0:for(i=0;i<n;i++){t[k][0]=i;t[k][1]=i;k++;}break;
 case 1:for(i=0;i+1<n;i++){t[k][0]=i;t[k][1]=i+1;k++;}break;
 case 2:for(i=0;i+2<n;i++){t[k][0]=i;t[k][1]=i+2;k++;}break;
 case 3:for(i=1;i<n;i++){t[k][0]=0;t[k][1]=i;k++;}break;
 case 4:for(i=0;i+1<n;i++){t[k][0]=i;t[k][1]=n-1;k++;}break;
 case 5:for(i=0;i<n;i++)for(j=i+1;j<n;j++){t[k][0]=i;t[k][1]=j;k++;}break;}
 return k;}
static int ev(int s,F2 f,int swap,F2 c,const int*x,int n){int t[16][2],k=terms(s,n,t),acc=0;
 for(int i=0;i<k;i++){int a=x[t[i][0]],b=x[t[i][1]];if(swap){int q=a;a=b;b=q;}int v=f(a,b);acc=i?c(acc,v):v;}return acc;}
// misiones
typedef struct{const char*n;int nin;int base;int(*g)(const int*,int);}Mis;
static int m_sorted(const int*x,int n){for(int i=0;i+1<n;i++)if(x[i]>x[i+1])return 0;return 1;}
static int m_sum(const int*x,int n){int s=0;for(int i=0;i<n;i++)s+=x[i];return s;}
static int m_eqfirst(const int*x,int n){for(int i=1;i<n;i++)if(x[i]!=x[0])return 0;return 1;}
static int m_distinct(const int*x,int n){for(int i=0;i<n;i++)for(int j=i+1;j<n;j++)if(x[i]==x[j])return 0;return 1;}
static int m_lelast(const int*x,int n){for(int i=0;i+1<n;i++)if(x[i]>x[n-1])return 0;return 1;}
static int m_gtfirst(const int*x,int n){int c=0;for(int i=1;i<n;i++)c+=x[i]>x[0];return c;}
static int m_skip2(const int*x,int n){for(int i=0;i+2<n;i++)if(x[i]>x[i+2])return 0;return 1;}
static int m_maxadj(const int*x,int n){int m=0;for(int i=0;i+1<n;i++){int v=x[i]+x[i+1];if(v>m)m=v;}return m;}
static int m_oddcnt(const int*x,int n){int c=0;for(int i=0;i<n;i++)c+=x[i]&1;return c;}
static Mis MS[]={{"ordenados de 4 (ya cubierto)",4,1,m_sorted},{"suma de 4 (ya cubierto)",4,1,m_sum},{"impares entre 4 (ya cubierto)",4,1,m_oddcnt},
 {"mayor suma de vecinos (4)",4,1,m_maxadj},
 {"todos iguales al primero (4)",4,0,m_eqfirst},{"sin repetidos (3)",3,0,m_distinct},{"ninguno supera al ultimo (4)",4,0,m_lelast},
 {"cuantos superan al primero (4)",4,0,m_gtfirst},{"c0<=c2 y c1<=c3 (4)",4,0,m_skip2}};
int main(void){srand(7);
 printf("%-34s %-9s %-8s %-10s %-10s %5s %5s %s\n","mision","operador","estencila","pieza","combina","cand","instr","entra(<=16)");
 for(unsigned m=0;m<sizeof MS/sizeof MS[0];m++){Mis*M=&MS[m];int n=M->nin;
  int X[260][4],Y[260];for(int k=0;k<260;k++){int sw=k<60?10:(k%2?3:10);for(int i=0;i<n;i++)X[k][i]=rand()%sw;Y[k]=M->g(X[k],n);
   if(k%3==0&&(M->g==m_sorted||M->g==m_skip2)){int t[4];for(int i=0;i<n;i++)t[i]=rand()%10;for(int a=0;a<n;a++)for(int b=a+1;b<n;b++)if(t[b]<t[a]){int q=t[a];t[a]=t[b];t[b]=q;}for(int i=0;i<n;i++)X[k][i]=t[i];Y[k]=M->g(X[k],n);}
   if(k%4==1&&M->g==m_eqfirst){for(int i=1;i<n;i++)X[k][i]=X[k][0];Y[k]=1;}
   if(k%4==1&&M->g==m_distinct){for(int i=0;i<n;i++)X[k][i]=(i*3+k)%10;Y[k]=M->g(X[k],n);}
  }
  long cand=0;int found=0,fs=0;const char*fn="",*cn="";int fsw=0,cost=0,nt=0;
  for(int lim=0;lim<2&&!found;lim++){ // lim 0: solo los 2 operadores del kernel (SINGLE, ADJ); lim 1: las 6 estencilas
   for(int s=0;s<6&&!found;s++){ if(lim==0&&s>1)continue; if(lim==1&&s<2)continue;
    int t[16][2];nt=terms(s,n,t);
    int nf=(s==0)?NU:NB;
    for(int fi=0;fi<nf&&!found;fi++)for(int sw=0;sw<((s==0)?1:2)&&!found;sw++)for(int ci=0;ci<NC&&!found;ci++){
     F2 f=(s==0)?UNA[fi].f:BIN[fi].f;cand++;int ok=1;
     for(int k=0;k<260&&ok;k++)if(ev(s,f,sw,COMB[ci].f,X[k],n)!=Y[k])ok=0;
     if(ok){found=1;fs=s;fn=(s==0)?UNA[fi].n:BIN[fi].n;cn=COMB[ci].n;fsw=sw;
      cost=nt*((s==0)?UNA[fi].cost:BIN[fi].cost)+(nt-1)*COMB[ci].cost+2;}}}
   if(found){printf("%-34s %-9s %-8s %-10s %-10s %5ld %5d %s\n",M->n,lim==0?"del kernel":"NUEVO",SN[fs],fn,cn,cand,cost,cost<=16?"si":"NO");}
  }
  if(!found)printf("%-34s sin solucion\n",M->n);
 }
 long esp0=0,esp1=0;for(int s=0;s<6;s++){long c=(s==0?NU:NB*2)*NC;if(s<2)esp0+=c;else esp1+=c;}
 printf("\nespacio: %ld candidatos con las 2 estencilas del kernel, %ld mas con las 4 nuevas\n",esp0,esp1);return 0;}
