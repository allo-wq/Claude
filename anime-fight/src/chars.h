// Pose, skeleton, the two fighters and their hand-painted materials.
#pragma once
#include "core.h"
struct Pose{V pos;float yaw=0,pitch=0,roll=0,hip=.95f,bend=0,twist=0,side=0,hy=0,hp=0,hr=0;
  V hL{.33f,.84f,.08f},hR{-.33f,.84f,.08f},eL{.5f,0,-1},eR{-.5f,0,-1},fL{.13f,0,.02f},fR{-.13f,0,-.02f},kL{.15f,0,1},kR{-.15f,0,1};
  float fpL=0,fpR=0,cL=.45f,cR=.45f,iL=0,iR=0,rL=0,rR=0,wL=0,wR=0;
  float eye=1,brow=0,browY=0,lx=0,ly=0,mo=0,mw=1,smirk=0,teeth=0,glow=0,twitch=0;
  V wind{0,0,0};float wave=1;};
static_assert(sizeof(Pose)%4==0,"");
static inline Pose lerpP(const Pose&a,const Pose&b,float t){Pose r;const float*x=(const float*)&a,*y=(const float*)&b;float*z=(float*)&r;for(size_t i=0;i<sizeof(Pose)/4;i++)z[i]=x[i]+(y[i]-x[i])*t;return r;}
struct Dim{float sw,ul,fl,th,sh,hw,base,shy,ny,hy,ank;};
struct Skel{V pel,base,neck,head,sh[2],el[2],wr[2],hp[2],kn[2],an[2];M R,C,H,Ha[2],F[2],Ua[2],Fa[2],Th[2],Sn[2];};
static V ik(V a,V&t,float l1,float l2,V hint){V d=t-a;float L=len(d),mx=(l1+l2)*.998f;if(L>mx){d=d*(mx/L);t=a+d;L=mx;}if(L<fabsf(l1-l2)+.02f){L=fabsf(l1-l2)+.02f;}
  V n=norm(d);float x=(l1*l1-l2*l2+L*L)/(2*L),y=sqrtf(max(0.f,l1*l1-x*x));V h=norm(hint-n*dot(hint,n));return a+n*x+h*y;}
static Skel skel(const Pose&p,const Dim&D){Skel s;s.R=Ry(p.yaw)*Rx(p.pitch)*Rz(p.roll);s.pel=p.pos+V(0,p.hip,0);
  auto W=[&](V q){return s.pel+s.R.w(q-V(0,p.hip,0));};
  s.C=s.R*(Ry(p.twist)*Rx(p.bend)*Rz(p.side));s.base=s.pel+s.R.w(V(0,D.base,0));s.neck=s.base+s.C.w(V(0,D.ny,-.005f));s.H=s.R*(Ry(p.hy)*Rx(p.hp)*Rz(p.hr));s.head=s.neck+s.H.w(V(0,D.hy,.025f));
  for(int i=0;i<2;i++){float g=i?-1:1;s.sh[i]=s.base+s.C.w(V(g*D.sw,D.shy,0));s.wr[i]=W(i?p.hR:p.hL);s.el[i]=ik(s.sh[i],s.wr[i],D.ul,D.fl,s.R.w(i?p.eR:p.eL));
    s.hp[i]=s.pel+s.R.w(V(g*D.hw,-.03f,0));V f=i?p.fR:p.fL;s.an[i]=W(f+V(0,D.ank,0));s.kn[i]=ik(s.hp[i],s.an[i],D.th,D.sh,s.R.w(i?p.kR:p.kL));
    V d=norm(s.wr[i]-s.el[i]);V in=s.C.w(V(-g,0,0));in=in-d*dot(in,d);if(len(in)<.15f)in=s.C.w(V(0,-1,0));in=norm(in-d*dot(in,d));
    float r=(i?p.rR:p.rL)*-g;V sd=cross(d,in);in=in*cosf(r)+sd*sinf(r);float w=i?p.wR:p.wL;V d2=d*cosf(w)+in*sinf(w),in2=in*cosf(w)-d*sinf(w);
    s.Ha[i]=M{cross(d2,in2),d2,in2}; // y along fingers, z palm normal
    s.Ua[i]=frameY(s.el[i]-s.sh[i],s.C.z);s.Fa[i]=M{norm(cross(d,in)),d,in};s.Th[i]=frameY(s.kn[i]-s.hp[i],s.R.z);s.Sn[i]=frameY(s.an[i]-s.kn[i],s.R.z);
    M y=s.R;float fp=i?p.fpR:p.fpL;s.F[i]=y*(Ry(g*.18f)*Rx(fp));}
  return s;}
enum Mat{SKIN,FACE,HAIR,VEST,SASH,PANTS,WRAP,BOOT,COAT,GOLD,OSKIN,OFACE,OHAIR,JACK,APRON,OPANT,CLOG,TOQUE,BREAD,BAG,SCARF,GHOST};
static void hand(Body&b,int g,int mat,V w,const M&H,float s,float curl,float idx,int side){ // palm + articulated fingers
  b.gk[g]=.014f*s;V o=w;V c=w+H.w(V(0,.048f*s,0));b.bx(g,mat,c,V(.026f,.034f,.008f)*s,.012f*s,H,o);
  float sd=side?-1:1;
  for(int f=0;f<4;f++){float x=(-.031f+.0205f*f)*s*-sd;float L=(f==0?.92f:f==1?1.05f:f==2?1.f:.8f)*s;float cu=clampf(curl+(f==0?idx:0)+(curl<.8f?.06f*f:0),-.1f,1.f);V a=w+H.w(V(x,.088f*s,.002f));float an=0;
    float sg[3]={.042f,.028f,.022f},tb[3]={1.45f,1.75f,1.0f};float r=.0118f*s;
    for(int k=0;k<3;k++){an+=cu*tb[k];V d=H.w(V((x*.9f)*(1-cu)*(k==0?1:.4f)/.1f*.2f,cosf(an),sinf(an)));V e=a+norm(d)*(sg[k]*L);b.rc(g,mat,a,e,r,r*.9f,H,o,V(0),1,f+1);a=e;r*=.93f;}}
  V a=w+H.w(V(.03f*sd,.022f,.008f)*s);V e1=w+H.w(mix(V(.066f*sd,.058f,.016f),V(.042f*sd,.055f,.034f),curl)*s),e2=w+H.w(mix(V(.082f*sd,.094f,.022f),V(.008f*sd,.074f,.052f),curl)*s);
  b.rc(g,mat,a,e1,.016f*s,.0135f*s,H,o);b.rc(g,mat,e1,e2,.0135f*s,.0105f*s,H,o);}
