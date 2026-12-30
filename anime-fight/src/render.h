#pragma once
#include "chars.h"
#include <omp.h>
#include <memory>
struct Cam{V p{0,1.4f,6},t{0,1.2f,0};float fov=40,roll=0;float sx=0,sy=0;};
struct Rock{V p;M R;float s;int seed;int kind=0;};         // kind0 stone, 1 clod
struct Puff{V p;float r;float seed;float age;int pal=0;float a=1;};// age 0..1 erodes
struct Seg{V a,b;float w;V c;float soft;};                       // glowing 3D line
struct Crater{V c;float r,d;float ped;float seed;};              // ped: radius of untouched pedestal
struct Ring{V c;float r,w,a;V col;};                             // ground shock ring
struct Shell{V c;float r,a;V col;};                              // spherical shock front
struct Beam{V a,b;float ra,rb;float a0;float t;int pal;};
struct Orb{V p;float r;float a;V col;float t;};
struct Aura{int who;float a;float size;V c0,c1,c2;float t;};
struct Trail{vector<V>p;float w;V c;float a;float seed;};
struct Title{int img;float x,y,s,a,skew;V c;V shade;};
struct Mood{V kdir{-.45f,.62f,.62f};V key{1.06f,.98f,.90f};V shd{.80f,.78f,.98f};V rim{1.5f,.95f,.55f};float rimA=.55f;V fog;int sky=0;float sky2=0;int skyB=1;float th=.12f;};
struct Scene{Cam c;vector<std::shared_ptr<Fighter>>f;vector<Rock>rocks;vector<Puff>puffs;vector<Seg>segs;vector<Crater>cr;vector<Ring>rings;vector<Shell>shells;vector<Beam>beams;vector<Orb>orbs;vector<Aura>auras;vector<Trail>trails;vector<Title>titles;
  Mood m;float t=0;float lines=0;V lineC{1,1,1};float lx=.5f,ly=.5f;float slines=0;float sang=0;int impact=0;V accent{.9f,.08f,.05f};float flash=0;V flashC{1,1,1};float blur=0;float ca=0;float fade=0;float bloom=1;float hole=-1;float mesaGone=0;V glowP;V glowC;float glowR=0;float ground=1;float inkS=1;bool abstractBg=false;V bg0,bg1;float bgAng=0;float sat=1;float split=0;};
