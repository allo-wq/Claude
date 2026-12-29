// Math, noise, SDF primitives.
#pragma once
#include <cmath>
#include <vector>
#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cstdint>
#include <string>
#include <functional>
using std::min; using std::max; using std::vector;
struct V{float x=0,y=0,z=0; V(){} V(float a,float b,float c):x(a),y(b),z(c){} explicit V(float a):x(a),y(a),z(a){}};
static inline V operator+(V a,V b){return{a.x+b.x,a.y+b.y,a.z+b.z};}
static inline V operator-(V a,V b){return{a.x-b.x,a.y-b.y,a.z-b.z};}
static inline V operator-(V a){return{-a.x,-a.y,-a.z};}
static inline V operator*(V a,float s){return{a.x*s,a.y*s,a.z*s};}
static inline V operator*(float s,V a){return a*s;}
static inline V operator*(V a,V b){return{a.x*b.x,a.y*b.y,a.z*b.z};}
static inline V operator/(V a,float s){return a*(1/s);}
static inline V&operator+=(V&a,V b){a=a+b;return a;}
static inline float dot(V a,V b){return a.x*b.x+a.y*b.y+a.z*b.z;}
static inline V cross(V a,V b){return{a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x};}
static inline float len(V a){return sqrtf(dot(a,a));}
static inline V norm(V a){return a*(1/(len(a)+1e-12f));}
static inline float mixf(float a,float b,float t){return a+(b-a)*t;}
static inline V mix(V a,V b,float t){return a+(b-a)*t;}
static inline float clampf(float x,float a=0,float b=1){return x<a?a:x>b?b:x;}
static inline float sst(float a,float b,float x){x=clampf((x-a)/(b-a));return x*x*(3-2*x);}
static inline float fr(float x){return x-floorf(x);}
static inline V hex(unsigned h){ // sRGB hex -> linear
  auto f=[](int c){return powf(c/255.f,2.2f);};return{f(h>>16&255),f(h>>8&255),f(h&255)};}
struct M{V x{1,0,0},y{0,1,0},z{0,0,1};
  V w(V v)const{return x*v.x+y*v.y+z*v.z;}      // local->world
  V l(V v)const{return{dot(x,v),dot(y,v),dot(z,v)};}};
static inline M operator*(const M&a,const M&b){return M{a.w(b.x),a.w(b.y),a.w(b.z)};}
static inline M Rx(float a){float c=cosf(a),s=sinf(a);return M{{1,0,0},{0,c,s},{0,-s,c}};}
static inline M Ry(float a){float c=cosf(a),s=sinf(a);return M{{c,0,-s},{0,1,0},{s,0,c}};}
static inline M Rz(float a){float c=cosf(a),s=sinf(a);return M{{c,s,0},{-s,c,0},{0,0,1}};}
static inline M frameY(V y,V hint){y=norm(y);V x=norm(cross(y,hint));return M{x,y,cross(x,y)};}
static inline uint32_t hu(uint32_t x){x^=x>>16;x*=0x7feb352dU;x^=x>>15;x*=0x846ca68bU;x^=x>>16;return x;}
static inline float h1(int a){return hu((uint32_t)a*2654435761u+17u)*(1/4294967296.f);}
static inline float h2(int a,int b){return hu((uint32_t)a*73856093u^(uint32_t)b*19349663u^0x5bd1e995u)*(1/4294967296.f);}
static inline float h3(int a,int b,int c){return hu((uint32_t)a*73856093u^(uint32_t)b*19349663u^(uint32_t)c*83492791u)*(1/4294967296.f);}
static inline float n2(float x,float y){float fx=floorf(x),fy=floorf(y);int i=(int)fx,j=(int)fy;x-=fx;y-=fy;x=x*x*(3-2*x);y=y*y*(3-2*y);
  return mixf(mixf(h2(i,j),h2(i+1,j),x),mixf(h2(i,j+1),h2(i+1,j+1),x),y);}
static inline float n1(float x){float f=floorf(x);int i=(int)f;x-=f;x=x*x*(3-2*x);return mixf(h1(i),h1(i+1),x);}
static inline float n3(V p){float fx=floorf(p.x),fy=floorf(p.y),fz=floorf(p.z);int i=(int)fx,j=(int)fy,k=(int)fz;float x=p.x-fx,y=p.y-fy,z=p.z-fz;
  x=x*x*(3-2*x);y=y*y*(3-2*y);z=z*z*(3-2*z);
  float a=mixf(mixf(h3(i,j,k),h3(i+1,j,k),x),mixf(h3(i,j+1,k),h3(i+1,j+1,k),x),y);
  float b=mixf(mixf(h3(i,j,k+1),h3(i+1,j,k+1),x),mixf(h3(i,j+1,k+1),h3(i+1,j+1,k+1),x),y);return mixf(a,b,z);}
