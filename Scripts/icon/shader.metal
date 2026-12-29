#include <metal_stdlib>
using namespace metal;
struct U { int scene, size, pass, spp; };
struct Rng { uint s; float next(){ s=s*747796405u+2891336453u; uint w=((s>>((s>>28)+4u))^s)*277803737u; return float((w>>22)^w)/4294967296.0; } };
static float3x3 rx(float a){float c=cos(a),s=sin(a);return float3x3(float3(1,0,0),float3(0,c,s),float3(0,-s,c));}
static float3x3 ry(float a){float c=cos(a),s=sin(a);return float3x3(float3(c,0,-s),float3(0,1,0),float3(s,0,c));}
static float3x3 rz(float a){float c=cos(a),s=sin(a);return float3x3(float3(c,s,0),float3(-s,c,0),float3(0,0,1));}
static float smin(float a,float b,float k){float h=max(k-abs(a-b),0.)/k;return min(a,b)-h*h*k*.25;}
static float smax(float a,float b,float k){return -smin(-a,-b,k);}
static float box(float3 p,float3 b,float r){float3 q=abs(p)-b+r;return length(max(q,0.))+min(max(q.x,max(q.y,q.z)),0.)-r;}
static float ell(float3 p,float3 r){float a=length(p/r),b=length(p/(r*r));return a*(a-1.)/b;}