struct Img{int w=0,h=0;vector<float>d;float at(float x,float y)const{x-=.5f;y-=.5f;int i=(int)floorf(x),j=(int)floorf(y);float u=x-i,v=y-j;auto g=[&](int a,int b){return a<0||b<0||a>=w||b>=h?0.f:d[b*w+a];};return mixf(mixf(g(i,j),g(i+1,j),u),mixf(g(i,j+1),g(i+1,j+1),u),v);}};
extern vector<Img> TI;
// ------------ sky panoramas (0 dusk,1 storm,2 split clear)
static const int PW=7168,PH=1792;static const float EL0=-.06f,EL1=1.5f;struct Pano{vector<float>d;};extern Pano PN[3];
static float bill(float x,float y,float s){float v=0,a=1,t=0;for(int i=0;i<5;i++){float f1,f2;int id;voro(x+s,y+s*2,f1,f2,id);v+=a*sqrtf(max(0.f,1-f1*f1));t+=a;a*=.44f;float X=x*2.03f+.7f;y=y*2.03f+1.3f;x=X+.15f*sinf(y);}return v/t;}
static void makePano(int k){Pano&P=PN[k];P.d.assign((size_t)PW*PH*3,0);
  #pragma omp parallel for schedule(dynamic,8)
  for(int j=0;j<PH;j++)for(int i=0;i<PW;i++){float az=(i+.5f)/PW*6.2831853f-3.1415927f;float e=mixf(EL0,EL1,(j+.5f)/PH);float se=clampf(e/1.3f);V c;
    float su=.42f,sv=.13f;float dx=(az-su)*cosf(e),dy=e-sv;float sd=sqrtf(dx*dx+dy*dy);
    // cumulus in angular space
    auto H=[&](float u,float v,int L)->float{float env,s=2.6f+L*2.1f;float base=L==0?.30f:L==1?.15f:.045f;float hgt=(L==0?.42f:L==1?.24f:.12f)*(.25f+1.15f*powf(n2(u*(1.6f+L)+L*13+k*31,L*7.f),1.3f));
      float y=(v-base)/hgt;env=y<0?-6*y:y;float b=bill(u*s*1.6f,v*s*2.0f,L*17.f+k*5);return b*1.15f-env*.62f-.52f+(y<0?y*2:0)+.12f*(n2(u*30,v*30)-.5f);};
    if(k==0){c=mix(hex(0xffc98a),hex(0xf08a6a),sst(0,.13f,se));c=mix(c,hex(0x9a5f92),sst(.10f,.34f,se));c=mix(c,hex(0x3a3f86),sst(.28f,.66f,se));c=mix(c,hex(0x1c2458),sst(.6f,1.f,se));c+=hex(0xffd9a0)*(.75f*expf(-sd*5.5f));c+=V(2.2f,1.7f,1.f)*(1-sst(.034f,.036f,sd));}
    else if(k==1){c=mix(hex(0x5a5f8f),hex(0x343a6a),sst(0,.2f,se));c=mix(c,hex(0x171b3c),sst(.15f,.7f,se));}
    else{c=mix(hex(0xfff0cf),hex(0xa8dcf0),sst(0,.16f,se));c=mix(c,hex(0x4fa4e6),sst(.12f,.42f,se));c=mix(c,hex(0x1f5fbe),sst(.4f,1.f,se));c+=hex(0xfff0c0)*(.5f*expf(-sd*5));c+=V(2.4f,2.2f,1.7f)*(1-sst(.034f,.036f,sd));}
    // high streaks
    {float s=fbm2(az*2.2f+e*3,e*26-az*3.f+k*9,5);float a=sst(.55f,.72f,s)*sst(.25f,.45f,e)*.45f;V sc=k==0?hex(0xe58a86):k==1?hex(0x4a5488):hex(0xffffff);c=mix(c,sc,a);}
    if(k==1){ // rolling storm deck swirling round zenith above -z
      float q=1/(sinf(max(e,.0f))+.30f);float px=sinf(az)*cosf(e)*q,py=cosf(az)*cosf(e)*q;float r=sqrtf(px*px+(py-.9f)*(py-.9f)),ro=1.6f*expf(-r*1.1f);float U=(px*cosf(ro)-(py-.9f)*sinf(ro))*1.5f,W=(px*sinf(ro)+(py-.9f)*cosf(ro))*1.5f;auto G=[&](float x,float y){return bill(x*1.3f,y*1.1f,3);};float g=G(U,W),gx=G(U+.05f,W)-g,gy=G(U,W+.05f)-g;float lit=g*1.2f-.62f-gy*1.9f-gx*.9f;V d=mix(hex(0x141733),hex(0x2a3060),sst(-.05f,.0f,lit));d=mix(d,hex(0x4c5a96),sst(.24f,.28f,lit));d=mix(d,hex(0x8fb4d8),sst(.52f,.56f,lit));d=d*mixf(1.f,.62f,sst(.6f,1.3f,e));c=mix(c,d,sst(.10f,.17f,e+.05f*g));
    }
    for(int L=0;L<3;L++){if(L==0)continue;float g=H(az,e,L);float a=sst(0,.022f,g);if(a<=0)continue;float ep=.011f;float gx=H(az+ep,e,L)-g,gy=H(az,e+ep,L)-g;V n=norm(V(-gx*1.7f,-gy*1.7f,.11f));float sx=clampf((su-az)*1.6f,-1,1);V l=norm(V(sx*.8f,.62f,.45f));float d=dot(n,l)+.25f*(g-.3f)+.10f*(n2(az*60,e*60)-.5f);
      V c0,c1,c2,c3;if(k==0){c0=hex(0x5d4a86);c1=hex(0xa8658f);c2=hex(0xf29a82);c3=hex(0xffe2b0);}else if(k==1){c0=hex(0x1d2145);c1=hex(0x2e3566);c2=hex(0x4d5a90);c3=hex(0x86a6cc);}else{c0=hex(0x7fa6d6);c1=hex(0xb4d0ec);c2=hex(0xe8f2fa);c3=hex(0xffffff)*1.05f;}
      V q=mix(c0,c1,sst(.10f,.17f,d));q=mix(q,c2,sst(.42f,.48f,d));q=mix(q,c3,sst(.74f,.79f,d));V hz=k==0?hex(0xffbe8c):k==1?hex(0x4a4f80):hex(0xeef4ee);q=mix(q,hz,(L*.17f)+.25f*sst(.25f,0,e));q=mix(q,k==1?hex(0x9fc8e8):hex(0xfff0cc),(1-sst(.0f,.10f,g))*sst(1.5f,0,sd)*.5f);c=mix(c,q,a);}
    float*o=&P.d[((size_t)j*PW+i)*3];o[0]=c.x;o[1]=c.y;o[2]=c.z;}}
