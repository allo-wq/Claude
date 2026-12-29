// Effects compositing + post.
#pragma once
#include "render.h"
static inline float sdSegPx(float x,float y,float ax,float ay,float bx,float by,float&h){return segd(x,y,ax,ay,bx,by,h);}
static void puffCol(int pal,const Mood&m,V&a,V&b,V&c,V&d){ // light, mid, shadow, deep
  if(pal==0){a=hex(0xffe3bd);b=hex(0xe0ad86);c=hex(0xa9727a);d=hex(0x6d4a68);}else if(pal==1){a=hex(0xe4f4ff);b=hex(0xa3bfe4);c=hex(0x6a78b8);d=hex(0x434a8c);}else if(pal==2){a=hex(0x6b5a68);b=hex(0x4a3c50);c=hex(0x31273c);d=hex(0x1d172a);}else{a=V(2.4f,1.8f,.9f);b=hex(0xffb347)*1.4f;c=hex(0xe8552a);d=hex(0x7a2030);}
  if(pal!=3){V k=m.key;V s=m.shd;a=a*k;b=b*mix(k,s,.4f);c=c*s;d=d*s;}}
static void fx(Scene&S,Frame&F){int W=F.W,H=F.H;Proj P(S.c,W,H);float pxs=H/1080.f;V Ls=norm(S.m.kdir);V Lv{dot(Ls,P.r),dot(Ls,P.u),-dot(Ls,P.f)};
  auto box=[&](float x0,float y0,float x1,float y1,auto fn){int a=max(0,(int)x0),b=min(W-1,(int)x1),c=max(0,(int)y0),d=min(H-1,(int)y1);if(a>b||c>d)return;
    #pragma omp parallel for schedule(dynamic,8)
    for(int j=c;j<=d;j++)for(int i=a;i<=b;i++)fn(i,j,j*W+i);};
  // auras behind + slightly over characters
  for(auto&A:S.auras){Fighter&f=*S.f[A.who];Skel&s=f.s;struct B{float ax,ay,bx,by,r;};vector<B>bn;float zc=1;float cx,cy;if(!P.pr(s.base,cx,cy,zc))continue;float pm=P.k/zc;auto ad=[&](V a,V b,float r){float x0,y0,z0,x1,y1,z1;if(P.pr(a,x0,y0,z0)&&P.pr(b,x1,y1,z1))bn.push_back({x0,y0,x1,y1,r*pm});};
    ad(s.pel,s.neck,.17f);ad(s.head,s.head+V(0,.05f,0),.14f);for(int i=0;i<2;i++){ad(s.sh[i],s.el[i],.07f);ad(s.el[i],s.wr[i],.07f);ad(s.hp[i],s.kn[i],.11f);ad(s.kn[i],s.an[i],.10f);}if(f.tail.size()>4)ad(f.tail[0],f.tail[4],.05f);
    float R=pm*A.size*1.9f;box(cx-R*1.3f,cy-R*2.1f,cx+R*1.3f,cy+R*1.1f,[&](int i,int j,int k){float x=(i-cx)/pm,y=(cy-j)/pm;float t=A.t;float n=TF.at(x*.32f+.13f,y*.20f-t*.95f),nb=TB.at(x*.55f+.4f,y*.30f-t*1.4f);float up=(n*.95f+nb*.45f-.42f);float sway=(TF.at(y*.3f-t*.7f,.7f)-.5f)*.22f*A.size;float qx=i+sway*pm,qy=j+max(0.f,up)*pm*A.size*1.25f;float d=1e9;for(auto&b:bn){float h;d=min(d,sdSegPx(qx,qy,b.ax,b.ay,b.bx,b.by,h)-b.r);}d/=pm;
      float e=d-(nb-.5f)*.13f*A.size;float v=A.size*.30f-e;float edge=.012f+1.5f/pm;float o=sst(0,edge,v),mi=sst(0,edge,v-.10f*A.size),in=sst(0,edge,v-.19f*A.size);float rimL=stroke(v-.012f,.010f,edge);
      bool own=F.g[k].id/1000==A.who+1;bool front=F.g[k].t<zc-.45f&&!own;if(front)return;float lick=sst(.60f,.66f,TF.at(x*.9f+3,y*.22f-t*1.7f))*mi;float r2=stroke(v-.10f*A.size,.007f,edge);V c=A.c0*(o*.26f)+A.c1*(mi*.16f)+A.c1*(in*.12f)+A.c2*(rimL*.62f+r2*.30f+lick*.22f);float gl=expf(-max(0.f,d)*2.2f/A.size)*.16f;c+=A.c0*gl;V&C=F.c[k];float a=own?.10f:1.f;C=C*(1-.50f*o*a*A.a)+c*(a*A.a);});}
  // orbs glow, beams
  for(auto&b:S.beams){float x0,y0,z0,x1,y1,z1;V a=b.a,e=b.b;V d=e-a;float L=len(d);d=d/L;if(!P.pr(a,x0,y0,z0)){for(int i=0;i<40&&!P.pr(a,x0,y0,z0);i++)a+=d*(L/40);}if(!P.pr(e,x1,y1,z1)){for(int i=0;i<40&&!P.pr(e,x1,y1,z1);i++)e=e-d*(L/40);}if(!P.pr(a,x0,y0,z0)||!P.pr(e,x1,y1,z1))continue;V c0,c1,c2;if(b.pal==0){c0=V(.12f,.35f,1.5f);c1=V(.25f,1.6f,2.2f);c2=V(1.25f,1.7f,1.85f);}else{c0=V(1.6f,.4f,.08f);c1=V(2.2f,1.3f,.3f);c2=V(3,2.8f,2.2f);}
    float R0=b.ra*P.k/z0,R1=b.rb*P.k/z1,Rm=max(R0,R1)*3.2f;box(min(x0,x1)-Rm,min(y0,y1)-Rm,max(x0,x1)+Rm,max(y0,y1)+Rm,[&](int i,int j,int k){float h;float dd=sdSegPx(i,j,x0,y0,x1,y1,h);float z=1/mixf(1/z0,1/z1,h);if(F.g[k].t<z-.25f)return;float R=mixf(R0,R1,h);float s=((i-x0)*(y1-y0)-(j-y0)*(x1-x0));s=sgn(s)*dd/R;float wl=h*z0/mixf(z1,z0,h);float u=wl*len(e-a);float n=TF.at(u*.16f-b.t*2.6f,s*.16f+.3f),n2_=TB.at(u*.30f-b.t*4.1f,s*.22f);float q=fabsf(s)+(n-.5f)*.75f+(n2_-.5f)*.35f;float ed=2/R+.02f;float o=1-sst(1.10f,1.10f+ed,q),m=1-sst(.80f,.80f+ed,q),in=1-sst(.48f,.48f+ed,q);float gl=expf(-max(0.f,fabsf(s)-.7f)*1.5f);float st=sst(.62f,.66f,TF.at(u*.07f-b.t*3.2f,s*.9f))*m;V&C=F.c[k];V c=c0*(o*.8f)+c1*(m*.7f)+c2*(in*.9f)+c2*(st*.45f)+c0*(gl*.38f);C=C*(1-.85f*o*b.a0)+c*b.a0;});}
  for(auto&o:S.orbs){float x,y,z;if(!P.pr(o.p,x,y,z))continue;float R=o.r*P.k/z;box(x-R*7,y-R*7,x+R*7,y+R*7,[&](int i,int j,int k){if(F.g[k].t<z-.3f)return;float dx=(i-x)/R,dy=(j-y)/R;float d=sqrtf(dx*dx+dy*dy),a=atan2f(dy,dx);float n=TF.at(a*.318f+o.t*.7f,d*.12f-o.t*1.6f);float q=d+(n-.5f)*.55f;float ed=1.5f/R+.02f;float in=1-sst(.72f,.72f+ed,q),mi=1-sst(1.f,1.f+ed,q);float ray=sst(.66f,.72f,TF.at(a*.96f+o.t*.35f,o.t*1.1f))*expf(-d*.62f)*1.3f;float gl=1.1f/(1+d*d*1.3f)*sst(7,3,d);V&C=F.c[k];C=C*(1-mi*o.a)+(V(1.9f)*in+o.col*(mi*.8f+gl*.36f+ray*.55f))*o.a;});}
  // smoke, back to front
  {vector<std::pair<float,const Puff*>>q;for(auto&p:S.puffs){float x,y,z;if(P.pr(p.p,x,y,z)&&z>p.r*1.1f+.9f&&p.age<1&&p.age>=0)q.push_back({z,&p});}std::sort(q.begin(),q.end(),[](auto&a,auto&b){return a.first>b.first;});
   for(auto&e:q){const Puff&p=*e.second;float x,y,z;P.pr(p.p,x,y,z);float R=p.r*P.k/z;if(R<1||x+R*1.4f<0||x-R*1.4f>W||y+R*1.4f<0||y-R*1.4f>H)continue;V c1,c2,c3,c4;puffCol(p.pal,S.m,c1,c2,c3,c4);float fg=1-expf(-z*.0070f);float sd=p.seed;float er=p.age*1.25f-.25f;
     box(x-R*1.45f,y-R*1.45f,x+R*1.45f,y+R*1.45f,[&](int i,int j,int k){float u=(i-x)/R,v=(y-j)/R;float r2=u*u+v*v;if(r2>2.1f)return;float a=TB.at(u*.17f+sd,v*.17f+sd*1.7f+p.age*.08f),b=TB.at(u*.42f+sd*3,v*.42f+sd-p.age*.1f);float hgt=a*.72f+b*.30f;float r=sqrtf(r2);float dens=1.26f-r-(1-hgt)*1.45f;if(dens<=0)return;if(er>0){float h=TB.at(u*.30f+sd*5,v*.30f+sd*2)*.6f+TF.at(u*.3f+sd,v*.3f)*.4f;dens=min(dens,(h-er*.95f)*1.2f);if(dens<=0)return;}
       float ed=1.6f/R+.012f;float al=sst(0,ed,dens)*p.a;float zz=sqrtf(max(0.f,1.3f-r2));float zd=z-p.r*zz*.6f;float gt=F.g[k].t;al*=clampf((gt-zd)/(p.r*.22f+.01f));if(al<=0)return;
       float ep=.012f;float ha=TB.at((u+ep*4)*.17f+sd,v*.17f+sd*1.7f+p.age*.08f)*.72f+TB.at((u+ep*4)*.42f+sd*3,v*.42f+sd-p.age*.1f)*.30f-hgt;float hb=TB.at(u*.17f+sd,(v+ep*4)*.17f+sd*1.7f+p.age*.08f)*.72f+TB.at(u*.42f+sd*3,(v+ep*4)*.42f+sd-p.age*.1f)*.30f-hgt;
       V n=norm(V(u*.8f-ha*15,v*.8f-hb*15,zz*.7f));float d=dot(n,Lv)*.85f+.02f+(hgt-.6f)*1.5f;V c=mix(c4,c3,sst(-.10f,-.05f,d));c=mix(c,c2,sst(.30f,.35f,d));c=mix(c,c1,sst(.78f,.83f,d));if(S.glowR>0){V w=p.p+P.r*(u*p.r)+P.u*(v*p.r);V gd=S.glowP-w;float g=clampf(1.2f-len(gd)/S.glowR);V gv{dot(gd,P.r),dot(gd,P.u),-dot(gd,P.f)};c+=S.glowC*(c2*(.9f*g*sst(.05f,.12f,dot(n,norm(gv)))));}
       c=c*(1-.35f*(1-sst(0,ed*2.2f+.02f,dens)));c=mix(c,S.m.fog,fg*(p.pal==3?.2f:1));F.c[k]=mix(F.c[k],c,al);});}}
  // rings on ground, shells
  for(auto&r:S.rings){box(0,0,W-1,H-1,[&](int i,int j,int k){V rd=P.ray(i+.5f,j+.5f);if(rd.y>-.001f&&P.p.y>r.c.y)return;float t=(r.c.y-P.p.y)/rd.y;if(t<0||t>F.g[k].t+.4f)return;V p=P.p+rd*t-r.c;float d=sqrtf(p.x*p.x+p.z*p.z),a=atan2f(p.z,p.x);float n=TB.at(a*.48f+r.r*.02f,d*.05f);float q=(d-r.r*(.93f+.12f*n))/r.w;float gz=sst(.035f,.16f,-rd.y);float v=gz*(q>0?1-sst(0,.12f,q):sst(-1,0,q)*sst(.25f,.6f,TF.at(a*2.2f,d*.02f)+.4f*(1+q)));F.c[k]=F.c[k]*(1-.4f*v*r.a)+r.col*(v*r.a);});}
  for(auto&s:S.shells){vector<V>o;float x,y,z;V dc=s.c-P.p;float D2=dot(dc,dc);o=F.c;bool inside=D2<s.r*s.r;if(inside)continue;(void)x;(void)y;(void)z;box(0,0,W-1,H-1,[&](int i,int j,int k){V rd=P.ray(i+.5f,j+.5f);float b=dot(dc,rd);if(b<0)return;float d=sqrtf(max(0.f,D2-b*b))/s.r;float a=TB.at(atan2f(dot(rd,P.u)-dot(dc,P.u)/b,dot(rd,P.r)-dot(dc,P.r)/b)*.32f,s.r*.03f);d*=1+.05f*(a-.6f);if(d>1.0f)return;if(b-s.r>F.g[k].t)return;float e=1-d;float rim=expf(-e*15)*.62f+(1-sst(.0f,.010f,e))*.12f;float cx=W*.5f+dot(dc,P.r)/dot(dc,P.f)*P.k,cy=H*.5f-dot(dc,P.u)/dot(dc,P.f)*P.k;float m=1-.10f*expf(-e*8)*s.a;int u=(int)clampf(cx+(i-cx)*m,0,W-1),v=(int)clampf(cy+(j-cy)*m,0,H-1);V c=o[v*W+u];F.c[k]=c*(1-.25f*rim*s.a)+s.col*(rim*s.a);});}
  // trails (tapered smears)
  for(auto&T:S.trails){int n=T.p.size();if(n<2)continue;vector<float>X(n),Y(n),Z(n);bool ok=true;for(int i=0;i<n;i++)ok&=P.pr(T.p[i],X[i],Y[i],Z[i]);if(!ok)continue;float x0=1e9,y0=1e9,x1=-1e9,y1=-1e9,mr=0;for(int i=0;i<n;i++){x0=min(x0,X[i]);x1=max(x1,X[i]);y0=min(y0,Y[i]);y1=max(y1,Y[i]);mr=max(mr,T.w*P.k/Z[i]);}
    box(x0-mr*2,y0-mr*2,x1+mr*2,y1+mr*2,[&](int i,int j,int k){float bd=1e9,bu=0,bs=0,bz=1;for(int q=0;q+1<n;q++){float h;float d=sdSegPx(i,j,X[q],Y[q],X[q+1],Y[q+1],h);float u=(q+h)/(n-1);float z=mixf(Z[q],Z[q+1],h);float R=T.w*P.k/z*sinf(powf(u,1.6f)*2.9f+.03f);float r=d/max(R,.3f);if(r<bd){bd=r;bu=u;bz=z;float cr=(X[q+1]-X[q])*(j-Y[q])-(Y[q+1]-Y[q])*(i-X[q]);bs=sgn(cr)*r;}}if(bd>1.6f||F.g[k].t<bz-.35f)return;float st=TF.at(bs*.55f+T.seed,bu*.16f+T.seed);float v=(1-sst(.85f,1.05f,bd+(1-bu)*.4f*(1-st)))*sst(.34f,.5f,st+bu*.5f-.12f)*T.a*sst(0,.25f,bu);F.c[k]=mix(F.c[k],T.c,v*.8f)+T.c*(v*.25f);});}
  // glowing segments (lightning, sparks)
  for(auto&s:S.segs){V a=s.a,b=s.b;float x0,y0,z0,x1,y1,z1;if(!P.pr(a,x0,y0,z0)||!P.pr(b,x1,y1,z1))continue;float w=max(.55f*pxs,s.w*P.k/((z0+z1)*.5f));float R=w*(1+s.soft*9);float z=min(z0,z1);box(min(x0,x1)-R,min(y0,y1)-R,max(x0,x1)+R,max(y0,y1)+R,[&](int i,int j,int k){if(F.g[k].t<z-.3f)return;float h;float d=sdSegPx(i+.5f,j+.5f,x0,y0,x1,y1,h)/w;float c=1-sst(.75f,1.25f,d);float g=s.soft>0?s.soft*.30f*powf(max(0.f,1-d/(1+s.soft*9)),2.4f):0;V&C=F.c[k];C=mix(C,V(1.6f)+s.c*.9f,c);C+=s.c*g;});}
}
// ----------- post
static void blurDown(vector<V>&a,int&w,int&h){int W=w/2,H=h/2;vector<V>o(W*H);
  #pragma omp parallel for
  for(int j=0;j<H;j++)for(int i=0;i<W;i++)o[j*W+i]=(a[2*j*w+2*i]+a[2*j*w+2*i+1]+a[(2*j+1)*w+2*i]+a[(2*j+1)*w+2*i+1])*.25f;a.swap(o);w=W;h=H;}