// glass body, 1e3 when there is none
static float outer(int s,float3 p){
  if(s==0) return length(p)-1.13;
  if(s==1) return box(rx(.62)*ry(.785)*p,float3(.80),.24);
  return 1e3;
}
static float3 toRocket(float3 p){ return rx(.18)*rz(.62)*p; }
// what is solid. m: which part
static float3 curve(int s,float t){
  float a=t*6.2831853;
  if(s==4) return float3(sin(a)+2.*sin(2.*a),cos(a)-2.*cos(2.*a),-1.25*sin(3.*a))*.315;
  if(s==5) return float3(.98*sin(a),.56*sin(2.*a),.34*cos(a));
  if(s==6){ float u=t*4.60; if(u<1.30) return float3(-.47,.98-u,.20-.10*u); float b=3.14159+(u-1.30)/.55; float k=(u-1.30)/3.45; return float3(.08+.55*cos(b),-.32+.55*sin(b),.07-.42*sin(3.14159*k*.5)+.05*k); }
  if(s==7){ float b=t*6.2831853*1.85+.5; float q=mix(.26,.86,pow(t,.8)); return float3(q*cos(b),-.88+1.62*t,q*sin(b)); }
  float q=.66+.30*cos(3.*a); return float3(q*sin(a),q*cos(a),.26*sin(3.*a));
}
static float3x3 lean(int s){ return s==5?rz(.42)*ry(.25):s==7?rx(-.38):s==8?rx(-.25)*ry(.25):s==6?ry(.30):rx(-.2)*ry(.15); }
static float ribbon(int s,float3 p,thread float &bt){
  bool open=s==6||s==7; const int N=40; float best=1e9; bt=0;
  for(int i=0;i<=N;i++){ float t=float(i)/N; float3 e=p-curve(s,t); float d=dot(e,e); if(d<best){best=d;bt=t;} }
  float st=.5/N; for(int i=0;i<7;i++){ float t0=bt-st,t1=bt+st; if(open){t0=max(t0,0.);t1=min(t1,1.);} float3 e0=p-curve(s,t0),e1=p-curve(s,t1); float d0=dot(e0,e0),d1=dot(e1,e1); if(d0<best){best=d0;bt=t0;} if(d1<best){best=d1;bt=t1;} st*=.55; }
  float3 c=curve(s,bt),T=normalize(curve(s,bt+.002)-curve(s,bt-.002)),B=normalize(cross(T,float3(0,0,1))),Q=cross(B,T),e=p-c;
  float k=s==4?1.5:s==5?1.:s==6?.5:s==7?.25:1.5, a=bt*6.2831853*k+(s==6?.2:s==7?1.5:s==5?.6:.4);
  float x=dot(e,B),y=dot(e,Q); float2 w=s==4?float2(.235,.10):s==5?float2(.30,.10):s==6?float2(.235,.105):s==7?float2(.215,.085):float2(.30,.10);
  if(s==7) w*=mix(.72,1.12,bt);
  float3 g=abs(float3(dot(e,T),cos(a)*x+sin(a)*y,-sin(a)*x+cos(a)*y))-float3(0,w)+float3(0,.09,.08);
  return (length(max(g,0.))+min(max(g.x,max(g.y,g.z)),0.)-.085)*.5;
}
// second set, scenes 10, 20 ... are written as shape * 10000
static float poly(float2 p){
  const float2 v[6]={float2(.20,1.02),float2(-.62,-.12),float2(-.10,-.12),float2(-.20,-1.02),float2(.62,.14),float2(.10,.14)};
  float d=dot(p-v[0],p-v[0]),q=1.; for(int i=0,j=5;i<6;j=i,i++){ float2 e=v[j]-v[i],w=p-v[i],b=w-e*clamp(dot(w,e)/dot(e,e),0.,1.); d=min(d,dot(b,b)); bool3 c=bool3(p.y>=v[i].y,p.y<v[j].y,e.x*w.y>e.y*w.x); if(all(c)||all(not(c))) q=-q; }
  return q*sqrt(d);
}
static float more(int h,float3 p){
  if(h==1){ p=rx(-.32)*ry(.22)*p; float d=1e3; for(int i=0;i<5;i++){ float3 q=rz(1.2566*i+.3)*p; q=rz(.75)*(q-float3(.50,0,0)); q=ry(.42)*q; d=smin(d,ell(q,float3(.56,.40,.25)),.16); } return d*.75; }
  if(h==2){ p=rz(.35)*rx(-.40)*ry(.30)*p; float a=atan2(p.y,p.x),l=length(p.xy); float2 c=float2(l/(1.+.17*cos(3.*a))-.80,p.z); float t=a*1.5+.5,cs=cos(t),sn=sin(t); c=float2(cs*c.x-sn*c.y,sn*c.x+cs*c.y); float2 e=abs(c)-float2(.40,.12)+.105; return (length(max(e,0.))+min(max(e.x,e.y),0.)-.105)*.5; }
  if(h==3){ p=rz(.12)*rx(-.45)*ry(.30)*p; float2 u=abs(p.xy); float l=pow(pow(u.x,5.)+pow(u.y,5.),.2); float a=atan2(p.y,p.x); float2 c=float2(l-.80,p.z); float t=a*2.+.4,cs=cos(t),sn=sin(t); c=float2(cs*c.x-sn*c.y,sn*c.x+cs*c.y); float2 e=abs(c)-float2(.32,.12)+.11; return (length(max(e,0.))+min(max(e.x,e.y),0.)-.11)*.5; }
  if(h==4){ p=rx(-.35)*ry(.30)*p; float a=atan2(p.y,p.x),l=length(p.xy); float2 c=float2(l-.82,p.z); float t=a*3.5+.5,cs=cos(t),sn=sin(t); c=float2(cs*c.x-sn*c.y,sn*c.x+cs*c.y); float2 e=abs(c)-float2(.31,.115)+.105; return (length(max(e,0.))+min(max(e.x,e.y),0.)-.105)*.5; }
  if(h==5){ p=rz(-.10)*rx(-.12)*p; p.y+=.02; float t=clamp((p.y+.98)/2.05,0.,1.); float R=.80*pow(sin(3.14159*pow(t,.62)),.85)*mix(1.,.62,t); float a=atan2(p.z,p.x)+2.4*p.y; float l=length(p.xz); float d=l-R*(1.+.17*cos(3.*a)); return smax(d,abs(p.y-.04)-1.03,.06)*.42; }
  p=rx(-.18)*ry(.36)*rz(.16)*p; p.x*=.74; float d2=poly(p.xy); float z=abs(p.z); float2 e=float2(max(d2+.12,0.),max(z-.10,0.)); float puff=.15+.10*smoothstep(-.02,-.30,d2); return (length(e)-puff)*.6;
}
static float inner(int s,float3 p,thread int &m){
  m=0;
  if(s>=10) return more(s-9,p);
  if(s>=4&&s<=8){ float t; float far=length(p)-1.62; if(far>.3) return far; return ribbon(s,lean(s)*p,t); }
  if(s==0){
    float w=-.02+.13*sin(2.6*p.x+.9)+.05*sin(3.1*p.z+1.7*p.x);
    float d=smax(length(p)-.955,(p.y-w)*.8,.10);
    float b=min(length(p-float3(.20,.45,.12))-.170,min(length(p-float3(-.27,.37,.2))-.095,length(p-float3(.02,.72,.05))-.065));
    if(b<d){m=1;return b;} return d;
  }
  if(s==1){ float3 q=rx(.62)*ry(.785)*p; return box(q,float3(.36),.13); }
  if(s==2){
    float3 q=toRocket(p); q.y-=.16;
    float t=clamp((q.y+.75)/1.75,0.,1.); float r=.40*sqrt(max(0.,1.-pow(max(t*1.08-.30,0.)/.78,2.1)))*mix(.80,1.,smoothstep(0.,.35,t));
    float body=max(length(q.xz)-r,-(q.y+.75))*.62; body=smax(body,q.y-1.02,.05);
    float d=body; m= q.y>.50?1:0;
    float win=length(q-float3(0,.22,.40))-.0; float ring=length(float2(length(q.xy-float2(0,.20))-.17,q.z-.385))-.045; if(ring<d){d=ring;m=1;}
    float glass=ell(q-float3(0,.20,.345),float3(.155,.155,.08)); if(glass<d){d=glass;m=3;}
    for(int i=0;i<3;i++){ float3 f=ry(2.0944*i+.52)*q; float y=f.y+.52; float2 c=float2(f.z-.30,y);
      float fin=smax(abs(f.x)-.065,max(max(c.x-.42-.0*y,-c.x-.12),max(y-.42+ c.x*1.05,-y-.36+max(0.,.30-c.x)*.55)),.09)*.75; if(fin<d){d=fin;m=1;} }
    float noz=max(length(q.xz)-.24,abs(q.y+.80)-.08)-.03; if(noz<d){d=noz;m=2;}
    float3 g=q-float3(0,-1.10,0); float fl=ell(g,float3(.19,.36,.19)); if(fl<d){d=fl*.8;m=4;}
    return d;
  }
  float3 q=rx(-.55)*ry(.35)*p; float a=atan2(q.y,q.x); float2 c=float2(length(q.xy)-.80,q.z); float t=a*(s==9?2.5:1.5)+.5; float cs=cos(t),sn=sin(t); c=float2(cs*c.x-sn*c.y,sn*c.x+cs*c.y);
  float2 e=abs(c)-float2(.41,.12)+.11; return (length(max(e,0.))+min(max(e.x,e.y),0.)-.11)*.55;
}
static float inn(int s,float3 p){int m;return inner(s,p,m);}
static float3 bg(int s,int v,float3 d){
  float z=max(.2,-d.z), y=clamp(.5+d.y/z*2.0,0.,1.), x=d.x/z*2.0; float g=exp(-5.*(x*x+(y-.48)*(y-.48)));
  if(s==0) return v==0? mix(float3(.16,.62,.44),float3(.80,.99,.88),y)+g*.12 : mix(float3(.0004,.0016,.0024),float3(.003,.020,.024),y)+g*float3(.0,.050,.040);
  if(s==2) return v==0? mix(float3(.0,.17,.13),float3(.02,.66,.40),y)+g*float3(.10,.16,.08) : mix(float3(.0008,.0010,.006),float3(.006,.012,.05),y)+g*float3(.05,.018,.10);
  return v==0? mix(float3(.70,.80,.90),float3(1.,1.,1.),y) : mix(float3(.0006,.0008,.003),float3(.006,.009,.022),y)+g*float3(.012,.016,.045);
}
static float3 env(int s,int v,float3 d){
  float3 c=(float3(.05,.07,.08)+.10*smoothstep(-.2,1.,d.y))*(v==0?2.4:1.);
  c+=8.*smoothstep(.76,.86,d.y)*smoothstep(-.75,-.35,d.z)*float3(1,.99,.97);
  c+=5.*smoothstep(.72,.80,-d.x)*smoothstep(-.42,-.30,d.y)*smoothstep(.62,.50,d.y)*float3(.92,.98,1);
  c+=2.6*smoothstep(.80,.88,d.x)*smoothstep(.55,.40,abs(d.y))*(s==3?float3(1.,.62,.85):s>3?float3(.9,.75,1.):s==2?float3(1.,.65,.9):float3(.45,1.,.8));
  return mix(c,bg(s,v,d),smoothstep(-.42,-.72,d.z));
}
static void mat(int s,int v,int c,int m,float3 p,float3 n,thread float3 &alb,thread float3 &em,thread float &rough){
  em=0; rough=.05;
  if(s==0){ float t=clamp((p.y+.9)/1.0,0.,1.); alb=mix(float3(.0,.22,.30),float3(.12,.95,.55),t); alb=mix(float3(.0,.10,.34),float3(.03,.92,.46),t); em=mix(float3(.0,.05,.30),float3(.02,.80,.34),t*t)*.62; if(m==1){alb=float3(.4,1,.7);alb=float3(.08,.95,.50);em=float3(.04,.9,.42)*.75;} return; }
  if(s==1){ alb=float3(1.,.95,.75); em=float3(1.0,.93,.60)*1.5; return; }
  if(s==2){ if(m==0)alb=float3(.93,.94,.97); else if(m==1){alb=float3(1.,.09,.10);} else if(m==2){alb=float3(.10,.11,.16);rough=.2;} else if(m==3){alb=float3(.03,.16,.38);rough=.01;} else {float3 q=toRocket(p);float t=clamp((q.y+1.35)/.55,0.,1.);alb=float3(1,.6,.1);em=mix(float3(1.,.18,.03),float3(1.,.75,.22),t)*2.2;} return; }
  float t; if(s>=4&&s<=8){ ribbon(s,lean(s)*p,t); if(s==6||s==7) t*=.68; } else t=atan2(p.y,p.x)/6.28318+.5; if(s==15) t=.98-(p.y+1.1)*.36;
  float3 c0=float3(.0,.86,.40),c1=float3(.0,.34,1.),c2=float3(.46,.06,1.);
  if(c==1){c0=float3(.42,1.,.30);c1=float3(.0,.72,.42);c2=float3(.0,.45,.62);}
  if(c==2){c0=float3(1.,.62,.05);c1=float3(1.,.10,.16);c2=float3(.62,.04,.85);}
  if(c==3){c0=float3(.80,.90,.88);c1=float3(.35,.95,.68);c2=float3(.55,.72,.95);}
  if(c>=4){
    const float3 all[6]={float3(.0,.84,.42),float3(.0,.36,1.),float3(.46,.06,1.),float3(1.,.05,.42),float3(1.,.20,.06),float3(1.,.66,.04)};
    const float3 dusk[6]={float3(.10,.22,1.),float3(.42,.06,1.),float3(.85,.04,.80),float3(1.,.06,.26),float3(1.,.30,.04),float3(1.,.08,.45)};
    float u=fract(t+(c==5?.10:.0))*6.; int k=int(u)%6; float f=smoothstep(0.,1.,fract(u));
    alb=c==4?mix(all[k],all[(k+1)%6],f):mix(dusk[k],dusk[(k+1)%6],f);
  } else { t=fract(t)*3.; alb= t<1.?mix(c0,c1,smoothstep(0.,1.,t)):t<2.?mix(c1,c2,smoothstep(0.,1.,t-1.)):mix(c2,c0,smoothstep(0.,1.,t-2.)); } rough=.08;
}
kernel void draw(device float4 *acc [[buffer(0)]],constant U &u [[buffer(1)]],uint2 id [[thread_position_in_grid]]){
  Rng r{ id.x*1973u+id.y*9277u+uint(u.pass)*26699u+1u }; r.next(); float4 sum=0; int s=u.scene>=10000?9+u.scene/10000:u.scene%10,v=(u.scene/10)%10;
  for(int k=0;k<u.spp;k++){
    float2 uv=(float2(id)+float2(r.next(),r.next()))/float(u.size)*2.-1.; uv.y=-uv.y;
    float3 o=float3(s==11?.13:s==9?.045:s==3?.03:s==5?.02:s==6?.02:s==4?.0:0,s==11?.24:s==9?.045:0,7),d=normalize(float3(uv*(s==10?.176:s==11?.232:s==12?.212:s==13?.205:s==14?.205:s==15?.180:s==2?.205:s==9?.203:s==3?.215:s==4?.178:s==5?.198:s==6?.205:s==7?.200:s==8?.190:.200),-1)),T=1,L=0; bool in=false; float seen=1; // +1000 the shape alone, +2000 without a background
    for(int b=0;b<14;b++){
      float t=0;bool hit=false,solid=false;int m=0;
      for(int i=0;i<180;i++){ float3 p=o+d*t; int mm; float a=outer(s,p),c=inner(s,p,mm); float g=in?-a:a; float h=min(g,c); if(h<.0006){hit=true;solid=c<g;m=mm;break;} t+=h*.92; if(t>12.)break; }
      if(u.scene/1000%10==1){ if(hit){ float2 e=float2(.0012,0); float3 p=o+d*t; float3 n=normalize(float3(inn(s,p+e.xyy)-inn(s,p-e.xyy),inn(s,p+e.yxy)-inn(s,p-e.yxy),inn(s,p+e.yyx)-inn(s,p-e.yyx))); L=float3(smoothstep(.10,.55,n.z)); } break; }
      if(!hit){ if(b==0&&u.scene/1000%10==2) seen=0; L+=T*env(s,v,d); break; }
      if(in){ float3 ab=s==1?float3(1.5,.16,.62):(v==0?float3(.16,.02,.05):float3(.22,.03,.05)); T*=exp(-ab*t); }
      float3 p=o+d*t; float2 e=float2(.0012,0); float3 n;
      if(solid) n=normalize(float3(inn(s,p+e.xyy)-inn(s,p-e.xyy),inn(s,p+e.yxy)-inn(s,p-e.yxy),inn(s,p+e.yyx)-inn(s,p-e.yyx)));
      else n=normalize(float3(outer(s,p+e.xyy)-outer(s,p-e.xyy),outer(s,p+e.yxy)-outer(s,p-e.yxy),outer(s,p+e.yyx)-outer(s,p-e.yyx)));
      if(solid){
        float3 alb,em;float ro; mat(s,v,(u.scene/100)%10,m,p,n,alb,em,ro); L+=T*em; float c=max(0.,dot(-d,n)); float F=.045+.955*pow(1.-c,5.);
        float z=r.next()*2.-1.,ph=r.next()*6.28318; float3 rnd=float3(sqrt(1.-z*z)*cos(ph),sqrt(1.-z*z)*sin(ph),z);
        if(r.next()<F) d=normalize(reflect(d,n)+rnd*ro); else { d=normalize(n+rnd*.999); T*=alb; }
        o=p+n*.003;
      } else {
        float3 N=in?-n:n; float eta=in?1.46:1./1.46; float c=max(0.,dot(-d,N)); float k2=1.-eta*eta*(1.-c*c); float F=1.;
        if(k2>0.){ float ct=in?sqrt(k2):c; F=.035+.965*pow(1.-ct,5.); }
        if(r.next()<F){ d=reflect(d,N); o=p+N*.003; } else { d=normalize(eta*d+(eta*c-sqrt(k2))*N); o=p-N*.003; in=!in; }
      }
      if(b>4){ float q=min(.96,max(T.x,max(T.y,T.z))); if(r.next()>q)break; T/=q; }
    }
    sum+=float4(min(L,float3(12.)),1)*seen;
  }
  acc[id.y*u.size+id.x]+=sum;
}