static V sky(const Pano&P,V d){float az=atan2f(d.x,-d.z),e=asinf(clampf(d.y,-1,1));float u=(az+3.1415927f)/6.2831853f*PW-.5f,v=clampf((e-EL0)/(EL1-EL0)*PH-.5f,0,PH-1.01f);int i=(int)floorf(u),j=(int)v;float x=u-i,y=v-j;auto g=[&](int a,int b){a=(a%PW+PW)%PW;const float*o=&P.d[((size_t)b*PW+a)*3];return V(o[0],o[1],o[2]);};int j1=min(j+1,PH-1);return mix(mix(g(i,j),g(i+1,j),x),mix(g(i,j1),g(i+1,j1),x),y);}
// ------------ terrain
struct Mesa{float x,z,r,h;int s;};
static const vector<Mesa>&mesas(){static vector<Mesa>m;if(m.empty()){for(int i=0;i<46;i++){float a=h1(i*3+1)*6.283f,d=60+230*sqrtf(h1(i*3+2));float r=7+22*h1(i*7+3)*(d/160);float h=12+38*h1(i*5+4)*(.5f+d/220);m.push_back({sinf(a)*d,-cosf(a)*d,r,h,i});}}return m;}
static float mesaR(const Mesa&m,float a,float y){float k=y/m.h;float c=cosf(a),s=sinf(a);float w=n3(V(c*2.2f+m.s*9,s*2.2f,k*1.1f))*.62f+n3(V(c*6+m.s*5,s*6,k*2.2f))*.24f+n3(V(c*17,s*17+m.s,k*4))*.05f;float st=.05f*(n1(y*.55f+m.s*3)-.5f);float skirt=max(0.f,.30f-k);return m.r*(.62f+w*.62f+st*1.6f+skirt*skirt*7.5f);}
static float groundH(const vector<Crater>&cr,float x,float z){float h=0;for(auto&c:cr){float dx=x-c.c.x,dz=z-c.c.z;float d=sqrtf(dx*dx+dz*dz);if(d>c.r*1.9f)continue;float a=atan2f(dz,dx);float q=d/(c.r*(1+.16f*(n1(a*3.2f+40+c.seed)-.5f)));float b=q<1?-(1-q*q)*c.d:0;float n=(n2(x*2.2f/c.r*2,z*2.2f/c.r*2)-.5f)*c.d*.35f*sst(1.6f,.8f,q);float rim=c.d*.30f*expf(-(q-1.08f)*(q-1.08f)*26);float v=b+n+rim;if(c.ped>0)v*=sst(c.ped,c.ped*1.5f,d);h+=v;}return h;}
static inline void groundCol(const Scene&S,V p,V n,float px,V&col,V&sh,float&ink){float x=p.x,z=p.z;float a=fbm2(x*.35f+5,z*.35f,4),b=fbm2(x*1.7f,z*3.1f+9,4);col=hex(0xc98a62);sh=hex(0x7c4f63);float k=sst(.50f,.53f,a+.25f*(b-.5f));col=mix(col,hex(0xdca679),k);sh=mix(sh,hex(0x8d6172),k);k=sst(.62f,.64f,b);col=mix(col,hex(0xb27355),k*.7f);
  float f1,f2;int id;float wx=x+.35f*n2(x*2,z*2),wz=z+.35f*n2(x*2+9,z*2);voro(wx*.62f,wz*.62f,f1,f2,id);float e=f2-f1;float w=.030f*n2(x*.8f,z*.8f+4);ink=0;float vis=sst(.05f,.008f,px);ink=(1-sst(w-px*.6f,w+px*.6f+.004f,e))*vis*.85f;float hl=stroke(e-w-.02f,.012f,px)*vis;col=mix(col,hex(0xf0c290),hl*.5f);
  voro(x*4.3f,z*4.3f,f1,f2,id);if(h1(id)>.80f){float r=.10f+.16f*h1(id+5);float k3=(1-sst(r-px*4,r+px*4,f1))*vis;col=mix(col,hex(0xe8bb8d),k3);sh=mix(sh,hex(0x9a6c78),k3);ink=max(ink,stroke(f1-r,.018f,px*4)*vis*.6f);}
  for(auto&c:S.cr){float dx=x-c.c.x,dz=z-c.c.z,d=sqrtf(dx*dx+dz*dz),q=d/c.r;if(q>2.6f)continue;float an=atan2f(dz,dx);float s=an*5.5f+.8f*n2(d*1.4f/c.r*3,c.seed+an*2);float cr=fabsf(fr(s/6.283f*4)-.5f)*d*.28f;float ww=.035f*c.r*.3f*sst(2.5f,.7f,q)*(.3f+n1(floorf(s/6.283f*4)+c.seed));ink=max(ink,(1-sst(ww-px*.5f,ww+px*.5f,cr))*sst(.2f,.5f,q));float in=sst(1.02f,.93f,q)*(c.ped>0?sst(c.ped*1.05f,c.ped*1.4f,d):1);col=mix(col,hex(0x9c5f4c),in*.8f);sh=mix(sh,hex(0x57384f),in*.8f);}
}
// ------------ faceted rock: convex polyhedron from random planes
struct RockG{V n[14];float d[14];};static const RockG&rockG(int s){static RockG g[24];static bool init=false;if(!init){for(int i=0;i<24;i++)for(int k=0;k<14;k++){float y=1-2*(k+.5f)/14,a=k*2.39996f+h2(i,k)*1.1f,r=sqrtf(1-y*y);g[i].n[k]=norm(V(cosf(a)*r,y,sinf(a)*r)+V(h2(i,k+50)-.5f,h2(i,k+70)-.5f,h2(i,k+90)-.5f)*.5f);g[i].d[k]=.52f+.40f*h2(i,k+20);}init=true;}return g[(s%24+24)%24];}
static int STYLE=getenv("STYLE")?atoi(getenv("STYLE")):0; // 0 cel, 1 drawn 2D, 2 pixel art
struct GP{V sh;float t;V n;V col;float ink;int id;V em;};
struct Frame{int W,H;vector<GP>g;vector<V>c;vector<uint8_t>o;};
struct Proj{V p,f,r,u;float k;float W,H;float sx,sy;Proj(const Cam&c,int w,int h){p=c.p;f=norm(c.t-c.p);r=norm(cross(f,V(0,1,0)));u=cross(r,f);float cr=cosf(c.roll),s=sinf(c.roll);V r2=r*cr+u*s;u=u*cr-r*s;r=r2;W=w;H=h;k=H*.5f/tanf(c.fov*.5f*.0174533f);sx=c.sx*H;sy=c.sy*H;}
  V ray(float x,float y)const{return norm(f+r*((x-W*.5f-sx)/k)+u*((H*.5f+sy-y)/k));}
  bool pr(V q,float&x,float&y,float&z)const{V d=q-p;z=dot(d,f);if(z<.05f)return false;x=W*.5f+sx+dot(d,r)*k/z;y=H*.5f+sy-dot(d,u)*k/z;return true;}};