static inline float fbm2(float x,float y,int o){float s=0,a=.5f,t=0;for(int i=0;i<o;i++){s+=a*n2(x,y);t+=a;a*=.5f;float X=x*1.6f-y*1.2f+3.1f;y=x*1.2f+y*1.6f+1.7f;x=X;}return s/t;}
// voronoi: returns F1,F2 and cell id
static inline void voro(float x,float y,float&f1,float&f2,int&id){int i=(int)floorf(x),j=(int)floorf(y);f1=f2=9;id=0;
  for(int b=-1;b<=1;b++)for(int a=-1;a<=1;a++){float px=i+a+h2(i+a,j+b),py=j+b+h2(i+a+311,j+b+77);float d=sqrtf((px-x)*(px-x)+(py-y)*(py-y));
    if(d<f1){f2=f1;f1=d;id=(i+a)*7919+(j+b)*104729;}else if(d<f2)f2=d;}}
// tileable noise textures for effects (fast lookup)
struct Tex{int n=1024;vector<float>d;float at(float u,float v)const{u=(u-floorf(u))*n;v=(v-floorf(v))*n;int i=(int)u,j=(int)v;float x=u-i,y=v-j;i&=n-1;j&=n-1;int i1=(i+1)&(n-1),j1=(j+1)&(n-1);
  return mixf(mixf(d[j*n+i],d[j*n+i1],x),mixf(d[j1*n+i],d[j1*n+i1],x),y);}};
extern Tex TF,TB; // fbm, billow
// ---------- SDF primitives
enum{RC,EL,BX,CY};
struct Prim{int type,grp,mat;V a,ba;float r1,r2,l2,rr,a2,il2;V fn;float fs;V h;float rnd;M R;V o;float ext;V bc;float br;int tag;};
static inline float sgn(float x){return x<0?-1.f:1.f;}
static inline float sdPrim(const Prim&q,V p){
  switch(q.type){
  case RC:{V pa=p-q.a;if(q.fs<1)pa+=q.fn*(dot(pa,q.fn)*(1/q.fs-1));
    float y=dot(pa,q.ba),z=y-q.l2;V t=pa*q.l2-q.ba*y;float x2=dot(t,t),y2=y*y*q.l2,z2=z*z*q.l2,k=sgn(q.rr)*q.rr*q.rr*x2,d;
    if(sgn(z)*q.a2*z2>k)d=sqrtf(x2+z2)*q.il2-q.r2;else if(sgn(y)*q.a2*y2<k)d=sqrtf(x2+y2)*q.il2-q.r1;else d=(sqrtf(x2*q.a2*q.il2)+y*q.rr)*q.il2-q.r1;
    return d*q.fs;}
  case EL:{V l=q.R.l(p-q.a);V u{l.x/q.h.x,l.y/q.h.y,l.z/q.h.z};float k0=len(u);V w{u.x/q.h.x,u.y/q.h.y,u.z/q.h.z};float k1=len(w);
    if(k0<1)return (k0-1)*min(q.h.x,min(q.h.y,q.h.z));return k0*(k0-1)/(k1+1e-9f);}
  case BX:{V l=q.R.l(p-q.a);V d{fabsf(l.x)-q.h.x,fabsf(l.y)-q.h.y,fabsf(l.z)-q.h.z};V m{max(d.x,0.f),max(d.y,0.f),max(d.z,0.f)};
    return len(m)+min(max(d.x,max(d.y,d.z)),0.f)-q.rnd;}
  default:{V l=q.R.l(p-q.a);float r=sqrtf(l.x*l.x+l.z*l.z*q.fs);float hh=q.h.y,c=clampf((l.y+hh)/(2*hh));float dx=(r-mixf(q.r1,q.r2,c))*.92f,dy=fabsf(l.y)-hh;
    float mx=max(dx,0.f),my=max(dy,0.f);return sqrtf(mx*mx+my*my)+min(max(dx,dy),0.f)-q.rnd;}
  }}