// chain that follows gravity + wind
static vector<V> chain(V a,V dir,float L,int n,V wind,float t,float ph,float wave){vector<V>r{a};V d=norm(dir);float s=L/n;V g=V(0,-1,0)+wind;float sp=1+min(3.f,len(wind));
  V sidev=norm(cross(g,V(.3f,.2f,1)));V up=norm(cross(sidev,g));for(int i=0;i<n;i++){float k=(i+1.f)/n;d=norm(d+g*(.75f*k+.12f));float w=wave*k*.28f;V e=d+up*(w*sinf(t*5.5f*sp*.6f-i*.95f+ph))+sidev*(w*.6f*sinf(t*4.1f*sp*.6f-i*.7f+ph*2));a+=norm(e)*s;r.push_back(a);}return r;}
struct Fighter{Pose p;Skel s;Body b;int who=0;float t=0;float power=0;float singe=0;float bite=0;vector<V>tail;};
static const Dim DV{.195f,.285f,.265f,.455f,.45f,.09f,.10f,.405f,.475f,.158f,.085f};
static const Dim DO{.235f,.255f,.235f,.35f,.36f,.115f,.10f,.40f,.455f,.145f,.085f};
static void buildVesk(Fighter&f){Skel&s=f.s=skel(f.p,DV);Body&b=f.b;b=Body();b.id=1;const M&C=s.C;V B=s.base;auto T=[&](V q){return B+C.w(q);};auto H=[&](V q){return s.head+s.H.w(q);};
  float t=f.t;V wd=f.p.wind;float wv=f.p.wave;
  // torso (0)
  b.gk[0]=.06f;b.el(0,VEST,T({0,.30f,0}),V(.178f,.165f,.122f),C,B);b.rc(0,VEST,T({0,.18f,.0f}),s.pel+s.R.w({0,.03f,0}),.128f,.118f,C,B,C.z,.82f);
  b.el(0,VEST,T({.085f,.345f,.055f}),V(.095f,.075f,.07f),C,B);b.el(0,VEST,T({-.085f,.345f,.055f}),V(.095f,.075f,.07f),C,B);
  for(int i=0;i<2;i++){float g=i?-1:1;b.rc(0,VEST,T({g*.04f,.455f,-.02f}),T({g*.165f,.405f,-.01f}),.048f,.056f,C,B);}
  // collar (1)
  b.gk[1]=.02f;for(int i=0;i<2;i++){float g=i?-1:1;V q[4]={{g*.02f,.475f,-.088f},{g*.078f,.485f,-.05f},{g*.095f,.47f,.015f},{g*.06f,.42f,.085f}};for(int k=0;k<3;k++){V m=(q[k]+q[k+1])*.5f;b.rc(1,GOLD,T(q[k]),T(q[k+1]),.036f,.036f-.006f*k,C,B,C.w(norm(V(m.x,.0f,m.z))),.32f,1);}}
  // neck+head (2)
  b.gk[2]=.035f;b.rc(2,SKIN,s.neck-s.H.y*.05f,s.head+s.H.w({0,-.06f,-.02f}),.058f,.052f,s.H,s.head);
  b.el(2,FACE,H({0,.035f,-.012f}),V(.107f,.118f,.123f),s.H,s.head);b.rc(2,FACE,H({0,-.02f,.018f}),H({0,-.112f,.066f}),.088f,.026f,s.H,s.head);
  b.rc(2,FACE,H({.05f,-.055f,.02f}),H({.018f,-.112f,.062f}),.040f,.022f,s.H,s.head);b.rc(2,FACE,H({-.05f,-.055f,.02f}),H({-.018f,-.112f,.062f}),.040f,.022f,s.H,s.head);
  // nose + ears (own groups so they keep their shape)
  b.gk[3]=.012f;b.rc(3,FACE,H({0,.002f,.104f}),H({0,-.036f,.124f}),.007f,.0095f,s.H,s.head);
  for(int i=0;i<2;i++){float g=i?-1:1;b.el(4+i,FACE,H({g*.107f,-.012f,-.012f}),V(.014f,.036f,.022f),s.H*Ry(g*.35f),s.head,9);b.el(4+i,GOLD,H({g*.114f,-.055f,-.006f}),V(.008f,.015f,.008f),s.H,s.head);}
  // hair (8 cap, 9.. locks)
  b.gk[8]=.012f;b.el(8,HAIR,H({0,.056f,-.030f}),V(.116f,.112f,.122f),s.H,s.head);
  V tie=H({0,.125f,-.142f});
  for(int k=0;k<9;k++){float a=(k-4)/4.f;V st=H({a*.098f,.112f-.075f*a*a,.082f-.075f*fabsf(a)});V md=H({a*.112f,.175f-.10f*a*a,-.035f});b.rc(8,HAIR,st,md,.017f,.031f,s.H,s.head,V(0),1,k+1);b.rc(8,HAIR,md,tie,.031f,.02f,s.H,s.head,V(0),1,k+1);}
  b.rc(8,HAIR,H({.095f,.0f,-.045f}),H({.05f,-.055f,-.095f}),.03f,.022f,s.H,s.head,V(0),1,4);b.rc(8,HAIR,H({-.095f,.0f,-.045f}),H({-.05f,-.055f,-.095f}),.03f,.022f,s.H,s.head,V(0),1,7);
  b.gk[9]=0;{M K=frameY(s.H.w(norm(V(0,.55f,-1))),s.H.x);b.cy(9,GOLD,tie+K.y*.012f,.030f,.034f,.016f,.006f,K,tie);}
  // ponytail
  b.gk[10]=.03f;for(int k=0;k<5;k++){float a=k*1.2566f;V off=s.H.w(V(cosf(a)*.028f,sinf(a)*.018f,0));if(k==4)off=V(0);float L=k==4?.98f:.66f+.09f*k;auto c=chain(tie+off*.4f,s.H.w(V(cosf(a)*.16f,.62f,-1)),L,7,wd,t,k*.55f,wv);
    static const float rr[8]={.024f,.044f,.052f,.050f,.043f,.032f,.018f,.002f};for(int i=0;i<7;i++)b.rc(10,HAIR,c[i]+off*(.9f*(1-i/7.f)),c[i+1]+off*(.9f*(1-(i+1)/7.f)),rr[i],rr[i+1],s.H,s.head,V(0),1,k+20);if(k==4)f.tail=c;}
  // front strands
  struct L{V a,m,e;float r;};L ls[]={{{.052f,.118f,.082f},{.110f,.062f,.112f},{.114f,-.085f,.080f},.0165f},{{-.052f,.118f,.082f},{-.112f,.055f,.110f},{-.116f,-.105f,.074f},.0175f},{{.022f,.128f,.086f},{.052f,.098f,.136f},{.046f,.028f,.134f},.0125f},{{-.004f,.130f,.086f},{-.036f,.105f,.140f},{-.054f,.040f,.134f},.0135f}};
  int gi=11;V lw=s.H.l(wd)*.05f;for(auto&q:ls){b.gk[gi]=.008f;V e=q.e+lw+V(0,0,1)*(.007f*sinf(t*6+gi));V pr=q.a;for(int i=1;i<=9;i++){float u=i/9.f;V c=q.a*((1-u)*(1-u))+q.m*(2*u*(1-u))+e*(u*u);auto pf=[&](float v){return q.r*1.15f*(v<.3f?mixf(.7f,1.f,v/.3f):powf((1-v)/.7f,.8f))+.0008f;};float r0=pf(u-1/9.f),r1=pf(u);b.rc(gi,HAIR,H(pr),H(c),r0,r1,s.H,s.head,s.H.z,.45f,gi);pr=c;}gi++;}
  // arms
  for(int i=0;i<2;i++){int g=20+i*4;b.gk[g]=.035f;M&U=s.Ua[i];V sh=s.sh[i],el=s.el[i],wr=s.wr[i];b.el(g,SKIN,sh-C.y*.012f,V(.066f,.068f,.066f),C,sh);
    b.rc(g,SKIN,sh,el,.053f,.040f,U,sh,V(0),1,30);b.el(g,SKIN,mix(sh,el,.52f)+U.z*.014f,V(.043f,.082f,.043f),U,sh,30);
    b.rc(g,SKIN,el,mix(el,wr,.45f),.040f,.045f,s.Fa[i],el,V(0),1,31);b.gk[g+1]=.02f;b.rc(g+1,WRAP,mix(el,wr,.30f),mix(el,wr,.60f),.0485f,.044f,s.Fa[i],el);b.rc(g+1,WRAP,mix(el,wr,.6f),wr+s.Ha[i].y*.02f,.044f,.0315f,s.Fa[i],el);
    b.gk[g+1]=.015f;hand(b,g+2,SKIN,wr,s.Ha[i],1.12f,i?f.p.cR:f.p.cL,i?f.p.iR:f.p.iL,i);b.bx(g+3,WRAP,wr+s.Ha[i].w(V(0,.05f,0)),V(.036f,.017f,.0165f),.0095f,s.Ha[i],el,5);}
  // sash
  b.gk[30]=.012f;b.cy(30,SASH,s.pel+s.R.w({0,.085f,0}),.128f,.125f,.042f,.012f,s.R,s.pel,1.45f);
  V kn=s.pel+s.R.w({.115f,.085f,.085f});b.el(31,SASH,kn,V(.030f,.028f,.024f),s.R,s.pel,2);
  for(int k=0;k<2;k++){auto c=chain(kn,s.R.w(V(.35f+.3f*k,-.6f,.5f)),.44f+.1f*k,5,wd*.8f,t,k*1.7f+.6f,wv);b.gk[32+k]=.012f;for(int i=0;i<5;i++)b.rc(32+k,SASH,c[i],c[i+1],.021f+.0022f*i,.021f+.0022f*(i+1),s.R,s.pel,s.R.w(V(.5f,0,.8f)),.22f,3);}
  // trousers + wraps + boots
  b.gk[34]=.05f;b.el(34,PANTS,s.pel+s.R.w({0,-.01f,-.005f}),V(.148f,.10f,.122f),s.R,s.pel);
  for(int i=0;i<2;i++){int g=36+i*4;b.gk[g]=.05f;V h=s.hp[i],k=s.kn[i],a=s.an[i];b.rc(g,PANTS,h,mix(h,k,.55f),.098f,.104f,s.Th[i],h,V(0),1,i);b.rc(g,PANTS,mix(h,k,.55f),k,.104f,.082f,s.Th[i],h,V(0),1,i);b.rc(g,PANTS,k,mix(k,a,.36f),.082f,.090f,s.Sn[i],h,V(0),1,i);b.rc(g,PANTS,mix(k,a,.36f),mix(k,a,.52f),.090f,.062f,s.Sn[i],h,V(0),1,i);
    b.gk[g+1]=.02f;b.rc(g+1,WRAP,mix(k,a,.42f),a,.060f,.046f,s.Sn[i],k);M&F=s.F[i];auto P=[&](V q){return a+F.w(q);};
    b.gk[g+2]=.03f;b.rc(g+2,BOOT,P({0,.015f,-.005f}),P({0,-.035f,-.02f}),.052f,.05f,F,a);b.rc(g+2,BOOT,P({0,-.035f,.0f}),P({0,-.052f,.125f}),.050f,.034f,F,a);b.bx(g+3,GOLD,P({0,-.078f,.045f}),V(.034f,.004f,.092f),.007f,F,a,2);}
  // long coat tails: 5 strips
  b.gk[50]=.045f;for(int k=0;k<6;k++){float a=(-1.f+2.f*k/5)*2.05f;V d(sinf(a),0,-cosf(a));V st=s.pel+s.R.w(V(d.x*.125f,.10f,d.z*.105f));V nn=s.R.w(d);auto c=chain(st,s.R.w(V(d.x*.55f,-1,d.z*.55f)),.74f,6,wd*.9f,t,k*.5f+1,wv*.8f);
    for(int i=0;i<6;i++)b.rc(50,COAT,c[i],c[i+1],.050f+.008f*i,.050f+.008f*(i+1),s.R,s.pel,nn+norm(wd+V(1e-4f))*0.f,.19f,i);}
  b.done();}