static float march(const Body&b,V ro,V rd,float t0,float t1,const Act&a,const Prim**hit){float t=t0;for(int i=0;i<170&&t<t1;i++){const Prim*q;float d=bodyD(b,a,ro+rd*t,&q);if(d<.0006f+.00012f*t){*hit=q;return t;}t+=d*.92f;}return -1;}
static bool occl(const Body&b,V ro,V rd,float mx){Act a;float t0,t1;if(!gather(b,ro,rd,a,t0,t1,0))return false;t1=min(t1,mx);float t=max(t0,.0f);for(int i=0;i<34&&t<t1;i++){float d=bodyD(b,a,ro+rd*t,nullptr);if(d<.0015f)return true;t+=max(d,.004f);}return false;}
// Kuwahara filter: turns the backdrop into flat brush dabs, like a gouache plate.
static void paint(vector<V>&c,int w,int h,int r){vector<V>o(c.size());
  #pragma omp parallel for schedule(dynamic,8)
  for(int j=0;j<h;j++)for(int i=0;i<w;i++){float bv=1e9;V bm;for(int q=0;q<4;q++){int sx=q&1?0:-r,sy=q&2?0:-r;V m(0);float l2=0,l1=0;int n=0;for(int b=0;b<=r;b++)for(int a=0;a<=r;a++){V k=c[min(h-1,max(0,j+sy+b))*w+min(w-1,max(0,i+sx+a))];float l=dot(k,V(.3f,.55f,.15f));m+=k;l1+=l;l2+=l*l;n++;}float v=l2/n-(l1/n)*(l1/n);if(v<bv){bv=v;bm=m/n;}}o[j*w+i]=bm;}c.swap(o);}
