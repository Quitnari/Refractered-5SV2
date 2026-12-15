// Prototipo: módulo condicional (hasta 2 ramas) + actualizador de c6, sin tablas por tarea.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
typedef struct { int L,s,g,B,N; } Ep;
typedef struct { int kind; int hint; int ntr,nte; Ep e[20]; } Task; // kind: 0 linea(sin reloj),1 semaforo,2 puerta,3 sem+puerta
static unsigned long long rs=88172645463325252ULL;
static int rn(int n){ rs^=rs<<13; rs^=rs>>7; rs^=rs<<17; return (int)(rs%n); }
static int iabs(int x){return x<0?-x:x;}
static void gen(Task*t,int kind,int hint,int N){
  t->kind=kind; t->hint=hint; t->ntr=8; t->nte=12;
  for(int i=0;i<20;i++){ Ep*e=&t->e[i]; e->N=N;
    if(kind==0||kind==1){ e->L=8+rn(9); do{e->s=rn(e->L);e->g=rn(e->L);}while(e->s==e->g||(kind==1&&0)); e->B=-1; }
    else { e->L=9+2*rn(4); int D=e->L/2; int left=rn(2);
      if(left){ e->s=rn(D); e->B=rn(D); e->g=D+1+rn(e->L-D-1);} else { e->s=D+1+rn(e->L-D-1); e->B=D+1+rn(e->L-D-1); e->g=rn(D);} }
  }
}
// programa
typedef struct { int nb; int cT[3],cA[3],cB[3],cK[3]; int v[4]; int u6; int u4; } Prog;
// cond tipo: 0 cX(A) 1 cA&&!cB 2 cA<cB 3 c6<K  ; fuentes: 0 c0 1 c1 2 c2 3 c6 4 c4
static int condv(int t,int a,int b,int k,int*c){
  switch(t){case 0:return c[a]!=0; case 1:return c[a]!=0&&c[b]==0; case 2:return c[a]<c[b]; default:return c[3]<k;}
}
static int valv(int v,int*c){ if(v<4) return c[v]; if(v==4) return 0; if(v==5) return 1; if(v==6) return 2; if(v==7) return c[0]==0; if(v==8) return c[1]==0; return c[2]==0; }
static int upd(int u,int*c){ // c6
  switch(u){case 0:return c[3]; case 1:return c[3]|c[1]; case 2:return c[3]+1; case 3:return c[0]; case 4:return c[3]|c[0]; case 5:return c[1]; default:return c[3]+c[1];}
}
static int upd4(int u,int*c){ switch(u){case 0:return c[4]; case 1:return c[4]|c[1]; default:return c[4]+1;} }
// c = [c0,c1,c2,c6,c4]
static long turnsum;
static int run_ep(const Task*t,const Ep*e,const Prog*p){
  int L=e->L,pos=e->s,g=e->g,B=e->B,N=e->N,D=L/2,open=0,viol=0,last=1; int c[5]={0,0,0,0,0};
  int cap;
  if(t->kind==0) cap=iabs(e->s-g)+3;
  else if(t->kind==1) cap=iabs(e->s-g)+N;
  else { cap=iabs(e->s-B)+1+iabs(B-g); if(t->kind==3){ cap+=N; if(e->s==B) cap--; } }
  for(int T=0;T<cap;T++){
    int d=iabs(pos-g); if(d==0) break; turnsum++;
    if(t->kind==0){ c[0]=d; c[1]=last; c[2]=0; }
    else if(t->kind==1){ c[0]=pos<g; c[1]=0; c[2]=0; }
    else { int on=(pos==B); c[1]=on; c[0]=(pos<B); if(on&&t->hint) c[0]=2; c[2]=pos<g; }
    int a=-1;
    for(int b=0;b<p->nb-1&&a<0;b++) if(condv(p->cT[b],p->cA[b],p->cB[b],p->cK[b],c)) a=valv(p->v[b],c);
    if(a<0) a=valv(p->v[p->nb-1],c);
    int cn6=upd(p->u6,c), cn4=upd4(p->u4,c);
    c[3]=cn6; c[4]=cn4;
    if(t->kind>=2 && a>=2 && pos==B) open=1;
    if((t->kind==1||t->kind==3)&&T<N&&a<2) viol=1;
    int np=pos;
    if(a==0) np=pos-1; else if(a==1) np=pos+1;
    if(np<0||np>=L) np=pos;
    if(t->kind>=2 && !open && np==D) np=pos;
    pos=np; last=(a==1);
  }
  return iabs(pos-g)+10*viol;
}
static int solves(const Task*t,int from,int to,const Prog*p){ for(int i=from;i<to;i++) if(run_ep(t,&t->e[i],p)) return 0; return 1; }
static const char*SN[5]={"c0","c1","c2","c6","c4"};
static const char*VN[10]={"c0","c1","c2","c6","0","1","2","!c0","!c1","!c2"};
static void pc(char*o,int t,int a,int b,int k){ if(t==0)sprintf(o,"%s",SN[a]); else if(t==1)sprintf(o,"%s&&!%s",SN[a],SN[b]); else if(t==2)sprintf(o,"%s<%s",SN[a],SN[b]); else sprintf(o,"c6<%d",k); }
static void show(const Prog*p){
  char s[64]; printf("      c7 = ");
  for(int b=0;b<p->nb-1;b++){ pc(s,p->cT[b],p->cA[b],p->cB[b],p->cK[b]); printf("(%s) ? %s : ",s,VN[p->v[b]]); }
  printf("%s ;  c6 = ",VN[p->v[p->nb-1]]);
  const char*U[7]={"c6","c6|c1","c6+1","c0","c6|c0","c1","c6+c1"}; printf("%s\n",U[p->u6]);
}
// lista de condiciones (fuentes c0,c1,c2,c6)
typedef struct {int t,a,b,k;} Cd; static Cd cds[100]; static int ncd;
static void build(void){ ncd=0;
  for(int a=0;a<4;a++) cds[ncd++]=(Cd){0,a,0,0};
  for(int a=0;a<4;a++)for(int b=0;b<4;b++) if(a!=b) cds[ncd++]=(Cd){1,a,b,0};
  for(int a=0;a<4;a++)for(int b=0;b<4;b++) if(a!=b) cds[ncd++]=(Cd){2,a,b,0};
  for(int k=1;k<=8;k++) cds[ncd++]=(Cd){3,0,0,k};
}
static int RESTR=0; static long firstat=-1;
static void search(const char*name,const Task*t){ firstat=-1;
  clock_t c0=clock(); long ev=0,sol=0,gen=0; turnsum=0; Prog first; int have=0; int NV=10;
  long ev0=0; int found0=0;
  for(int pass=1;pass<=2;pass++){
    int nb=pass+1;
    // pass1: 1 rama (cond?A:B); pass2: 2 ramas
    for(int u=0;u<7;u++){
      if(pass==1){
        for(int i=0;i<ncd;i++)for(int a=0;a<NV;a++)for(int b=0;b<NV;b++){ if(a==b) continue;
          Prog p={0}; p.nb=2; p.cT[0]=cds[i].t;p.cA[0]=cds[i].a;p.cB[0]=cds[i].b;p.cK[0]=cds[i].k;p.v[0]=a;p.v[1]=b;p.u6=u;
          ev++; if(!solves(t,0,2,&p)) continue; if(!solves(t,2,t->ntr,&p)) continue; sol++;
          if(solves(t,t->ntr,t->ntr+t->nte,&p)){ gen++; if(!have){first=p;have=1;} } }
      } else if(pass==2 && !found0){
        for(int i=0;i<ncd;i++)for(int j=0;j<ncd;j++){ if(i==j) continue; if(RESTR&&!(cds[j].t==0||cds[j].t==3)) continue;
          for(int a=0;a<NV;a++)for(int b=0;b<NV;b++){ if(a==b) continue; for(int cc=0;cc<NV;cc++){ if(cc==b) continue;
            Prog p={0}; p.nb=3; p.cT[0]=cds[i].t;p.cA[0]=cds[i].a;p.cB[0]=cds[i].b;p.cK[0]=cds[i].k;
            p.cT[1]=cds[j].t;p.cA[1]=cds[j].a;p.cB[1]=cds[j].b;p.cK[1]=cds[j].k; p.v[0]=a;p.v[1]=b;p.v[2]=cc;p.u6=u;
            ev++; if(!solves(t,0,2,&p)) continue; if(!solves(t,2,t->ntr,&p)) continue; sol++;
            if(solves(t,t->ntr,t->ntr+t->nte,&p)){ gen++; if(!have){first=p;have=1;firstat=ev;} } } } }
      }
    }
    if(pass==1){ ev0=ev; found0=(gen>0); }
  }
  double s=(double)(clock()-c0)/CLOCKS_PER_SEC;
  printf("%-28s pasada1: %ld cand. | total %ld cand. | pasan train: %ld | generalizan: %ld | %.1fs | turnos simulados/cand: %.1f%s\n",name,ev0,ev,sol,gen,s,(double)turnsum/ev, found0?"  (pasada 2 omitida: ya resuelto en la 1)":"");
  if(have){ show(&first); printf("      primera solución en el candidato nº %ld\n",firstat);}
}
int main(int argc,char**argv){
  build(); if(getenv("RESTR")) RESTR=1; printf("condiciones: %d, valores: 10, actualizadores c6: 7\n",ncd);
  Task t; int which=argc>1?atoi(argv[1]):-1;
  if(which<0||which==0){ gen(&t,0,1,0); search("linea (sin reloj)",&t); }
  if(which<0||which==1){ gen(&t,1,1,3); search("semaforo N=3",&t); gen(&t,1,1,6); search("semaforo N=6",&t); }
  if(which<0||which==2){ gen(&t,2,1,0); search("puerta con pista",&t); }
  if(which<0||which==3){ gen(&t,2,0,0); search("puerta SIN pista",&t); }
  if(which==9){ int bad=0,tot=0;
    for(int N=1;N<=8;N++) for(int rep=0;rep<50;rep++){ gen(&t,3,0,N);
      Prog p={0}; p.nb=4; p.cT[0]=3;p.cK[0]=N;p.v[0]=6; p.cT[1]=1;p.cA[1]=1;p.cB[1]=4;p.v[1]=6; p.cT[2]=0;p.cA[2]=4;p.v[2]=2; p.v[3]=0; p.u6=2; p.u4=1;
      tot++; if(!solves(&t,0,20,&p)) bad++; }
    printf("control nivel 4 sin pista (c6<N)?2:(c1&&!c4)?2:(c4?c2:c0); c6=c6+1; c4=c4|c1 -> fallos %d/%d\n",bad,tot); }
  return 0; }
