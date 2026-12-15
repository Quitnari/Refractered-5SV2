#include <stdio.h>
#include <stdlib.h>
#include <string.h>
typedef unsigned u32;
typedef struct {int src,op,k,kind;} M; // kind 0 const,1 channel
static int L,T; static int EP[2][20][2]; static int nep=20;
static u32 ap(int op,u32 a,u32 b){switch(op){case 0:return a+b;case 1:return a-b;case 2:return a^b;case 3:return a<b;case 4:return a==b;case 5:return a&b;case 6:return a*b;case 7:return a|b;}return 0;}
static inline void run(M*m,int dst,u32*c){u32 b=m->kind?c[m->k]:(u32)m->k;c[dst]=ap(m->op,c[m->src],b);}
static int ep(M*a,M*b,M*d,int s,int g){ // chain order a->c5, b->c7, d->c6
  u32 c[8]={0}; int p=s,last=1;
  for(int t=0;t<T;t++){int dist=abs(p-g); if(!dist)break;
    c[0]=dist;c[1]=last;c[2]=0;c[3]=(p==0);c[4]=(p==L-1);c[5]=0;c[7]=0;
    if(a)run(a,5,c); if(b)run(b,7,c); if(d)run(d,6,c);
    u32 act=c[7];
    if(act==0){if(p>0)p--;last=0;} else if(act==1){if(p<L-1)p++;last=1;}
  } return abs(p-g);}
static int err(M*a,M*b,M*d,int from,int to){int e=0;for(int i=from;i<to;i++){e+=ep(a,b,d,EP[0][i][0],EP[0][i][1]);}return e;}
int main(int argc,char**argv){
 int which=atoi(argv[1]);
 int e10[20][2]={{2,7},{7,2},{0,9},{9,0},{2,0},{7,9},{1,8},{8,1},{3,8},{8,3},{0,5},{5,0},{9,4},{4,9},{6,1},{1,0},{3,0},{9,2},{8,9},{5,1}};
 int e16[20][2]={{3,12},{12,3},{0,15},{15,0},{2,0},{13,15},{8,7},{2,13},{5,14},{14,5},{0,9},{9,0},{15,6},{1,0},{10,1},{1,10},{4,15},{14,15},{3,0},{12,11}};
 L=which?16:10;T=which?19:13; memcpy(EP[0],which?e16:e10,sizeof e10);
 int srcs[6]={0,1,3,4,5,6}; int ops=8; int consts[3]={0,1,2}; int chs[4]={0,1,5,6};
 static M cand[6*8*7]; int n=0;
 for(int s=0;s<6;s++)for(int o=0;o<ops;o++){for(int k=0;k<3;k++){cand[n++]=(M){srcs[s],o,consts[k],0};}for(int k=0;k<4;k++)cand[n++]=(M){srcs[s],o,chs[k],1};}
 printf("cands %d\n",n);
 printf("vacia: train %d test %d\n",err(0,0,0,0,8),err(0,0,0,8,20));
 // singles on c7, pairs (c7 rule, c6 update)
 int best1=1<<30; M bs;
 for(int i=0;i<n;i++){int e=err(0,&cand[i],0,0,8);if(e<best1){best1=e;bs=cand[i];}}
 printf("mejor 1 modulo (c7): train %d\n",best1);
 int best2=1<<30;M b2a,b2b;
 for(int i=0;i<n;i++)for(int j=0;j<n;j++){int e=err(&cand[i],&cand[j],0,0,8);if(e<best2){best2=e;b2a=cand[i];b2b=cand[j];}}
 printf("mejor par (c5->c7): train %d\n",best2);
 int best2b=1<<30;
 for(int i=0;i<n;i++)for(int j=0;j<n;j++){int e=err(0,&cand[i],&cand[j],0,8);if(e<best2b)best2b=e;}
 printf("mejor par (c7 -> c6 update): train %d\n",best2b);
 long found=0,gen=0; int bt=1<<30;
 for(int i=0;i<n;i++)for(int j=0;j<n;j++){
   for(int k=0;k<n;k++){int e=err(&cand[i],&cand[j],&cand[k],0,8); if(e<bt)bt=e; if(e==0){found++; if(err(&cand[i],&cand[j],&cand[k],8,20)==0){gen++; if(gen<=5)printf("SOL c5=c%d op%d %s%d ; c7=c%d op%d %s%d ; c6=c%d op%d %s%d\n",cand[i].src,cand[i].op,cand[i].kind?"c":"",cand[i].k,cand[j].src,cand[j].op,cand[j].kind?"c":"",cand[j].k,cand[k].src,cand[k].op,cand[k].kind?"c":"",cand[k].k);}}}}
 printf("triples train0: %ld, train0+test0: %ld (mejor train %d)\n",found,gen,bt);
}