static void render(Scene&S,Frame&F,int W,int H){F.W=W;F.H=H;F.g.assign(W*H,GP{V(0),1e9f,V(0),V(0),0,0,V(0)});F.c.assign(W*H,V(0));Proj P(S.c,W,H);const float pa=1/P.k;const V L=norm(S.m.kdir);const Mood&m=S.m;
  float seaT=0;(void)seaT;const auto&Ms=mesas();
  struct RB{int x0,y0,x1,y1;const Rock*r;};vector<RB>rb;for(auto&r:S.rocks){float x,y,z;if(!P.pr(r.p,x,y,z))continue;float R=r.s*1.35f*P.k/max(z-r.s,.05f);if(R<.6f)continue;if(x+R<0||y+R<0||x-R>=W||y-R>=H)continue;rb.push_back({(int)max(0.f,x-R),(int)max(0.f,y-R),(int)min(W-1.f,x+R),(int)min(H-1.f,y+R),&r});}
  float hmax=.0f,hmin=0;for(auto&c:S.cr){hmax=max(hmax,c.d*.7f);hmin=min(hmin,-c.d*1.4f);}
  V fogc=m.fog;
  const int BS=STYLE==2?1:2;const int BW=(W+BS-1)/BS,BH=(H+BS-1)/BS;vector<V>bc(BW*BH);vector<float>bt(BW*BH);
  #pragma omp parallel for schedule(dynamic,6)
  for(int j=0;j<BH;j++)for(int i=0;i<BW;i++){V rd=P.ray(BS*(i+.5f),BS*(j+.5f)),ro=P.p;V bg;float bgT=1e9;
    // --- background
    if(S.abstractBg){float x=(BS*i-W*.5f)/H,y=(BS*j-H*.5f)/H;float c=cosf(S.bgAng),s=sinf(S.bgAng);float a=x*c+y*s,b=-x*s+y*c;float st=TF.at(a*.22f+S.t*2.6f,b*2.1f);float st2=TF.at(a*.13f+S.t*3.7f+.3f,b*5.3f+.2f);bg=mix(S.bg0,S.bg1,sst(.42f,.47f,st));bg=mix(bg,S.bg1*1.7f+V(.1f),sst(.66f,.69f,st2));bg=mix(bg,S.bg0*.45f,sst(.40f,.36f,st2)*.6f);}
    else{
      if(rd.y>-.055f){bg=sky(PN[m.sky],rd);if(m.sky2>0){V b=sky(PN[m.skyB],rd);float k=m.sky2;if(S.split>0){float az=atan2f(rd.x-0.f,-rd.z);float e=asinf(rd.y);float w=S.split*(.25f+1.2f*e)+.10f*(TF.at(e*1.2f,.3f+az*.4f)-.5f)*S.split;float dd=fabsf(az-S.sang)-w;k=1-sst(-.012f,.012f,dd);bg=mix(bg,V(1.5f,1.4f,1.2f),stroke(dd-.02f,.012f,.02f)*.8f*(S.split<1.2f));}bg=mix(bg,b,k);}}
      // ground
      float gt=1e9;V gp,gn(0,1,0);if(S.ground>0&&rd.y<-.0002f){float t=max(0.f,(ro.y-hmax)/-rd.y);if(hmax>0){float tp=t;bool hit=false;float t9=(ro.y-hmin)/-rd.y;if(t<80){float st=(t9-t)/40;for(int q=0;q<42;q++){V p=ro+rd*t;float h=groundH(S.cr,p.x,p.z);if(p.y<h){hit=true;break;}tp=t;t+=max(st*.25f,min(st*3,(p.y-h)*.7f));}if(hit){float a=tp,b=t;for(int q=0;q<9;q++){float mm=(a+b)*.5f;V p=ro+rd*mm;if(p.y<groundH(S.cr,p.x,p.z))b=mm;else a=mm;}t=b;}else t=(ro.y)/-rd.y;}else t=ro.y/-rd.y;
            V p=ro+rd*t;float e=.02f+.001f*t;float h=groundH(S.cr,p.x,p.z);gn=norm(V(h-groundH(S.cr,p.x+e,p.z),e,h-groundH(S.cr,p.x,p.z+e)));}
          gt=t;gp=ro+rd*t;}
      // mesas
      float mt=1e9;const Mesa*mm=nullptr;V mp;if(rd.y>-.12f)for(auto&M_:Ms){float ox=ro.x-M_.x,oz=ro.z-M_.z,R=M_.r*2.0f;float A=rd.x*rd.x+rd.z*rd.z,B=ox*rd.x+oz*rd.z,C=ox*ox+oz*oz-R*R,D=B*B-A*C;if(D<0)continue;D=sqrtf(D);float t0=(-B-D)/A,t1=(-B+D)/A;if(t0<1||t0>mt)continue;if(ro.y+rd.y*t0>M_.h&&rd.y>=0)continue;
          if(S.hole>=0){}
          float t=t0,st=(t1-t0)/34;bool hit=false;float tp=t;for(int q=0;q<30&&t<t1;q++){V p=ro+rd*t;if(p.y<M_.h&&p.y>-1){float dx=p.x-M_.x,dz=p.z-M_.z;float r=sqrtf(dx*dx+dz*dz);float rr=mesaR(M_,atan2f(dz,dx),p.y);bool in=r<rr;if(in&&S.hole>=0){float hd=len(V(0,p.y-mixf(2,14,clampf((p.x-6)/200)),p.z-S.c.t.z*0+0)) ;if(p.x>0&&hd<S.hole*(1+.4f*n2(p.y*.4f,p.z*.4f+M_.s)))in=false;}if(in){hit=true;break;}}tp=t;t+=st;}
          if(hit){float a=tp,b=t;for(int q=0;q<7;q++){float c=(a+b)*.5f;V p=ro+rd*c;float dx=p.x-M_.x,dz=p.z-M_.z;if(p.y<M_.h&&sqrtf(dx*dx+dz*dz)<mesaR(M_,atan2f(dz,dx),p.y))b=c;else a=c;}if(b<mt){mt=b;mm=&M_;mp=ro+rd*b;}}}
      if(mm&&mt<gt){float dx=mp.x-mm->x,dz=mp.z-mm->z,a=atan2f(dz,dx);float e=.02f;float r0=mesaR(*mm,a,mp.y),ra=mesaR(*mm,a+e,mp.y),ry=mesaR(*mm,a,mp.y+.6f);bool top=mp.y>mm->h*.985f&&rd.y<0;V rad(cosf(a),0,sinf(a)),tan(-sinf(a),0,cosf(a));V n=norm(rad-tan*((ra-r0)/(e*r0))-V(0,1,0)*((ry-r0)/.6f));if(top)n=V(0,1,0);
        V Lm=norm(V(m.sky==0?-.55f:-.5f,.5f,.55f));float d=dot(n,Lm)+.25f*(n2(a*26,mp.y*.10f)-.5f);float by=mp.y*.42f+1.6f*n2(a*3,mm->s*4.f)+mm->s;float bb=n1(by*1.0f);V c=mix(hex(0xc4714e),hex(0xe09a68),sst(.45f,.5f,bb));c=mix(c,hex(0x9e4f45),sst(.70f,.73f,n1(by*2.3f+7)));V s=mix(hex(0x6b3e60),hex(0x7c4b68),sst(.45f,.5f,bb));V q=mix(s,c,sst(.13f,.18f,d));q=mix(q,hex(0xffc48e),sst(.72f,.75f,d)*.7f);q=q*mix(m.shd,m.key,.6f);float crk=sst(.70f,.76f,n2(a*mm->r*1.1f,mp.y*.05f+mm->s))*.35f;q=q*(1-crk);float fg=1-expf(-mt*.0052f);q=mix(q,fogc,clampf(fg+.25f*sst(10,0,mp.y)*fg));bg=q;bgT=mt;}
      else if(gt<1e8f){V col,sh;float ink;groundCol(S,gp,gn,gt*pa*1.2f/max(.12f,-rd.y+.02f)*.45f,col,sh,ink);float d=dot(gn,L)-L.y+.45f+.12f*(n2(gp.x*2,gp.z*2)-.5f);float li=sst(.12f,.16f,d);bool shd=false;if(gt<60)for(auto&f:S.f){if(occl(f->b,gp+V(0,.01f,0),norm(V(L.x,max(L.y,.5f),L.z)),12)){shd=true;break;}}if(shd)li=0;V q=mix(sh*m.shd*.92f,col*m.key,li);
        if(S.glowR>0){float gd=len(gp-S.glowP);float k=clampf(1-gd/S.glowR);k=floorf(k*4+.35f*TF.at(gp.x*.2f,gp.z*.2f))/4;q=q+(col*S.glowC)*(k*(shd?.4f:1.f));}
        q=mix(q,hex(0x3b2036)*m.shd,ink);float fg=1-expf(-gt*.0085f);q=mix(q,fogc,fg);bg=q;bgT=gt;}
      else if(rd.y<=-.055f)bg=fogc;
      if(S.glowR>0&&bgT>1e8f){}
      }
    bc[j*BW+i]=bg;bt[j*BW+i]=bgT;}
  if(!S.abstractBg)paint(bc,BW,BH,max(1,(int)(H/1080.f*2.6f+.5f)));
  #pragma omp parallel for schedule(dynamic,6)
  for(int j=0;j<H;j++)for(int i=0;i<W;i++){V rd=P.ray(i+.5f,j+.5f),ro=P.p;GP&g=F.g[j*W+i];{float x=clampf((i+.5f)/BS-.5f,0,BW-1.01f),y=clampf((j+.5f)/BS-.5f,0,BH-1.01f);int a=(int)x,b=(int)y,a1=min(a+1,BW-1),b1=min(b+1,BH-1);float u=x-a,v=y-b;g.col=mix(mix(bc[b*BW+a],bc[b*BW+a1],u),mix(bc[b1*BW+a],bc[b1*BW+a1],u),v);g.t=bt[(j/BS)*BW+i/BS];g.id=0;}
    // --- rocks
    for(auto&r:rb){if(i<r.x0||i>r.x1||j<r.y0||j>r.y1)continue;const RockG&G=rockG(r.r->seed);const Rock&k=*r.r;V o=k.R.l(ro-k.p)/k.s,d=k.R.l(rd)/k.s;float a=0,b=g.t;int fi=-1;bool ok=true;for(int q=0;q<14;q++){float dn=dot(d,G.n[q]),no=G.d[q]-dot(o,G.n[q]);if(fabsf(dn)<1e-7f){if(no<0){ok=false;break;}continue;}float t=no/dn;if(dn<0){if(t>a){a=t;fi=q;}}else b=min(b,t);if(a>b){ok=false;break;}}
      if(!ok||fi<0||a>=g.t)continue;V n=k.R.w(G.n[fi]);V p=ro+rd*a;V lp=o+d*a;float tx=n3(lp*4+V(k.seed));float dd=dot(n,L)+(tx-.5f)*.1f;V c=k.kind?hex(0x8a5a4c):hex(0xcf9468),s=k.kind?hex(0x4a3046):hex(0x71485f);V q=mix(s*m.shd,c*m.key,sst(m.th,m.th+.04f,dd));q=mix(q,hex(0xf7cd9a)*m.key,sst(.78f,.8f,dd));if(S.glowR>0){float kk=clampf(1-len(p-S.glowP)/S.glowR)*max(0.f,dot(n,norm(S.glowP-p)));q+=c*S.glowC*(sst(.12f,.18f,kk)*.7f);}float fg=1-expf(-a*.0085f);q=mix(q,fogc,fg);g.t=a;g.n=n;g.col=q;g.id=50000+(k.seed&1023)*16+fi;g.ink=0;g.em=V(0);}
    // --- fighters
    for(size_t fi=0;fi<S.f.size();fi++){Fighter&f=*S.f[fi];Act A;float t0,t1;if(!gather(f.b,ro,rd,A,t0,t1))continue;if(t0>g.t)continue;const Prim*q=nullptr;float t=march(f.b,ro,rd,t0,min(t1,g.t),A,&q);if(t<0||!q)continue;V p=ro+rd*t;float e=max(.0009f,t*pa*.7f);V n(0);static const V tt[4]={{1,-1,-1},{-1,-1,1},{-1,1,-1},{1,1,1}};for(auto&k:tt)n+=k*bodyD(f.b,A,p+k*e,nullptr);n=norm(n);
      Surf s=shadeMat(f,*q,p,n,t*pa*.75f);bool face=(q->mat==FACE||q->mat==OFACE)&&q->tag!=9;V N=n;if(face){V hd=f.s.H.z;N=norm(n*.62f+norm(n*V(1,.35f,1)+hd*.2f)*.38f);}
      float d=dot(N,L)+clampf(s.off,-.5f,.5f)*.17f;if(face)d=.6f;float lit=sst(m.th-.018f,m.th+.018f,d);
      if(lit>0){V sp=p+n*.012f+L*.01f;for(auto&o:S.f)if((o.get()==&f||len(o->b.bc-p)<o->b.br+5)&&occl(o->b,sp,L,o.get()==&f?(face?.12f:.55f):9)){lit=0;break;}}
      V c=mix(s.sh*m.shd,s.col*m.key,lit);
      if(STYLE){V full=s.col*m.key,dk=s.sh*m.shd;if(s.ink>0){full=mix(full,s.sh*.2f,s.ink>.3f?1:0);dk=mix(dk,s.sh*.2f,s.ink>.3f?1:0);}g.t=t;g.n=n;g.col=full;g.sh=dk;g.em=s.em;g.id=(int)(fi+1)*1000+(q->mat==FACE&&q->grp==3?2:q->grp)*4+(q->mat==TOQUE?q->grp:0);g.ink=face?2:1;continue;}
      V hv=norm(L-rd);float sp=s.spec*sst(.93f,.95f,dot(n,hv));c+=V(1,.95f,.85f)*(sp*.35f);
      // rim
      V bl=norm(V(-L.x*.9f,.35f,-.75f*sgn(L.z)));V bw=norm(P.r*(-sgn(dot(L,P.r))*.85f)+P.u*.35f+P.f*.45f);(void)bl;float fz=1+dot(n,rd);float rim=sst(.66f,.69f,fz+.35f*dot(n,bw)-.22f)*sst(0.f,.1f,dot(n,bw));c=mix(c,(s.col*.45f+V(.55f))*m.rim,rim*m.rimA*(face?0.f:.55f*S.m.sky2*(S.m.skyB==1)));
      if(S.glowR>0){V gd=S.glowP-p;float gl=len(gd);float kk=clampf(1.25f-gl/S.glowR)*sst(.10f,.16f,dot(n,gd/gl)+s.off*.3f);c+=(s.col*.8f+V(.06f))*S.glowC*(sst(.12f,.15f,kk)*.40f);}
      if(q->mat==BOOT&&q->tag==2)rim=0;
      if(s.ink>0)c=mix(c,s.sh*.22f+V(.012f,.006f,.018f),s.ink);
      g.t=t;g.n=n;g.col=c;g.em=s.em;g.id=(int)(fi+1)*1000+(q->mat==FACE&&q->grp==3?2:q->grp)*4+(q->mat==TOQUE?q->grp:0);g.ink=1;}
    F.c[j*W+i]=g.col;}
  if(STYLE){ // shadows are cut from the 2D silhouette of each part, never from 3D form
    #pragma omp parallel for schedule(dynamic,8)
    for(int j=0;j<H;j++)for(int i=0;i<W;i++){GP&g=F.g[j*W+i];if(g.id<1000||g.id>=50000)continue;float z=P.k/max(g.t,.1f);bool sh=false;float lx=L.x*P.r.x+L.y*P.r.y+L.z*P.r.z;int dir=lx>0?1:-1;
      if(g.ink<1.5f){float k=((g.id/4)%250)<20?.030f:.036f;for(int q=1;q<=3&&!sh;q++){int x=i-(int)(dir*k*z*q/3.f*.85f),y=j+(int)(k*z*q/3.f*.55f);if(x<0||y<0||x>=W||y>=H)continue;int o=F.g[y*W+x].id;if(o!=g.id&&(o/1000!=g.id/1000||F.g[y*W+x].t>g.t+.01f))sh=true;}}
      // drop shadow from whatever overlaps this part (hair on brow, jaw on neck, arm on chest)
      {float k=g.ink>1.5f?.010f:.030f;for(int q=1;q<=2&&!sh;q++){int x=i+(int)(dir*k*z*q*.25f),y=j-(int)(k*z*q*.5f);if(x<0||y<0||x>=W||y>=H)continue;const GP&o=F.g[y*W+x];if(o.id!=g.id&&o.id/1000==g.id/1000&&o.t<g.t-.012f)sh=true;}}
      F.c[j*W+i]=sh?g.sh:g.col;}
  }
  if(STYLE==2){vector<V>o(F.c);for(int j=0;j<H;j++)for(int i=0;i<W;i++){const GP&g=F.g[j*W+i];if(!g.id)continue;bool e=false;static const int D[4][2]={{1,0},{0,1},{-1,0},{0,-1}};for(int q=0;q<4;q++){int x=min(W-1,max(0,i+D[q][0])),y=min(H-1,max(0,j+D[q][1]));const GP&h=F.g[y*W+x];int a=g.id>=50000?g.id/16:g.id/1000,b=h.id>=50000?h.id/16:h.id/1000;if(a!=b&&h.t>g.t)e=true;else if(h.id!=g.id&&q<2&&g.id<50000&&h.id/1000==g.id/1000&&fabsf(h.t-g.t)>.03f)e=true;}if(e)o[j*W+i]=g.col*.10f+V(.012f,.006f,.02f);}F.c.swap(o);return;}
  // --- ink pass
  {vector<V>o(F.c);float rad=(STYLE?1.35f:1.05f)*(H/1080.f)*S.inkS;static const int NS=12;
  #pragma omp parallel for schedule(dynamic,8)
  for(int j=0;j<H;j++)for(int i=0;i<W;i++){const GP&g=F.g[j*W+i];float sil=0,in=0;V dark=g.col;float dt=g.t;auto G=[&](float x,float y)->const GP&{return F.g[clampf(j+y,0,H-1)<0?0:(int)clampf(j+y+.5f,0,H-1)*W+(int)clampf(i+x+.5f,0,W-1)];};
    float wn=.85f+.35f*TF.at(i*.0021f,j*.0021f);float dist=g.id?g.t:1e9;
    for(int k=0;k<NS;k++){float a=k*6.2831853f/NS;float cx=cosf(a),sy=sinf(a);for(int q=1;q<=2;q++){float r=rad*wn*(q==1?.9f:1.65f);const GP&h=G(cx*r,sy*r);if(h.id==g.id&&(g.id==0||g.id>=50000))continue;bool ch=(g.id&&g.id<50000)||(h.id&&h.id<50000);float tm=min(g.t,h.t);
        if(q==2){ // outer contour, heavier
          bool a1=(g.id/1000)!=(h.id/1000);if(g.id>=50000&&h.id>=50000)a1=(g.id/16!=h.id/16);if(!a1)continue;float far=g.id>=50000||h.id>=50000?sst(26,8,tm):sst(16,3.5f,tm)*.85f+.15f;sil+=far*(ch?1.f:.7f);dark=h.t<dt?h.col:g.col;}
        else{float far=sst(34,9,tm);if(h.id!=g.id){in+=far*(ch?1.f:.55f)*(fabsf(h.t-g.t)>.012f||dot(h.n,g.n)<.80f?1.f:.0f);}else if(ch&&!STYLE){if(fabsf(h.t-g.t)>.045f+.01f*g.t*.4f)in+=far;else if(dot(h.n,g.n)<.10f)in+=.5f*far;}}}}
    float a=max(sst(1.2f,4.6f,sil),sst(2.2f,6.0f,in)*.92f);(void)dist;if(a>0){V k=dark*.10f+V(.010f,.005f,.016f);o[j*W+i]=mix(o[j*W+i],k,a);}
    }
  F.c.swap(o);}
}