static void buildOtto(Fighter&f){Skel&s=f.s=skel(f.p,DO);Body&b=f.b;b=Body();b.id=2;const M&C=s.C;V B=s.base;auto T=[&](V q){return B+C.w(q);};auto H=[&](V q){return s.head+s.H.w(q);};float t=f.t;V wd=f.p.wind;float wv=f.p.wave;
  b.gk[0]=.08f;b.el(0,JACK,T({0,.28f,-.005f}),V(.215f,.185f,.155f),C,B);b.el(0,JACK,T({0,.09f,.045f}),V(.232f,.195f,.200f),C,B);b.el(0,JACK,s.pel+s.R.w({0,.02f,.01f}),V(.20f,.13f,.17f),C,B);
  for(int i=0;i<2;i++){float g=i?-1:1;b.rc(0,JACK,T({g*.05f,.43f,-.02f}),T({g*.20f,.385f,-.01f}),.055f,.068f,C,B);}
  b.gk[1]=.03f;for(int k=0;k<8;k++){float a=k*.7854f,a2=a+.7854f;b.rc(1,SCARF,T({sinf(a)*.075f,.455f-.025f*cosf(a),cosf(a)*.072f}),T({sinf(a2)*.075f,.455f-.025f*cosf(a2),cosf(a2)*.072f}),.024f,.024f,C,B);}
  b.rc(1,SCARF,T({0,.425f,.09f}),T({.035f,.36f,.145f}),.02f,.028f,C,B,C.z,.5f);b.rc(1,SCARF,T({0,.425f,.09f}),T({-.04f,.37f,.14f}),.02f,.026f,C,B,C.z,.5f);
  // head: broad and round
  b.gk[2]=.04f;b.rc(2,OSKIN,s.neck-s.H.y*.05f,s.head+s.H.w({0,-.05f,-.02f}),.075f,.07f,s.H,s.head);
  b.el(2,OFACE,H({0,.03f,-.01f}),V(.114f,.118f,.118f),s.H,s.head);b.rc(2,OFACE,H({0,-.03f,.012f}),H({0,-.092f,.036f}),.098f,.060f,s.H,s.head);b.el(2,OFACE,H({.055f,-.055f,.045f}),V(.05f,.045f,.05f),s.H,s.head);b.el(2,OFACE,H({-.055f,-.055f,.045f}),V(.05f,.045f,.05f),s.H,s.head);
  b.gk[3]=.012f;b.el(3,OFACE,H({0,-.022f,.120f}),V(.021f,.019f,.022f),s.H,s.head,8);b.rc(3,OFACE,H({0,.02f,.104f}),H({0,-.015f,.115f}),.008f,.013f,s.H,s.head,V(0),1,8);
  for(int i=0;i<2;i++){float g=i?-1:1;b.el(4+i,OFACE,H({g*.116f,-.015f,-.01f}),V(.016f,.034f,.024f),s.H*Ry(g*.4f),s.head,9);
    b.gk[6+i]=.012f;V q[6]={{g*.004f,-.046f,.120f},{g*.035f,-.056f,.124f},{g*.068f,-.066f,.112f},{g*.098f,-.056f,.092f},{g*.113f,-.030f,.083f},{g*.100f,-.016f,.090f}};float r[6]={.013f,.0205f,.0185f,.0125f,.0075f,.003f};for(int k=0;k<5;k++)b.rc(6+i,OHAIR,H(q[k]),H(q[k+1]),r[k],r[k+1],s.H,s.head,V(0),1,k);
    b.gk[9+i]=.01f;b.rc(9+i,OHAIR,H({g*.108f,.045f,.012f}),H({g*.106f,-.022f,.030f}),.020f,.012f,s.H,s.head);
    b.rc(11+i,OHAIR,H({g*.020f,.043f-.012f*f.p.brow,.112f}),H({g*.072f,.052f+.010f*f.p.brow,.092f}),.0095f,.0075f,s.H,s.head);}
  b.gk[8]=.02f;b.el(8,OHAIR,H({0,.02f,-.04f}),V(.114f,.095f,.098f),s.H,s.head);
  // toque
  M K=s.H*(Rx(-.10f)*Rz(.10f));V tb=H({0,.105f,-.012f});b.cy(13,TOQUE,tb,.108f,.112f,.036f,.008f,K,tb,1,1);b.gk[14]=.035f;float wob=.012f*sinf(t*4)*min(1.f,len(wd)+.3f);V wl=K.l(wd)*.05f;
  auto Q=[&](V q){return tb+K.w(q+V(wob+wl.x,0,wl.z)*(q.y*4));};b.el(14,TOQUE,Q({0,.115f,0}),V(.125f,.085f,.125f),K,tb);for(int k=0;k<7;k++){float a=k*.8976f+.2f;b.el(14,TOQUE,Q({cosf(a)*.085f,.125f+.018f*(k%2),sinf(a)*.085f}),V(.072f,.066f,.072f),K,tb);}b.el(14,TOQUE,Q({.01f,.185f,-.01f}),V(.095f,.055f,.095f),K,tb);
  for(int i=0;i<2;i++){int g=20+i*4;b.gk[g]=.035f;M&U=s.Ua[i];V sh=s.sh[i],el=s.el[i],wr=s.wr[i];b.el(g,JACK,sh,V(.082f,.082f,.082f),U,sh,30);b.rc(g,JACK,sh,mix(sh,el,.92f),.076f,.066f,U,sh,V(0),1,30);
    b.gk[g+1]=.02f;{M Kk=frameY(el-sh,C.z);b.cy(g+1,JACK,mix(sh,el,.90f),.063f,.066f,.018f,.010f,Kk,sh,1,31);}
    b.gk[g+2]=.03f;b.rc(g+2,OSKIN,mix(sh,el,.8f),el,.052f,.05f,U,sh);b.rc(g+2,OSKIN,el,mix(el,wr,.4f),.052f,.060f,s.Fa[i],el,V(0),1,33);b.rc(g+2,OSKIN,mix(el,wr,.4f),wr,.060f,.038f,s.Fa[i],el,V(0),1,33);
    hand(b,g+3,OSKIN,wr,s.Ha[i],1.30f,i?f.p.cR:f.p.cL,i?f.p.iR:f.p.iL,i);}
  b.gk[34]=.05f;for(int i=0;i<2;i++){V h=s.hp[i],k=s.kn[i],a=s.an[i];int g=36+i*4;b.gk[g]=.05f;b.rc(g,OPANT,h,k,.115f,.088f,s.Th[i],h);b.rc(g,OPANT,k,mix(k,a,.88f),.088f,.078f,s.Sn[i],k);M&F=s.F[i];auto P=[&](V q){return a+F.w(q);};
    b.gk[g+1]=.0f;b.rc(g+1,OSKIN,mix(k,a,.8f),P({0,-.02f,0}),.046f,.045f,F,a);b.gk[g+2]=.035f;b.rc(g+2,CLOG,P({0,-.038f,-.045f}),P({0,-.035f,.07f}),.043f,.056f,F,a);b.rc(g+2,CLOG,P({0,-.035f,.07f}),P({0,-.045f,.135f}),.054f,.030f,F,a);b.bx(g+3,BOOT,P({0,-.076f,.03f}),V(.036f,.004f,.095f),.007f,F,a,2);}
  // apron skirt
  b.gk[50]=.05f;for(int k=0;k<5;k++){float a=(k-2)*.42f;V d(sinf(a),0,cosf(a));V st=s.pel+s.R.w(V(d.x*.205f,.03f,d.z*.205f-.0f));auto c=chain(st,s.R.w(V(d.x*.25f,-1,d.z*.25f)),.50f,4,wd*.55f+s.R.w(V(0,0,.10f)),t,k*.4f,wv*.5f);for(int i=0;i<4;i++)b.rc(50,APRON,c[i],c[i+1],.062f,.066f,s.R,s.pel,s.R.w(d),.2f,i);}
  // bread, carried in the left arm
  {V w=s.wr[0]+s.Ha[0].w(V(0,.05f,.045f));V d=C.w(norm(V(.30f,.93f,.12f)));V mth=H({.004f,-.088f,.125f});float bl=1.4f*0+.62f;if(f.bite>0)d=norm(mix(d,norm(mth-w),f.bite));M K2=frameY(d,C.z);V a=w-d*.30f,e=w+d*.40f;if(f.bite>0){a=mix(a,mth-d*bl,f.bite);e=mix(e,mth,f.bite);}
    b.gk[56]=.02f;b.rc(56,BREAD,a,mix(a,e,.5f),.030f,.050f,K2,a,V(0),1,0);b.rc(56,BREAD,mix(a,e,.5f),e,.050f,.028f,K2,a);if(f.bite<.5f){b.gk[57]=.01f;b.cy(57,BAG,mix(a,e,.33f),.050f,.066f,.20f,.004f,K2,a);}}
  b.done();}