static void gauss(vector<V>&a,int w,int h){static const float k[5]={.227f,.1946f,.1216f,.054f,.0162f};vector<V>b(a.size());
  #pragma omp parallel for
  for(int j=0;j<h;j++)for(int i=0;i<w;i++){V s=a[j*w+i]*k[0];for(int q=1;q<5;q++)s+=(a[j*w+max(0,i-q)]+a[j*w+min(w-1,i+q)])*k[q];b[j*w+i]=s;}
  #pragma omp parallel for
  for(int j=0;j<h;j++)for(int i=0;i<w;i++){V s=b[j*w+i]*k[0];for(int q=1;q<5;q++)s+=(b[max(0,j-q)*w+i]+b[min(h-1,j+q)*w+i])*k[q];a[j*w+i]=s;}}
static V smp(const vector<V>&a,int w,int h,float x,float y){x=clampf(x,0,w-1.001f);y=clampf(y,0,h-1.001f);int i=(int)x,j=(int)y;float u=x-i,v=y-j;return mix(mix(a[j*w+i],a[j*w+i+1],u),mix(a[(j+1)*w+i],a[(j+1)*w+i+1],u),v);}
static void post(Scene&S,Frame&F,int OW,int OH,vector<uint8_t>&out,int fno){int W=F.W,H=F.H;
  // emissive
  for(int k=0;k<W*H;k++)F.c[k]+=F.g[k].em;
  // radial blur
  if(S.blur>0){vector<V>o(F.c);float cx=S.lx*W,cy=S.ly*H;
    #pragma omp parallel for schedule(dynamic,8)
    for(int j=0;j<H;j++)for(int i=0;i<W;i++){V s(0);float jt=h2(i,j);for(int q=0;q<9;q++){float m=1-S.blur*(q+jt)/9;s+=smp(o,W,H,cx+(i-cx)*m,cy+(j-cy)*m);}F.c[j*W+i]=s*(1/9.f);}}
  // speed lines
  if(S.lines>0||S.slines>0){int tk=(int)floorf(S.t*24);
    #pragma omp parallel for schedule(dynamic,8)
    for(int j=0;j<H;j++)for(int i=0;i<W;i++){float a=0;if(S.lines>0){float dx=(i-S.lx*W)/H,dy=(j-S.ly*H)/H;float r=sqrtf(dx*dx+dy*dy)+1e-5f,an=atan2f(dy,dx)/6.2831853f;float n=n1(fr(an+1)*170+tk*37.f),n9=n1(fr(an+1)*430+tk*91.f);float st=.30f+.42f*n1(fr(an+1)*170+500+tk*13.f);float w=sst(.70f,.78f,n+.25f*(r-st))*sst(st,st+.35f,r)+.6f*sst(.80f,.86f,n9)*sst(st+.1f,st+.4f,r);a=max(a,w*S.lines);}
      if(S.slines>0){float c=cosf(S.sang),s=sinf(S.sang);float x=(i-W*.5f)/H,y=(j-H*.5f)/H;float u=x*c+y*s,v=-x*s+y*c;float n=TF.at(u*.10f+tk*.37f,v*3.3f+tk*.13f),q=TF.at(u*.06f+tk*.61f,v*8.f);float w=sst(.66f,.70f,n)+.7f*sst(.70f,.73f,q);a=max(a,w*S.slines*(.35f+.65f*sst(.08f,.34f,fabsf(v))));}
      {int id=F.g[j*W+i].id;if(id>=1000&&id<50000)a*=.10f;}F.c[j*W+i]=mix(F.c[j*W+i],S.lineC,clampf(a));}}
  // titles
  for(auto&T:S.titles){const Img&I=TI[T.img];float sc=T.s*H/I.h;for(int j=0;j<H;j++)for(int i=0;i<W;i++){float y=(j-T.y*H)/sc+I.h*.5f,x=(i-T.x*W)/sc+T.skew*(y-I.h*.5f)+I.w*.5f;if(x<-40||y<-40||x>I.w+40||y>I.h+40)continue;float b=0;for(int q=0;q<8;q++)b=max(b,I.at(x+5*cosf(q*.785f),y+5*sinf(q*.785f)));float s=I.at(x-9,y-9);float a=I.at(x,y);V&C=F.c[j*W+i];C=mix(C,T.shade,s*T.a);C=mix(C,V(.012f,.006f,.02f),b*T.a);C=mix(C,mix(T.c,V(1.05f),clampf((I.h*.55f-y)/(I.h*.3f))),a*T.a);}}
  // bloom
  if(S.bloom>0&&!S.impact){int w=W,h=H;vector<V>a(F.c);
    #pragma omp parallel for
    for(int k=0;k<W*H;k++){V c=a[k];float l=max(c.x,max(c.y,c.z));float m=max(0.f,l-1.06f)/(l+1e-4f);a[k]=V(min(c.x,4.f),min(c.y,4.f),min(c.z,4.f))*m;}
    blurDown(a,w,h);blurDown(a,w,h);gauss(a,w,h);int w1=w,h1=h;vector<V>b1=a;blurDown(a,w,h);gauss(a,w,h);blurDown(a,w,h);gauss(a,w,h);gauss(a,w,h);int w2=w,h2_=h;vector<V>b2=a;blurDown(a,w,h);gauss(a,w,h);gauss(a,w,h);
    #pragma omp parallel for
    for(int j=0;j<H;j++)for(int i=0;i<W;i++){float x=(i+.5f)/W,y=(j+.5f)/H;V b=smp(b1,w1,h1,x*w1-.5f,y*h1-.5f)*.40f+smp(b2,w2,h2_,x*w2-.5f,y*h2_-.5f)*.42f+smp(a,w,h,x*w-.5f,y*h-.5f)*.38f;F.c[j*W+i]+=b*S.bloom;}}
  out.resize(OW*OH*3);float sx=(float)W/OW;
  #pragma omp parallel for schedule(dynamic,8)
  for(int j=0;j<OH;j++)for(int i=0;i<OW;i++){float dx=(i+.5f)/OW-.5f,dy=(j+.5f)/OH-.5f;float r2=dx*dx+dy*dy;V c(0);
    if(W==OW&&S.ca<=0)c=F.c[j*W+i];else{for(int b=0;b<2;b++)for(int a=0;a<2;a++){float x=(i+.25f+.5f*a)*sx-.5f,y=(j+.25f+.5f*b)*sx-.5f;if(S.ca>0){float k=S.ca*r2;V p=smp(F.c,W,H,x+dx*W*k,y+dy*H*k),q=smp(F.c,W,H,x,y),r=smp(F.c,W,H,x-dx*W*k,y-dy*H*k);c+=V(p.x,q.y,r.z);}else{V q=smp(F.c,W,H,x,y);c+=V(min(q.x,3.f),min(q.y,3.f),min(q.z,3.f));}}c=c*.25f;}
    if(S.impact){float l=dot(c,V(.3f,.5f,.2f));float an=atan2f(j-S.ly*OH,i-S.lx*OW)/6.2832f;float rr=sqrtf(powf((i-S.lx*OW)/OH,2)+powf((j-S.ly*OH)/OH,2));float br=TF.at(an*6,rr*.10f+fno*.31f);bool obj=F.g[(int)((j+.5f)*sx)*W+(int)((i+.5f)*sx)].id!=0;float v=l+(br-.5f)*(obj?.25f:1.0f)+(obj?0:.30f-rr*.35f);float k=sst(.22f,.26f,v);if(S.impact==2)k=1-k;V hi=S.impact==3?S.accent:V(1);V lo=S.impact==3?V(.01f,.0f,.02f):V(.01f);c=mix(lo,hi,k);if(S.impact!=3){float q=sst(.60f,.62f,TF.at(an*9+.3f,rr*.07f+fno*.17f))*sst(.25f,.5f,rr);c=mix(c,S.accent,q*(obj?0:.85f));}}
    c=mix(c,S.flashC,clampf(S.flash));float l=dot(c,V(.27f,.6f,.13f));c=mix(V(l),c,S.sat*1.06f);
    c=c*(1-S.fade);c=c*(1-.55f*r2);auto tm=[](float x){x=max(0.f,x);return x<.8f?x:.8f+.2f*(1-expf(-(x-.8f)*2.2f));};float gr=(h3(i,j,fno)-.5f)*.012f;
    auto q=[&](float x){return (uint8_t)clampf((powf(tm(x),1/2.2f)+gr)*255+.5f,0,255);};uint8_t*o=&out[(j*OW+i)*3];o[0]=q(c.x);o[1]=q(c.y);o[2]=q(c.z);}
}
