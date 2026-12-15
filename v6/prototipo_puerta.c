#include <stdio.h>
#include <stdlib.h>
#include <string.h>
typedef unsigned u32;
typedef struct {int src,op,k;} M;   // dst fixed by slot; operand = channel k
#define L 15
#define DOOR 7
static int T=30;
static int EP[20][3]={{6,6,14},{8,8,0},{0,6,8},{14,8,6},{3,5,10},{9,9,1},{1,4,9},{12,8,5},{5,6,12},{10,10,3},{2,6,10},{4,4,11},{5,5,13},{9,8,2},{11,9,3},{13,11,5},{6,4,9},{8,10,4},{1,5,9},{13,9,5}};
static u32 ap(int op,u32 a,u32 b){switch(op){case 0:return a^b;case 1:return a&b;case 2:return a|b;case 3:return a*b;case 4:return a==b;case 5:return a<b;case 6:return a+b;case 7:return a-b;}return 0;}
static int ep(M*r1,M*r2,M*r3,M*u,int s,int b,int g){
 u32 c[8]={0};int p=s,open=0;
 for(int t=0;t<T;t++){ if(p==g)break;
  c[0]=(p==b)?2:(b>p);c[1]=(p==b)?3:0;c[2]=g>p;c[3]=0;c[4]=0;c[5]=0;c[7]=0;
  if(r1)c[5]=ap(r1->op,c[r1->src],r1->k>=100?r1->k-100:c[r1->k]);
  if(r2)c[5]=ap(r2->op,c[r2->src],r2->k>=100?r2->k-100:c[r2->k]);
  c[7]=ap(r3->op,c[r3->src],r3->k>=100?r3->k-100:c[r3->k]);
  c[6]=ap(u->op,c[u->src],u->k>=100?u->k-100:c[u->k]); if(p==b&&c[7]>=2)open=1;
  int np=p; if(c[7]==0)np=p>0?p-1:p; else if(c[7]==1)np=p<L-1?p+1:p;
  if(np==DOOR&&!open)np=p;  // puerta cerrada
  p=np;}
 return abs(p-g);}
int main(int ac,char**av){ if(ac>1)T=atoi(av[1]);
 int srcs[5]={0,1,2,5,6},chs[5]={0,1,2,5,6},ops[4]={0,1,2,3};
 static M c[200];int n=0;for(int s=0;s<5;s++)for(int o=0;o<4;o++)for(int k=0;k<5;k++)c[n++]=(M){srcs[s],ops[o],chs[k]};
 for(int k=1;k<=8;k++)c[n++]=(M){6,5,100+k};
 static M U[7]={{6,6,101},{6,2,1},{1,2,1},{6,0,1},{6,1,1},{0,2,0},{6,2,6}}; // c6|c1, c1|c1(=c1), c6^c1, c6&c1, c0, c6|c6
 long sol=0,gen=0,evals=0,pass1=0,g3=0;
 // referencia: política a mano
 {M a={2,0,0},b={5,1,6},cc={0,0,5},u={6,2,1};int e=0;for(int i=0;i<8;i++)e+=ep(&a,&b,&cc,&u,EP[i][0],EP[i][1],EP[i][2]);printf("a mano train=%d\n",e);
  e=0;for(int i=8;i<20;i++)e+=ep(&a,&b,&cc,&u,EP[i][0],EP[i][1],EP[i][2]);printf("a mano test=%d\n",e);
  M id={5,2,5}; e=0;for(int i=0;i<8;i++)e+=ep(0,0,&(M){0,2,0},&U[5],EP[i][0],EP[i][1],EP[i][2]);printf("sin memoria train=%d\n",e);}
 for(int a=-1;a<n;a++)for(int b=0;b<n;b++)for(int d=0;d<n;d++)for(int uu=0;uu<7;uu++){
   M*A=a<0?0:&c[a];evals++;
   // descarte: dos episodios (izq y der)
   if(ep(A,&c[b],&c[d],&U[uu],EP[0][0],EP[0][1],EP[0][2]))continue;
   if(ep(A,&c[b],&c[d],&U[uu],EP[1][0],EP[1][1],EP[1][2]))continue; pass1++;
   int e=0;for(int i=2;i<8&&!e;i++)e+=ep(A,&c[b],&c[d],&U[uu],EP[i][0],EP[i][1],EP[i][2]);
   if(e)continue; sol++;
   e=0;for(int i=8;i<20;i++)e+=ep(A,&c[b],&c[d],&U[uu],EP[i][0],EP[i][1],EP[i][2]);
   if(!e){gen++; if(a<0)g3++; if(gen<=16)printf("SOL A=%d R2=c%d op%d c%d R3=c%d op%d c%d U=%d\n",a,c[b].src,c[b].op,c[b].k,c[d].src,c[d].op,c[d].k,uu);}}
 printf("sin mascara (3 modulos) que generalizan: %ld\n",g3);printf("evals %ld pasan2ep %ld train0 %ld train0+test0 %ld\n",evals,pass1,sol,gen);}