// ------------------------------------------------ painted materials
struct Surf{V col,sh;float off=0;float ink=0;V em;float spec=0;float ghost=0;};
static inline float stroke(float d,float w,float px){return 1-sst(w-px,w+px,fabsf(d));}
static inline float segd(float x,float y,float ax,float ay,float bx,float by,float&h){float px=x-ax,py=y-ay,vx=bx-ax,vy=by-ay;h=clampf((px*vx+py*vy)/(vx*vx+vy*vy+1e-12f));px-=vx*h;py-=vy*h;return sqrtf(px*px+py*py);}
static inline void lay(V&c,V k,float a){c=mix(c,k,clampf(a));}
static void face(const Fighter&f,V q,float px,Surf&o){ if(q.z<.02f)return;const Pose&p=f.p;bool O=f.who==1;float u=q.x,v=q.y;float au=fabsf(u),g=sgn(u);V ink=hex(O?0x3a1a12:0x1c0d16);
  px=max(px,.0004f);float blk=0;
  float cx=O?.043f:.044f,cy=O?.008f:.002f,w=O?.0215f:.0300f,hh=O?.0165f:.0250f,sl=O?-.06f:.20f;
  float x=(au-cx),y=v-cy; float op=p.eye*(1-(g>0?p.twitch*.35f:0));float k=max(0.f,1-(x/w)*(x/w));float yu=hh*.95f*op*sqrtf(k)*(1-.22f*x/w)+sl*x,yl=-hh*.62f*min(1.f,op*1.1f)*powf(k,.7f)+sl*x*.6f;
  if(O){yu=min(yu,hh*(.42f+.6f*max(0.f,p.eye-.75f)*2)+sl*x);} // heavy lids
  float in=sst(-px,px,min(yu-y,y-yl))*(fabsf(x)<w);
  if(in>0&&op>.08f){V wh=mix(hex(0xf6f3ee),hex(0xb7b3cc),sst(yu-.010f,yu-.002f,y));float ix=x*g-p.lx*.011f+(O?0:-g*.002f),iy=y-p.ly*.008f-.0015f;float ir=O?.0062f:.0128f;float rx=ix/ir,ry=iy/(ir*(O?1:1.30f));float r=sqrtf(rx*rx+ry*ry);
    V ic=O?hex(0x3a2a22):mix(hex(0xffb13a),hex(0x8a2f12),sst(-.7f,.8f,ry));if(!O){ic=mix(ic,hex(0xffe08a),sst(.2f,.0f,fabsf(r-.72f))*.6f*(ry<0));if(p.glow>0)ic=mix(ic,V(.55f,2.2f,2.6f),p.glow);}
    lay(wh,ic,1-sst(1-px/ir,1+px/ir,r));if(!O){lay(wh,ink,(1-sst(.42f-px/ir,.42f+px/ir,r))*(1-p.glow*.7f));lay(wh,ink,stroke(r-1,.09f,px/ir));}
    float hx=ix+.0045f,hy=iy-.0058f;if(!O)lay(wh,V(1.3f),1-sst(.0031f-px,.0031f+px,sqrtf(hx*hx+hy*hy)));float jx=ix-.0045f,jy=iy+.0065f;if(!O)lay(wh,V(1.0f),1-sst(.0015f-px,.0015f+px,sqrtf(jx*jx+jy*jy)));
    lay(o.col,wh,in);lay(o.sh,wh*V(.62f,.6f,.78f),in);o.em+=V(.1f,1.2f,1.5f)*(p.glow*in*.8f*(r<1));}
  float ax=clampf(x/w,-1,1);float th=O?.0017f:mixf(.0014f,.0044f,sst(-1,.8f,ax));if(x>-w-.002f&&x<w+(O?.001f:.007f)){float yy=x>w?sl*w+(x-w)*.55f:yu;blk=max(blk,stroke(y-yy-(O?0:.001f),th*(x>w?1-(x-w)/.007f:1),px));}
  if(fabsf(x)<w*.8f&&x>-w*.3f)blk=max(blk,stroke(y-yl,O?.0009f:.0012f,px)*.9f);
  if(!O&&fabsf(x+.001f)<w*.75f)blk=max(blk,stroke(y-(yu+.0062f),.0007f,px)*.7f);   // lid crease
  if(O){ // bags under the eyes, crow's feet
    if(fabsf(x)<w*.8f)blk=max(blk,stroke(y-(yl-.0065f+.10f*x*x/w),.0007f,px)*.55f);}
  else{ // brows
    float bx=x+.004f,by=.0315f+p.browY*.008f+bx*(.12f+p.brow*.50f)-bx*bx*4.0f;float bt=.0056f*sst(.047f,.012f,bx)*(1-.25f*sst(-.02f,-.035f,bx));if(bx>-.033f&&bx<.043f){float a=stroke(y-by,bt,px);lay(o.col,hex(0x0f4a50),a);lay(o.sh,hex(0x0a2c3a),a);}
    if(p.brow>.6f)blk=max(blk,stroke(au-.0075f+.15f*(v-.03f),.0008f,px)*(v>.022f&&v<.045f)*.7f);
    // storm marks: two slashes on the left cheek
    float h;for(int i=0;i<2;i++){float d=segd(u,v,.040f+i*.017f,-.030f-i*.002f,.052f+i*.016f,-.060f+i*.006f,h);float a=1-sst(.0032f*(1-h)+.0004f-px,.0032f*(1-h)+.0004f+px,d);lay(o.col,hex(0x3fd6d0),a);lay(o.sh,hex(0x1f7f95),a);o.em+=V(.1f,1.3f,1.5f)*(a*f.power);}
    // nose shadow, cheek line
    float nh;float nd=segd(u,v,-.0055f,-.0455f,.004f,-.0465f,nh);blk=max(blk,(1-sst(.0009f-px,.0009f+px,nd))*.8f);}
  // mouth
  if(!O){float my=-.0735f,mw=.026f*p.mw;float xx=u/mw;if(fabsf(xx)<1.02f){float cv=p.smirk*(.0048f*xx+.0035f*xx*xx);float up=my+cv+.0035f*(1-xx*xx)*p.mo+.0006f,lo=my+cv-p.mo*.034f*powf(max(0.f,1-xx*xx),.55f);float y=v;
      if(p.mo>.06f){float a=sst(-px,px,min(up-y,y-lo));V m=hex(0x5a1420);float tg=sst(lo+.012f*p.mo+.002f,lo+.010f*p.mo,y);lay(m,hex(0xc6525a),tg);float te=max(sst(up-.0062f-px,up-.0062f+px,y),p.teeth*(1.f));lay(m,hex(0xf4f0ea),te);if(p.teeth>.5f){lay(m,hex(0x8a6a78),stroke(y-(up+lo)*.5f,.0007f,px));lay(m,hex(0x8a6a78),stroke(fr(u/.0068f)-.5f,.05f,px/.0068f)*.6f);}lay(o.col,m,a);lay(o.sh,m*.55f,a);blk=max(blk,max(stroke(y-up,.0013f,px),stroke(y-lo,.0012f,px)));}
      else blk=max(blk,stroke(y-my-cv,.0014f*(1-.7f*xx*xx),px));}
    if(p.mo>.5f){float d=fabsf(au-(.040f+.12f*(-.055f-v)));if(v<-.045f&&v>-.088f)blk=max(blk,(1-sst(.0007f,.0007f+px*2,d))*.6f);}
  }else{ if(p.mo>.05f){float d=len(V(u/.016f,(v+.092f)/(.011f*p.mo),0));float a=1-sst(1-.15f,1.05f,d);lay(o.col,hex(0x5a1a1c),a);lay(o.sh,hex(0x3a0f16),a);}
    else if(au<.018f)blk=max(blk,stroke(v+.088f-.10f*fabsf(u)*0,.0012f*(1-au/.024f),px)*.9f);
    // rosy cheeks
    float d=len(V((au-.066f)/.024f,(v+.026f)/.014f,0));lay(o.col,hex(0xf08a70),(1-sst(.6f,1.05f,d))*.55f);
    if(au>.056f&&au<.077f){float s=fr((au+v*.35f)/.0062f);if(fabsf(v+.026f)<.005f)blk=max(blk,stroke(s-.5f,.07f,px/.0062f)*.55f);}
    if(p.twitch>.01f){float vx=u-.078f,vy=v-.052f;float d=min(min(fabsf(vx-.4f*vy*vy*60),fabsf(vy-.3f*vx)),9.f);if(vx*vx+vy*vy<.00014f)blk=max(blk,stroke(d,.0012f,px)*p.twitch);}}
  lay(o.col,ink,blk);lay(o.sh,ink,blk);}