struct Body{vector<Prim>p;float gk[96];V bc;float br=0;int id=0;Body(){for(auto&g:gk)g=0;}
  Prim&add(Prim q){p.push_back(q);return p.back();}
  Prim base(int t,int g,int m,V a,const M&R,V o){Prim q;memset((void*)&q,0,sizeof q);q.type=t;q.grp=g;q.mat=m;q.a=a;q.R=R;q.o=o;q.fs=1;return q;}
  void rc(int g,int m,V a,V b,float r1,float r2,const M&R,V o,V fn=V(0),float fs=1,int tag=0){Prim q=base(RC,g,m,a,R,o);V d=b-a;if(dot(d,d)<1e-8f){d=V(0,1e-4f,0);}
    if(fabsf(r1-r2)>=len(d)*.98f){r2=r1-(r1>r2?1:-1)*len(d)*.97f;}
    q.ba=d;q.r1=r1;q.r2=r2;q.l2=dot(d,d);q.rr=r1-r2;q.a2=q.l2-q.rr*q.rr;q.il2=1/q.l2;q.tag=tag;
    if(fs<1){fn=norm(fn-d*(dot(fn,d)/q.l2));q.fn=fn;q.fs=fs;}
    float L=sqrtf(q.l2);q.bc=a+d*.5f;q.br=L*.5f+max(r1,r2);add(q);}
  void el(int g,int m,V c,V h,const M&R,V o,int tag=0){Prim q=base(EL,g,m,c,R,o);q.h=h;q.bc=c;q.br=max(h.x,max(h.y,h.z));q.tag=tag;add(q);}
  void bx(int g,int m,V c,V h,float r,const M&R,V o,int tag=0){Prim q=base(BX,g,m,c,R,o);q.h=h;q.rnd=r;q.bc=c;q.br=len(h)+r;q.tag=tag;add(q);}
  void cy(int g,int m,V c,float r1,float r2,float hh,float r,const M&R,V o,float zs=1,int tag=0){Prim q=base(CY,g,m,c,R,o);q.r1=r1;q.r2=r2;q.h=V(0,hh,0);q.rnd=r;q.fs=zs;q.bc=c;float rm=max(r1,r2)*(zs<1?1/sqrtf(zs):1);q.br=sqrtf(rm*rm+hh*hh)+r;q.tag=tag;add(q);}
  void done(){std::stable_sort(p.begin(),p.end(),[](const Prim&a,const Prim&b){return a.grp<b.grp;});V lo(1e9),hi(-1e9);
    for(auto&q:p){lo={min(lo.x,q.bc.x-q.br),min(lo.y,q.bc.y-q.br),min(lo.z,q.bc.z-q.br)};hi={max(hi.x,q.bc.x+q.br),max(hi.y,q.bc.y+q.br),max(hi.z,q.bc.z+q.br)};}
    bc=(lo+hi)*.5f;br=0;for(auto&q:p)br=max(br,len(q.bc-bc)+q.br);}
};
struct Act{const Prim*q[160];int n=0;};
static inline float bodyD(const Body&b,const Act&a,V p,const Prim**best){float D=1e9;int i=0;const Prim*bp=nullptr;
  while(i<a.n){int g=a.q[i]->grp;float k=b.gk[g],d=1e9,raw=1e9;const Prim*gp=nullptr;
    for(;i<a.n&&a.q[i]->grp==g;i++){const Prim*q=a.q[i];float e=len(p-q->bc)-q->br;if(e>k+.02f&&e>min(d,D)){continue;}float s=sdPrim(*q,p);if(s<raw){raw=s;gp=q;}
      if(k>0){float h=max(k-fabsf(s-d),0.f)/k;d=min(s,d)-h*h*k*.25f;}else d=min(s,d);}
    if(d<D){D=d;bp=gp;}}
  if(best)*best=bp;return D;}
static inline bool gather(const Body&b,V ro,V rd,Act&a,float&t0,float&t1,float mg=.012f){a.n=0;t0=1e9;t1=-1;
  V oc=b.bc-ro;float tc=dot(oc,rd),d2=dot(oc,oc)-tc*tc;if(d2>b.br*b.br||tc<-b.br)return false;
  for(auto&q:b.p){V o=q.bc-ro;float t=dot(o,rd),dd=dot(o,o)-t*t,R=q.br+mg+b.gk[q.grp]*.3f;if(dd>R*R)continue;float h=sqrtf(R*R-dd);if(t+h<0)continue;if(a.n<160)a.q[a.n++]=&q;t0=min(t0,t-h);t1=max(t1,t+h);}
  t0=max(t0,.02f);return a.n>0;}