static float folds(V l,float s,float seed){ // hand-drawn looking cloth creases
  float n=n3(l*s+V(seed));float m=n3(l*(s*.55f)+V(seed+9));return (n-.5f)*1.1f+(m-.5f)*.5f;}
static Surf shadeMat(const Fighter&f,const Prim&q,V p,V n,float px){Surf o;V l=q.R.l(p-q.o);auto set=[&](unsigned a,unsigned b){o.col=hex(a);o.sh=hex(b);};auto ov=[&](unsigned a,unsigned b,float k){lay(o.col,hex(a),k);lay(o.sh,hex(b),k);};
  auto line=[&](float a){o.ink=max(o.ink,clampf(a));};V nl=q.R.l(n);
  switch(q.mat){
  case SKIN:case FACE:set(0xc98254,0x82432f);
    if(q.mat==FACE){if(q.tag==9){float d=len(V(l.y+.012f,l.z+.012f,0));line(stroke(d-.018f,.0014f,px)*.7f);}else face(f,l,px,o);}
    if(q.tag==30){ // storm tattoo bands on the upper arm
      float a=atan2f(l.x,l.z);float zz=fabsf(fr(a*1.5915f)-.5f)*.045f;float y=l.y-.135f-zz;float k=max(stroke(y,.0085f,px),stroke(y-.028f,.0038f,px));lay(o.col,hex(0x2bb7bd),k);lay(o.sh,hex(0x17657f),k);o.em+=V(.1f,1.4f,1.7f)*(k*f.power);
      o.off+=.10f*sinf(l.y*38);}
    if(q.tag==31)o.off+=.12f*sinf(atan2f(l.x,l.z)*2+l.y*20);
    break;
  case HAIR:{set(0x2fc4bd,0x146a86);float a=q.tag>=20?q.tag*1.7f:q.tag*2.1f;float s;if(q.tag>=20){V d=p-q.a;V tn=norm(q.ba);V sd=norm(cross(tn,V(.2f,.3f,1)));float an=atan2f(dot(n,sd),dot(n,cross(tn,sd)));s=n2(an*3.2f+a,dot(d,tn)*4+a);float s2=n2(an*8+a,dot(d,tn)*3);o.off+=(s-.5f)*.9f+(s2-.5f)*.35f;line(sst(.80f,.86f,s2)*.55f);}
    else{s=n2(l.x*95+a,l.z*14);o.off+=(s-.5f)*.7f;float y=l.y-.112f+.012f*fabsf(sinf(l.x*130));if(q.tag&&q.tag<11)lay(o.col,hex(0xc8fff0),stroke(y,.0085f,px*2)*(l.z>-.05f)*.9f);line(sst(.80f,.88f,n2(l.x*170+3,l.z*9))*.4f);}
    o.em+=V(.01f,.12f,.16f)*f.power;break;}
  case VEST:{set(0x3a3a7e,0x1f1c50);o.off+=folds(l,13,1)*.55f;
    float ed=.018f+.42f*max(0.f,l.y-.13f);float e=fabsf(l.x)-ed;if(l.z>0&&l.y>.10f){float in=1-sst(-px,px,e);ov(0xc98254,0x82432f,in);if(in>.5f){float r=0;r=max(r,stroke(l.x,.0013f,px)*(l.y<.36f));float py=l.y-.275f+.9f*l.x*l.x*8;r=max(r,stroke(py,.0013f,px)*(fabsf(l.x)>.012f));line(r*.75f);}ov(0xe0954a,0x9a4f34,stroke(e-.007f,.0075f,px));line(stroke(e+.0005f,.0012f,px)*.9f);line(stroke(e-.0145f,.0010f,px)*.8f);}
    if(l.z>0&&l.y<=.10f){line(stroke(l.x-.018f,.0012f,px));ov(0xe0954a,0x9a4f34,stroke(l.x-.009f,.0075f,px));}
    float ar=fabsf(l.x)-.165f;ov(0xe0954a,0x9a4f34,stroke(ar,.007f,px)*(l.y>.2f));
    if(l.z<0){ // storm-coil emblem on the back
      float x=l.x,y=l.y-.29f,r=sqrtf(x*x+y*y),a=atan2f(y,x);float sp=fr((a/6.2832f)-r*24);float k=(r<.082f&&r>.012f)?stroke(sp-.5f,.17f,px*14):0;k=max(k,stroke(r-.094f,.0045f,px));ov(0x56dcd2,0x2a8ba0,k);o.em+=V(.1f,1.3f,1.6f)*(k*f.power);}
    break;}
  case COAT:{set(0x3a3a7e,0x1f1c50);o.off+=folds(l,9,4)*.8f;if(q.tag==5){V d=p-q.a;float y=dot(d,q.ba)*q.il2;ov(0xe0954a,0x9a4f34,sst(.45f,.45f+px*12,y));line(stroke(y-.45f,.02f,px*12));}break;}
  case SASH:{set(0xe0703a,0x96352f);if(q.tag==0){o.off+=(n2(l.y*70,atan2f(l.x,l.z)*2)-.5f)*1.1f;line(stroke(l.y-.075f-.012f*sinf(atan2f(l.x,l.z)*2),.0013f,px)*.8f);line(stroke(l.y-.100f+.010f*sinf(atan2f(l.x,l.z)*2+1),.0011f,px)*.7f);}else o.off+=folds(l,16,2)*.7f;break;}
  case PANTS:{set(0xe9dcc0,0xa58b96);o.off+=folds(V(l.x,l.y*.6f,l.z),15,7+q.tag)*1.0f;float c=n3(V(l.x*9,l.y*7,l.z*9)+V(3.f+q.tag));line(stroke(c-.68f,.012f,px*8)*.55f);break;}
  case WRAP:{set(0xeee6d8,0x9f92ab);float a=atan2f(l.x,l.z);if(q.tag==5){float y=fr(l.y*40);line(stroke(y-.5f,.05f,px*40)*.7f);}else{float y=fr(l.y*34+a*.3183f*.5f+.22f*sinf(a+l.y*30));line(stroke(y-.5f,.045f,px*34)*.8f);o.off+=(y-.5f)*.35f;}break;}
  case BOOT:set(0x40303a,0x231a28);if(q.tag==2)set(0x2a2028,0x181218);o.spec=.25f;break;
  case GOLD:set(0xe0954a,0x9a4f34);if(q.tag==1){set(0x3a3a7e,0x1f1c50);}o.spec=q.tag?0:.6f;break;
  case OSKIN:case OFACE:set(0xf2b78e,0xb8705c);if(q.mat==OFACE){if(q.tag==9){float d=len(V(l.y+.015f,l.z+.01f,0));line(stroke(d-.017f,.0014f,px)*.7f);}else if(q.tag==8){ov(0xee9a78,0xb0604f,.7f);}else face(f,l,px,o);}
    if(q.tag==33){float h=n2(atan2f(l.x,l.z)*9,l.y*60);line(sst(.86f,.9f,h)*.35f);o.off+=.1f*sinf(atan2f(l.x,l.z)*2+1);}break;
  case OHAIR:{set(0xd9682c,0x8c3322);float s=n2(l.x*60+l.y*40,l.y*160+l.x*30);o.off+=(s-.5f)*.8f;break;}
  case JACK:{set(0xf4f1ea,0xa3a3c4);o.off+=folds(l,11,q.tag*3.f)*.85f;if(q.tag==31){line(stroke(l.y-.215f,.001f,px)*.6f);break;}if(q.tag==30)break;
    // apron painted over the jacket
    float ax=fabsf(l.x);float top=.285f;float side=.125f+.55f*max(0.f,.20f-l.y);float d=max(ax-side,l.y-top);if(l.z>0){float k=1-sst(-px,px,d);ov(0x2f6b52,0x1a3d43,k);line(stroke(d,.0014f,px));if(d<-.008f){float st=stroke(d+.011f,.0009f,px)*(fr((l.x+l.y)*70)>.4f);ov(0xd9c98a,0x8a8a78,st*.9f);}
      // pocket + kitchen timer
      float pd=max(fabsf(l.x+.0f)-.07f,fabsf(l.y-.045f)-.045f);line(stroke(pd,.0012f,px)*.8f);
      float strap=fabsf(ax-.115f-.0f)-.013f;if(l.y>=top-.01f){float k2=1-sst(-px,px,strap);ov(0x2f6b52,0x1a3d43,k2);line(stroke(strap,.0011f,px));}
      if(d>.004f&&l.y>.26f&&l.y<.42f){line(stroke(l.x-.0f,.0010f,px));}
      for(int i=0;i<2;i++)for(int s=0;s<2;s++){float bx=ax-.045f,by=l.y-(.315f+.045f*i);float r=sqrtf(bx*bx+by*by);if(r<.02f){ov(0x33406e,0x20264a,1-sst(.0085f-px,.0085f+px,r));}}}
    else{float tie=stroke(l.y-.07f,.013f,px);ov(0x2f6b52,0x1a3d43,tie);line(stroke(fabsf(l.y-.07f)-.013f,.0011f,px));}
    break;}
  case APRON:{set(0x2f6b52,0x1a3d43);o.off+=folds(l,9,3)*.9f;float s=stroke(fr(l.y*2.2f)-.5f,.0f,px);(void)s;break;}
  case OPANT:{set(0x77809a,0x454a6b);float a=atan2f(l.x,l.z);int c=((int)floorf(a*3.5f+20)+(int)floorf(l.y*28+50))&1;if(c)set(0xc8ccd6,0x7f82a0);o.off+=folds(l,12,2)*.8f;break;}
  case CLOG:set(0xb9763f,0x6e3a2e);o.off+=(n2(l.x*60,l.z*12)-.5f)*.7f;line(sst(.8f,.86f,n2(l.x*90+l.y*90,l.z*9))*.4f);o.spec=.3f;break;
  case TOQUE:{set(0xfbf8f2,0xa9a9cc);if(q.tag==1){float a=atan2f(l.x,l.z);float y=fr(a*3.82f);line(stroke(y-.5f,.045f,px*36)*.45f);}else{float a=atan2f(l.x,l.z);o.off+=(n2(a*4+3,l.y*13)-.5f)*1.0f;line(sst(.82f,.87f,n2(a*6,l.y*9+4))*.45f*(l.y<.12f));}
    float so=f.singe*sst(.55f,.75f,n3(l*22)+(l.y-.1f)*2);ov(0x6b5a55,0x3a2f3a,so);break;}
  case BREAD:{set(0xe3a04e,0xa15a30);float a=atan2f(l.x,l.z);float s=fr(l.y*9.5f+a*.55f);float k=stroke(s-.5f,.15f,px*10);ov(0xf8dca2,0xc08a5e,k);line(stroke(fabsf(s-.5f)-.16f,.018f,px*10)*.8f);o.off+=(n3(l*40)-.5f)*.3f;
    float bt=f.singe*sst(.47f,.50f,l.y+.018f*n3(l*60));ov(0x2a1c1c,0x150e14,bt);o.em+=V(2.2f,.5f,.06f)*(f.singe*sst(.014f,0,fabsf(l.y+.018f*n3(l*60)-.485f))*(.5f+.5f*n3(l*90)));break;}
  case BAG:{set(0xcfa873,0x8a6258);o.off+=folds(l,22,3)*1.3f;break;}
  case SCARF:set(0xd83f3a,0x8a2233);o.off+=folds(l,22,3)*.8f;break;
  default:set(0xffffff,0xaaaaaa);}
  return o;}
