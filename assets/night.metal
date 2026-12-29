#include <metal_stdlib>
using namespace metal;
struct Scene{float4 cam,fwd,right,up,info,cars[7],dyn,fx,contact;};
struct V{packed_float3 p,n;packed_float2 uv;float m;};
struct O{float4 pos [[position]];float3 w,p,n,l;float2 uv;float m,id;};
float curve(float z){return 17*sin(.011f*z)+8*sin(.019f*z+2.1f);}
float slope(float z){return .187*cos(.011f*z)+.152*cos(.019f*z+2.1f);}
float3 wp(float3 p){return p+float3(curve(p.z),1.69*sin(p.z*.016f),0);}
vertex O vs(uint i [[vertex_id]],uint inst [[instance_id]],device const V *v [[buffer(0)]],constant Scene& s [[buffer(1)]]){
 V a=v[i];float3 l=a.p,p=l,n=a.n;
 if(a.m>19){
  float4 c=s.cars[inst];float b=slope(c.y)+c.w;
  if(a.m>=38){
   float ang=c.y/.308;float2x2 spin=float2x2(cos(ang),sin(ang),-sin(ang),cos(ang));
   float2 hub=float2(.308,sign(l.z)*1.226);
   p.yz=hub+spin*(l.yz-hub);l=p;n.yz=spin*n.yz;
  }
  float j=sin(1.38*c.y)+.53*cos(1.97*c.y)+1.62*sin(.326*c.y);
  if(a.m!=26&&a.m<38&&!(abs(l.x)>.67&&length(float2(l.y-.308,abs(l.z)-1.226))<.311))p.y+=.0033*j+.008*sin(.41*c.y)*l.x+.0022*l.z*sin(.221*c.y);
  if(inst==0 && s.fx.w>.5){
   bool wheel=a.m>=38 || a.m==26 || (a.m==24 && abs(l.x)>.59 && length(float2(l.y-.308,abs(l.z)-1.226))<.32);
   if(wheel && l.z>0){
    float2 center=float2(sign(l.x)*.748,1.226);
    float h=clamp(s.dyn.x,-.52,.52);
    float2x2 turn=float2x2(cos(h),-sin(h),sin(h),cos(h));
    p.xz=center+turn*(p.xz-center);n.xz=turn*n.xz;
   }else if(!wheel){
    p.y+=s.dyn.y*p.x+s.dyn.z*p.z;
    n=normalize(n+float3(-s.dyn.y,0,-s.dyn.z)*n.y);
   }
   float2x2 yaw=float2x2(cos(c.w),-sin(c.w),sin(c.w),cos(c.w));
   p.xz=yaw*p.xz;n.xz=yaw*n.xz;
   b=slope(c.y);
   p+=float3(c.x,0,c.y-b*p.x);
  }else{
  if(inst>=2){
   float wagon=inst==2||inst==4?1.:0.;
   float high=smoothstep(.55,1.34,p.y);
   p.y+=high*(.21*wagon-.029);
   p.x*=1.054;
   p.z+=smoothstep(.66,1.36,-l.z)*high*(.47-.541*wagon);
   p.z*=1.087;
  }
  p+=float3(c.x+l.z*c.w,0,c.y-b*l.x);
  }
  n=normalize(n+float3(n.z*b,0,-b*n.x));
 }else if(a.m<9)n=normalize(n+float3(n.z*slope(p.z),0,-slope(p.z)*n.x));
 float3 w=wp(p);float3 d=w-s.cam.xyz;
 float z=dot(d,s.fwd.xyz),x=dot(d,s.right.xyz),y=dot(d,s.up.xyz);
 return {float4(x*s.cam.w*.5625+s.right.w*z,y*s.cam.w+s.up.w*z,z*1.00026-.08,z),w,p,n,l,a.uv,a.m,float(inst)};
}
constexpr sampler sm(filter::linear,mip_filter::linear,address::repeat);
float rand(float2 p){float3 p3=fract(float3(p.xyx)*float3(.1031,.11369,.13787));p3+=dot(p3,p3.yzx+19.19);return fract((p3.x+p3.y)*p3.z);}
float modc(float x,float y){return x-y*round(x/y);}
float3 lamp(float z){return (z>376&&z<760)||(z>912&&z<1110)?float3(1,.496,.158):float3(.996,.914,.684);}
float aa(float p,float radius){return 1-smoothstep(radius-fwidth(p)*.54,radius+fwidth(p)*.54+.0001,abs(p));}
float3 windowGlow(float2 uv,float seed,bool bright){
 float2 b=floor(uv);float r=rand(b+seed);
 float2 e=abs(fract(uv)-.5);
 float style=rand(float2(seed,14.31));
 float win=(1-smoothstep(.33,.398,e.x))*(1-smoothstep(.184,.273,e.y));
 float3 wc=mix(float3(1,.545,.233),float3(.587,.811,1),rand(float2(b.y,seed)));
 float level=bright?.85:.19+.09*cos(seed);
 if(style>.511)win*=1.-.81*step(.071,abs(e.y-.113));
 else win*=.79+.2*step(.071,e.x);
 win*=.58+.42*step(.032,abs(fract(uv.x*3.)-.5));
 win*=1.-.71*smoothstep(.22,.31,fract(uv.y)-.51);
 return wc*win*(r<level?.079+1.86*pow(r/level,4.f):.002)*(.55+.45*step(.038,e.x));
}
fragment float4 fs(O f [[stage_in]],float4 scene [[color(0)]],constant Scene& s [[buffer(1)]],texture2d<float> atlas [[texture(0)]],texture2d<float> grain [[texture(1)]],texture2d<float> paving [[texture(2)]],texture2d<float> wall [[texture(3)]]){
 int m=int(f.m+.5);float3 p=f.p,l=f.l;float x=p.x,y=p.y,z=p.z;
 float3 V=normalize(s.cam.xyz-f.w),N=normalize(f.n);
 if(dot(V,N)<0)N=-N;
 if(m==20||m==21||m==22||m==23){
  float3 fine=grain.sample(sm,l.xy*.26+l.zy*.17).rgb-.5;
  N=normalize(N+fine*(m<22?.006:.0013)+.0018*sin(l*31.));
 }
 float3 R=reflect(-V,N);
 float d=distance(s.cam.xyz,f.w);int id=int(f.id+.5);
 bool car=m>=20,tu=(z>176&&z<372)||(z>1120&&z<1376);
 float3 color=0;
 float2 uv=f.uv;
 float3 amber=float3(1,.46,.122);
 float2 surface=abs(N.y)>.65?p.xz:float2(abs(N.x)>.55?z:x,y);
 float3 t=grain.sample(sm,surface*.139).rgb;
 float stains=grain.sample(sm,surface*.019).g;
 float rough=.78,wet=0;
 float3 base=float3(.289,.265,.239)*(.48+.65*t.g+.31*stains),em=0;
 float gloss=.038;float transmission=0;
 if(m==9||m==14||m==10||m==13){
  color=float3(.0044,.0042,.0074)*(.64+.67*t.g)*(.56+.58*stains);
  if((m==9||m==14)&&abs(N.y)<.8){
   float2 q=float2(abs(N.x)>.6?z:x,y);
   float seed=floor((abs(N.x)>.6?x:z)*4);
   color+=windowGlow(q/float2(1.725,3.13),seed,m==14);
   float floorIndex=fract(q.y/3.13);
   color+=float3(.009,.009,.012)*(.59+.39*rand(floor(q)))*step(.81,floorIndex);
   if(m==14)color+=float3(.055,.078,.107)*(.4+t.g);
  }
  if(m==13) color=float3(18,.018,.006);
  if(m==10&&tu)color+=.023*t.g;
 }else if(m==16){
  float2 h=uv-.5;float radius=length(h);
  if(radius>.49)discard_fragment();
  float ring=abs(radius-.413);
  color=ring<.059?float3(1.1,.008,.01):float3(.91,.891,.83);
  float number=abs(length(float2(abs(h.x)-.123,h.y*.67))-.092);
  if((number<.021||abs(h.y)<.022&&h.x<-.04)&&radius<.31)color=.021;
 }else if(m==17){color=float3(.223,.037,.015)*(.69+.26*cos(y*14.));}
 else if(m==18){color=float3(.023,1.,.47)*(abs(uv.y-.5)<.084||abs(uv.x-.5)<.067?2.3:.66);}
 else if(m==19){color=abs(uv.x-.87+abs(uv.y-.5)*1.32)<.231?float3(2.,.021,.001):float3(.723,.696,.638);}
 else if(m==7||m==8||m==5||m==11||m==12||m==15){
  if(m==8)color=lamp(z)*(28.+34.*rand(float2(round(z/32.),sign(x))));
  if(m==7)color=float3(18.,17.16,14.69);
  if(m==5)color=amber*5;
  if(m==11||m==12||m==15){
   uv.y=uv.y*(m==15?.186:.248)+(m==15?.501:m==11?.001:.251);
   color=pow(atlas.sample(sm,uv).rgb,float3(2.0))*(m==15?4.7:1.04);
  }
 }else{
 if(m==1){
  float u=abs(x);
  float4 mixA=paving.sample(sm,p.xz/4.);
  float4 mixB=paving.sample(sm,p.zx/9.81);
  float grit=clamp(1.+(mixA.x-.272)*4.81+(mixB.x-.272)*3.76,.36,1.98);
  N=normalize(N+float3(mixA.z-.5,0,mixA.w-.5)*.81);
  R=reflect(-V,N);
  float patches=grain.sample(sm,float2(x*.297,z*.012)).b;
  float micro=grain.sample(sm,p.xz*.527).r;
  float lines=aa(u-5.31,.088)+aa(u-1.785,.083)*smoothstep(2.6,2.7,abs(modc(z,12.f)));
  float wear=cos(x*3.51)*.066+cos(x*7.03)*.04;
  base=float3(.062,.061,.061)*(.10+micro*.93+stains*.525+wear*1.54+patches*.41);
  base*=grit*(.84+.171*stains+.097*sin(x*3.5));
  float pavement=1.-.31*smoothstep(.46,.79,abs(modc(x,3.57)))*(1.-smoothstep(.88,1.26,abs(modc(x,3.57))));
  base*=pavement;
  float seal=aa(modc(z+sin(x*.891)*.154,36.),.023);
  base*=1.-.69*seal;
  float3 lane=float3(.619,.568,.486);
  if(x>5.04&&z>893.&&z<1058.)lane=float3(.77,.37,.036);
  base=mix(base,lane,lines*(.36+.56*t.g)*min(grit,1.18));
  if(abs(x)>5.49)base*=.31+.46*stains;
  base*=1-.56*aa(modc(z,25.f),.026);
  base*=1-.27*aa(modc(x,3.57)-1.44,.016);
  base*=1-.63*smoothstep(5.35,5.79,u);
  rough=.38+.21*mixA.g;gloss=.067*(1.54-mixA.g);
  if(s.cars[6].z>.5){
   float pool=.45*stains+.28*patches+.27*mixB.g+.065*sin(z*.48+1.6*x);
   wet=.14+.86*smoothstep(.417,.64,pool);
   base*=1.-.41*wet;
   rough=mix(rough,.082,wet);
   gloss+=.32*wet;
   N=normalize(mix(N,float3(0,1,0),.61*wet));R=reflect(-V,N);
  }
 }else if(m==2){
  float4 dr=wall.sample(sm,surface/3.49);
  base*=clamp((dr.x-.513)*2.11+1.,.13,1.67);
  N=normalize(N+float3(0,dr.w-.5,dr.z-.5)*.49);R=reflect(-V,N);
  float2 anchor=float2(modc(z+.365,.865),modc(y+.171,.555));
  base*=1.-.519*aa(length(anchor),.021);
  base*=.62+.49*smoothstep(0.,.9,y)-.21*aa(modc(z,4.f),.018);
  base*=.57+.56*grain.sample(sm,float2(z*.36,y*.042)).b;
  base*=1-.22*aa(modc(y+.19,.42),.006);
 }else if(m==3){
  base=wall.sample(sm,surface/6.).x*float3(.238,.263,.291)*(.43+.83*t.g+.23*stains);
  base*=1-.46*aa(modc(y,.122),.013)-.32*aa(modc(y,.825),.019);
  gloss=.118;rough=.51;
 }else if(m==6){
  base*=clamp(wall.sample(sm,surface/5.38).x*2.,.29,1.39)*float3(1.47,1.51,1.54)*(.94-.27*aa(modc(y,.263),.007)-.27*aa(modc(z,.546),.007));
  if(abs(y-1.65)<.136)base*=float3(.16,.42,.49);
  if(y>4.77)base*=.29; rough=.31;gloss=.084;
 }else if(m==4){base*=.515;rough=.394;gloss=.216;}
 if(car){
  float2 wheel=float2(l.y-.308,abs(l.z)-1.226);
  if(m==20&&length(wheel)<.327&&abs(l.x)>.67)discard_fragment();
  float3 paint=id==0?float3(.009,.079,.226):id==1?float3(.004,.003,.006):id==2?float3(.32,.33,.32):id==3?float3(.114,.012,.014):float3(.046,.047,.063);
  base=paint;gloss=.288;rough=.097;
  if(m==20&&abs(l.x)<.65&&l.z<.64&&l.z>-1.46&&l.y>.62)base=.002;
  if(m==20&&l.z< -1.916&&l.y>.493&&l.y<.532)base*=.16;
  if(m==20&&abs(l.x)>.821&&l.z>-.56&&l.z<.7&&l.y<.185)base*=.39;
  if(m==35||m==36){base=m==35?float3(.005,.0046,.005):float3(.042,.023,.013);gloss=.007;rough=.61;}
  if(m==37){base=.004;gloss=.784;rough=.078;}
  if(m==38||m==39){base=m==38?(id==0?float3(.442,.419,.377):float3(.121,.095,.073)):float3(.035);gloss=.37;rough=.29;}

  if(m==22||m==23){
   base=float3(.001,.002,.003);gloss=.184;rough=.084;
   transmission=(m==23&&l.z<-.567?.23:.49)*smoothstep(.0,.47,abs(dot(N,V)));
   if(m==22&&l.z<0)transmission*=.49;
   if(m==23){
    float silhouette=1-smoothstep(.067,.098,length(float2(l.y-1.137,(l.z-.005)*.78)));
    base+=float3(.014,.012,.008)*(1-silhouette)*smoothstep(.88,1.31,l.y);
   }
   if(m==22&&l.z<0){
    base+=.014*aa(modc(l.y,.038),.0014);
    if(id==0&&abs(l.x)<.342&&l.y>1.122&&l.y<1.224){
     float2 st=float2(l.x/.684+.5,.875+(.125*(1.224-l.y)/.102));
     float print=atlas.sample(sm,st).r;base+=print*.54;transmission*=1.-print;
    }
   }
  }
  if(m==24){base=.012;rough=.59;gloss=.032;}
  if(m==25){base=.245;rough=.191;gloss=.81;if(length(wheel)<.053){base=.11;gloss=.61;}}
  if(m==26){base=.092;rough=.27;gloss=.18;
    float a=atan2(wheel.y,wheel.x)+z/.307;
    base*=.61+.17*cos(a*8);base+=.075*aa(length(wheel)-.177,.006);}
  if(m==27||m==28||m==29||m==33){
   float b=s.cars[id].z;
   float ax=abs(l.x);float2 u=float2(ax-.626,l.y-.672);
   float lens=smoothstep(.004,.012,abs(modc(l.y,.019)))*.24+.74;
   float hot=exp(-length(u*float2(12.,35.)));
   float inner=exp(-length((u+float2(.107,0))*float2(19.,38.)));
   float rim=1-smoothstep(.088,.098,abs(l.y-.71));
   float edge=smoothstep(.38,.424,ax)*(1-smoothstep(.757,.855,ax))*rim;
   base=float3(.089,.001,.001);gloss=.204;
   float3 lit=float3(1,.008,.001)*(.32+16*hot+9*inner)+float3(2.1,.687,.047)*(hot+inner);
   em=(lit*edge*lens+.059*float3(1,.01,0))*(1+b*4);
   if(l.y>.732){
    float reverse=1-smoothstep(.448,.465,ax);
    base=mix(float3(.265,.071,.008),float3(.39,.403,.396),reverse);
    em=base*(.4+1.384*exp(-abs(ax-.607)*19))*lens;
   }
   if(m==28){em=amber*.37;base=amber*.19;}
   if(m==33)em=float3(17,.121,.011)*b*(.55+.45*cos(l.x*337));
  }
  if(m==30){
   float u=abs(l.x);
   em=(u>.715?float3(3.43,.731,.08):float3(1,.931,.727)*(3.+35.*exp(-length(float2((u-.584)*11,(l.y-.564)*23)))))*(.57+.43*abs(cos(l.x*124.)));base=.21;
  }
  if(m==31){base=float3(.042,.006,.008);}
  if(m==32){base=pow(atlas.sample(sm,float2(.001+uv.x*.498+(id%2)*.5,.689+uv.y*.185)).rgb,float3(2.0));gloss=.028;em=base*float3(.86,.61,.296);}
 }
 float3 ambient=tu?float3(.151,.142,.118):float3(.047,.046,.069);
 float3 diff=ambient*(.71+.29*N.y),spec=0;
 float gridStep=tu?12.:32., plane=tu?4.89:8.68, off=tu?5.68:4.116;
 float zz=z-modc(z,gridStep);
 for(int j=-1;j<=1;j++){
  float az=zz+gridStep*j;
  float3 lc=tu?float3(.91,.859,.726):lamp(az);
  for(int side=-1;side<=1;side+=2){
   float variant=rand(float2(az,float(side)));
   float3 D=wp(float3(float(side)*off,plane,az))-f.w;
   float q=dot(D,D);float3 L=D*rsqrt(q+.0001);
   float br=(.63+.676*variant)*(tu?16.:46.)/(q+5.)*smoothstep(-.05,.44,L.y);
   diff+=lc*br*saturate(dot(L,N));
   float h=saturate(dot(R,L));
   float a=rough*rough;
   if(wet>0){
    float stripe=exp(-abs(R.x-L.x)*34.-abs(R.y-L.y)*6.);
    spec+=lc*br*wet*stripe*(.76+wet*2.35);
   }
   spec+=lc*gloss*br*(.007+pow(h,5./a)*(.475/a));
  }
 }
 if(car){
  float3 r=R;r.x-=slope(z)*r.z;r.y-=.027*cos(z*.016)*r.z;
  float wd=(5.88*sign(r.x)-x)/(r.x+.00001);
  float ry=y+wd*r.y,rz=z+wd*r.z;
  float fres=pow(1-saturate(dot(V,N)),4.f);
  float3 env=float3(.041,.045,.086)*(.24+.67*saturate(r.y*4));
  bool acoustic=rz<176.|| (rz>720.&&rz<912.) ||(rz>1080.&&rz<1120.);
  if(ry>0&&ry<(tu?6.6:acoustic?4.4:1.75)){
   float level=.19+.81*pow(.5+.5*cos(rz*6.283/gridStep),2.f);
   env=(tu?float3(.46,.312,.24):lamp(rz)*.341)*level*(.72+.24*sin(ry*32.));
   env*=1.-.72*exp(-abs(modc(rz,4.))*11.);
   env+=.228*exp(-abs(ry-1.23)*12.);
   if(tu)env*=1.-.851*exp(-abs(ry-1.65)*16.);
  }else if(ry>0&&!tu){
   env+=.39*windowGlow(float2(rz,ry)*1.41,6.,false);
   env+=float3(.159,.321,.691)*exp(-abs(modc(rz+13.,94.))*.528)*exp(-abs(ry-6.)*1.5);
  }else if(ry<=0.){
   env+=lamp(rz)*.093*(.5+.45*cos(rz*.26));
  }
  env+=float3(.13,.14,.164)*exp(-abs(r.y-.11)*18.);
  if(tu){
   env+=float3(10.,7.4,4.11)*exp(-abs(ry-4.9)*7.)*(1.-smoothstep(1.41,2.,abs(modc(rz,12.))));
   env+=float3(.27,.196,.12)*exp(-abs(ry-4.947)*2.);
  }
  // image of nearby roof signs, other vehicles' lamps and guardrails
  for(int j=0;j<3;j++){
   float4 oc=s.cars[j==2?6:j];if(id==j)continue;
   for(int k=-1;k<=1;k+=2){
    float dz=oc.y-z;
    float3 h=float3(oc.x+.617*k-x,.666-y,dz-sign(dz)*1.96);
    float v=max(dot(h,r),0.)/dot(r,r);
    float sep=length((h-r*v)*float3(1,1.9,1));
    float refl=exp(-sep/(.119+v*.025))*6.5/(1.+v*v*.035);
    env+=refl*(dz>=0?float3(1,.009,.001)*(1.+oc.z*2.):float3(.85,.91,1.));
   }
  }
  if(m!=35&&m!=36)spec+=env*gloss*(.222+1.43*fres);
  if(m==20||m==21){
   spec+=float3(.014,.016,.018)*exp(-abs(l.y-.833)*90.);
   if(abs(l.x)>.765)spec*=.36+.64*smoothstep(.002,.016,abs(l.z+.58));
  }
  if(m==27)em*=.77+.23*smoothstep(.002,.014,abs(modc(l.x-.051,.114)));
 }
 float occ=1;
 for(int k=0;k<7;k++){
  if(car&&k==id)continue;
  float4 c=s.cars[k];
  float dx=x-c.x,dz=z-c.y;
  if(abs(dz)>48)continue;
  if(k<6){
   float rr=length(float2(dx*.911,dz*.464));
   if(k==0 && s.fx.w>.5){
    float2 body=float2(dx*cos(c.w)-dz*sin(c.w),dx*sin(c.w)+dz*cos(c.w));
    rr=length(body*float2(.911,.464));
    if(m==1)occ*=.29+.71*smoothstep(.06,.43,length(abs(body)-float2(.73,1.23)));
   }
   if(m==1)occ*=.025+.975*smoothstep(.77,1.46,rr);
   float rear=-1.96*sin(c.w);
   float3 D=float3(-dx+rear,.69-y,-dz-1.96*cos(c.w));
   if(wet>0 && dz< -1.65 && dz> -16){
    float strip=abs(abs(dx-rear)-.612*cos(c.w));
    float tail=exp(-strip*(10.+dz*.36)+.33*(dz+2.));
    spec+=float3(.88,.017,.002)*tail*wet*(.27+c.z*1.65);
   }
   float fall=1./(1.+dot(D,D)*1.37);
   float3 red=float3(1,.014,.002)*(1.25+c.z*10.4)*fall*smoothstep(-2.,1.,D.z);
   diff+=red*(.35+1.24*saturate(dot(N,normalize(D))));
   spec+=red*gloss*pow(saturate(dot(normalize(D),R)),12.)*4.;
  }
  if(dz>1.8){
   float beam=1-smoothstep(.53,1.02,abs(dx-dz*c.w)/(.92+dz*.335));
   float cutoff=1-smoothstep(.75,1.016,y-.008*dz);
   float3 hit=mix(float3(.877,.909,1.),float3(1.,.92,.578),smoothstep(6.,13.,dz))*beam*cutoff*smoothstep(1.8,3.1,dz)*(1-smoothstep(20.,48.,dz))*1.72/(1.+.006*dz*dz);
   float spread=.79+.23*cos(dx*1.64);
   float pattern=smoothstep(-.116,.061,.9-y+dz*.004+max(-dx,0.)*.132);
   diff+=hit*spread*pattern*(m==1?.78:.36+.74*saturate(-N.z));
   if(car&&k==6)spec+=float3(.071,.061,.049)*beam*saturate(-N.z)*exp(-abs(y-.552)*7.-abs(abs(dx)-.643)*2.1)*1.4;
   if(car)spec+=hit*.048*exp(-abs(y-.64)*4.);
  }
 }
 float blue=exp(-abs(z-998.)*.075)+exp(-abs(z-593.)*.09)+exp(-abs(z-1018.)*.093);
 diff+=float3(.08,.474,1.96)*blue;
 color=(base*diff+spec)*occ+em;
 if(car){
  color*=.24+.76*smoothstep(.022,.366,l.y);
  if(m==32)color=mix(color,float3(.897,.472,.226),.91)*(.84+.29*smoothstep(.04,.31,uv.y))*(.86+.25*pow(sin(uv.x*3.14),2.));
 }
 }
 float haze=1-exp(-d*.00215);
 color=mix(color,float3(.016,.011,.021),haze);
 if(transmission>0.)color+=min(scene.rgb,float3(6.))*transmission*float3(.84,.923,.9);
 return float4(min(color,64.f),car?-d:d);
}
constexpr sampler sp(filter::linear,mip_filter::linear,address::clamp_to_edge);
float3 halo(texture2d<float> tex,float2 u,float lv,float2 px){
 float3 v=tex.sample(sp,u,level(lv)).rgb*4;
 for(int k=0;k<6;k++){
  float a=k*1.0472;
  v+=tex.sample(sp,u+float2(cos(a),sin(a))*px*exp2(lv),level(lv)).rgb;
 }
 return v*.1;
}
// Threshold in linear HDR, before filtering down the pyramid.
kernel void isolate(texture2d<float,access::read> src [[texture(0)]],texture2d<float,access::write> dst [[texture(1)]],uint2 id [[thread_position_in_grid]]){
 float3 sum=0;
 for(uint i=0;i<4;i++){
  uint2 pos=min(id*2+uint2(i%2,i/2),uint2(src.get_width(),src.get_height())-1);
  float3 a=src.read(pos).rgb;
  float peak=max(a.r,max(a.g,a.b));
  sum+=a*(max(peak-1.,0.)/max(peak,1.));
 }
 dst.write(float4(sum*.25,1),id);
}
// Trilinear 17^3 LUT encoded as a strip of 17 blue slices.
float3 grade(texture2d<float> lut,float3 v){
 float3 cell=saturate(v)*16;
 float b=min(15.,floor(cell.b));
 float2 uv=(cell.rg+float2(17*b,0)+.5)/float2(289,17);
 return mix(lut.sample(sp,uv,level(0)).rgb,lut.sample(sp,uv+float2(1./17.,0),level(0)).rgb,cell.b-b);
}
kernel void film(texture2d<float> tex [[texture(0)]],texture2d<float,access::read_write> accum [[texture(1)]],texture2d<float,access::write> dst [[texture(2)]],texture2d<float> hot [[texture(3)]],texture2d<float> lut [[texture(4)]],constant Scene& s [[buffer(0)]],uint2 gid [[thread_position_in_grid]]){
 float2 size=float2(dst.get_width(),dst.get_height()),px=1./size,uv=(float2(gid)+.5)*px,xy=uv-.5;
 float t=s.info.x;
 float r=dot(xy,xy);
 float2 u=.5+xy*(.965+.073*r);
 bool cinema=s.cars[6].z<.5;
 float speed=s.fx.x, boost=s.fx.y, impact=s.fx.z;
 float through=cinema&&((t>5.7&&t<11.63)||(t>18&&t<22.79)||t>34.81)?1.:0.;
 float driver=cinema?1.:0.;
 u.x+=driver*.0016*xy.y*sin(t*32.);
 u.y+=driver*.0007*xy.x*cos(t*17.);

 float4 pix=tex.sample(sp,u,level(.18));
 float2 axis=(u-.5)*float2(3.55556,-2.)/s.cam.w;
 float3 ray=s.fwd.xyz+axis.x*s.right.xyz+axis.y*s.up.xyz;
 float dep=max(1.,abs(pix.w))/length(ray);
 float3 vel=float3(slope(s.cam.z),.027*cos(.016*s.cam.z),1.)*s.info.y;
 float2 motion=(axis*dot(vel,s.fwd.xyz)-float2(dot(vel,s.right.xyz),dot(vel,s.up.xyz)))*float2(.28125,-.5)*s.cam.w/(dep*57.);
 if(!cinema)motion+=xy*(.021*speed*speed+.084*boost+.044*impact)*r*3.;
 if(pix.w<0)motion*=.009;
 motion/=max(1.,length(motion)*7.);
 float3 a=pix.rgb;float wg=1;
 for(int i=0;i<12;i++){
  float2 q=u+motion*((i-5.5)/12.);
  float4 val=tex.sample(sp,q,level(.25));
  float weight=val.w*pix.w<0?0.:1.;
  a+=val.rgb*weight;wg+=weight;
 }
 a/=wg;
 float3 wide=halo(tex,u,5.4,px);
 float3 bloom=halo(tex,u,2.25,px)*.132+halo(tex,u,3.8,px)*.131+wide*.114;
 if(!cinema){
  float3 highlights=halo(hot,u,1.1,2*px)*.16+halo(hot,u,2.95,2*px)*.18+halo(hot,u,4.35,2*px)*.125;
  bloom=highlights;
 }
 float focus=s.info.z;
 float optical=driver*(.143+.068*sin(t*2.7)+.043*sin(t*7.9));
 float2 fringe=xy*(.0028+.0023*r);
 float3 soft=tex.sample(sp,u,level(1.02+optical)).rgb;
 soft.r=tex.sample(sp,u+fringe,level(1.26)).r;
 soft.b=tex.sample(sp,u-fringe,level(1.33)).b;
 a=mix(a,soft,driver*(.226+optical*.87)*min(1.,.25+float(s.info.y<20.)));
 
 if(focus>.001){
  float3 disk=0;
  for(int j=0;j<47;j++){
   float b=j*2.39996;disk+=tex.sample(sp,u+float2(cos(b),sin(b))*sqrt((j+.5)/47.)*focus*.023*float2(.5625,1),level(focus*1.9)).rgb;
  }
  a=mix(a,disk/47.,min(focus*2.,1.f));
 }
 float m=0.;
 for(int i=0;i<3;i++){
  float2 grid=uv*float2(19.,10.7)*(1.+i*.368)+float(i)*.433;
  float2 p=floor(grid);
  float h=rand(p);
  float dist=length(fract(grid)-.2-.6*float2(rand(p+4.1),rand(p-3.21)));
  m+=smoothstep(.921,1.,h)*(1-smoothstep(.096,.191,dist))*(.51+.27*smoothstep(.048,.146,dist));
 }
 float3 streak=0.;
 for(int i=-5;i<=5;i++){
  float2 q=u+float2(float(i)*.0053,0);
  streak+=max(tex.sample(sp,q,level(2.4)).rgb-1.12,0.)*(1.-abs(float(i))*.153);
 }
 float3 atmosphere=halo(tex,u,6.85,px);
 float3 local=halo(tex,u,4.71,px);
 float3 c=a+bloom*1.04+(wide+atmosphere)*m*.318+streak*float3(.012,.009,.006);
 float2 flareUV=.5-xy*.833;
 float3 ghosts=halo(tex,flareUV,4.15,px);
 c+=max(ghosts-.617,0.)*float3(.021,.024,.016);
 c+=max(atmosphere-.171,0.)*float3(.076,.067,.053);
 if(cinema){
  float dust=0;
  for(int j=0;j<3;j++){
   float2 tile=(uv+.022*float2(sin(t*1.41),cos(t*2.17)))*float2(9.,5.06)*(1.+j*.561)+j*3.47;
   float2 b=floor(tile);
   float q=rand(b+4.31);
   float2 v=fract(tile)-.17-.66*float2(rand(b+11.),rand(b+3.1));
   float r=length(v);
   float spot=1.-smoothstep(.049+.116*q,.081+.117*q,r);
   float rim=exp(-abs(r-.041-.121*q)*66.);
   dust+=step(.889,q)*(.47*spot+.39*rim)*(.34+.68*rand(b+1.43));
  }
  float3 scatter=(atmosphere*.58+wide*.7+local*.2);
  c+=scatter*dust*(.054+.54*(1.-through))*(.195+.99*focus);
  // slightly out of focus dashboard / near edge of a sidelight and door card
  float wobble=.009*sin(t*3.6)+.006*sin(t*7.44);
  float lower=1.006-.118*xy.x*xy.x+.037*xy.x+wobble;
  float silk=smoothstep(lower-.028,lower+.024,uv.y);
  float trim=exp(-abs(uv.y-lower+.019)*111.);
  float3 interior=float3(.002,.003,.004)+.042*atmosphere+.045*wide;
  if(through>.5){
   float sash=.95+.083*xy.x+wobble*1.75;
   float door=smoothstep(sash-.025,sash+.043,uv.y);
   float3 carpaint=float3(.023,.002,.003)+float3(.52,.018,.007)*atmosphere;
   float mirror=length(float2((uv.x-.979-wobble)*6.41,(uv.y-.89-wobble)*7.94));
   float coat=exp(-abs(mirror-1.)*7.);
   if(t>7.93&&t<11.63){
    float on=smoothstep(7.93,9.12,t);
    float v=length(float2((uv.x-.004-wobble)*6.28,(uv.y-1.11+.168*on)*11.3));
    c=mix(c,carpaint*(.3+1.2*exp(-abs(v-.916)*6.))*(.37+1.17*smoothstep(.57,.84,v)),1.-smoothstep(1.,1.24,v));
   }
   c=mix(c,interior*.34+carpaint*exp(-abs(uv.y-sash-.008)*73.),door);
  }else{
   c=mix(c,interior,silk*.92)+trim*float3(.007,.004,.004);
  }
  float3 inside=tex.sample(sp,float2(uv.x,.98-uv.y*.19),level(4.5)).rgb;
  c+=.026*max(inside-.145,0.)*smoothstep(.35,.8,uv.y);
 }
 
 if(cinema){
  c.r+=.09*(tex.sample(sp,u+xy*.002,level(.55)).r-pix.r);
  c=max(c-.012,0.)*.708*s.fwd.w*(1.-r*1.52);
 }else{
  float2 offset=xy*r*(.0075*speed+.013*boost+.037*impact);
  float2 split=float2(tex.sample(sp,u+offset,level(.35)).r,tex.sample(sp,u-offset,level(.35)).b);
  c.rb+=(split-pix.rb)*(.31*speed+.21*impact)*step(0.,pix.w);
  c=max(c-.004,0.)*.91*s.fwd.w*(1.-r*(.78+.73*speed+.23*boost));
  c+=impact*impact*smoothstep(.11,.51,r)*float3(.51,.008,.001);
 }
 c*=float3(1.013,.998,.976);
 
 c=c*(2.51*c+.03)/(c*(2.43*c+.59)+.14);
 c=pow(saturate(c),float3(.548));
 if(!cinema)c=grade(lut,c);
 float noise=(rand(float2(gid)+fract(floor(t*24.)*.731)*214.)-.5)*.035;
 c=mix(c,float3(dot(c,float3(.299,.587,.114))),.039);
 float3 grainRGB=float3(rand(floor(float2(gid)*.35)+fract(t*.135)*611.),rand(floor(float2(gid)*.35)+fract(t*.17)*741.),rand(floor(float2(gid)*.35)+fract(t*.193)*351.));
 c+=noise+.015+float3(.004,.002,.009)+(grainRGB-.5)*.021;
 
 c*=s.info.w;
 float4 avg=float4(c,1);
 if(s.right.w!=0)avg+=accum.read(gid);
 accum.write(avg,gid);dst.write(float4(avg.rgb/avg.w,1),gid);
}

// Average subframes in linear HDR, then resolve the lens and grade once.
kernel void integrate(texture2d<float,access::read> src [[texture(0)]],
 texture2d<float,access::read_write> sum [[texture(1)]],constant uint &n [[buffer(0)]],uint2 id [[thread_position_in_grid]]){
 float4 v=src.read(id);
 if(n>0){
  float4 prev=sum.read(id);
  v.rgb=(prev.rgb*float(n)+v.rgb)/(float(n)+1.);
  v.w=prev.w;
 }
 sum.write(v,id);
}

struct Trail {float4 pos [[position]];float2 uv;float density,kind,seed;};
vertex Trail trail_vs(uint v [[vertex_id]],uint inst [[instance_id]],constant Scene& s [[buffer(1)]],constant float4* history [[buffer(2)]]){
 const float2 square[6]={{0,0},{1,0},{0,1},{0,1},{1,0},{1,1}};
 float2 uv=square[v];
 float2 q=uv*2.-1.;
 float side=(inst%2)*2.f-1.f;
 uint j=(inst/2)%47;
 float age=(float(j)+.5)/47.;
 float4 c=s.cars[0];
 float3 p=0;float density=0,kind=0;
 float seed=rand(float2(float(j),side));
 if(inst<94){
  float4 k=history[j+uint(uv.y)];
  float2 offset=float2(.745*side+.108*q.x,-1.226);
  float2 rear=k.xy+float2x2(cos(k.z),-sin(k.z),sin(k.z),cos(k.z))*offset;
  p=wp(float3(rear.x,.016,rear.y));
  density=k.w*.79;
 }else if(inst<188){
  kind=1;
  float4 k=history[j];
  float2 offset=float2(.735*side,-1.325);
  float2 rear=k.xy+float2x2(cos(k.z),-sin(k.z),sin(k.z),cos(k.z))*offset;
  seed=rand(float2(floor(k.y*4),side));
  p=wp(float3(rear.x+side*age*1.72,.19+age*(1.75+seed),rear.y+age*12.));
  p+=(s.right.xyz*q.x+s.up.xyz*q.y)*(.39+age*(2.5+seed));
  density=k.w*(1.-age)*.76;
 }else if(inst<218){
  kind=2;
  float a=fract(seed+.98-s.contact.x);
  float3 dir=float3(-s.contact.y*(.15+seed),.74*rand(float2(seed,2.1))-a*.56,-3.2-seed*1.6);
  p=wp(float3(s.contact.y*5.58,.22,c.y-.9)+dir*(a+q.x*.048));
  p+=s.up.xyz*q.y*(.006+.012*seed);
  density=s.contact.x*(1.-a);
 }else{
  kind=3;
  float2 tail=c.xy+float2x2(cos(c.w),-sin(c.w),sin(c.w),cos(c.w))*float2(.58,-2.14);
  p=wp(float3(tail.x,.19,tail.y))+(s.right.xyz*q.x+s.up.xyz*q.y)*.154;
  density=max(s.contact.z,.32*s.fx.y)*(.55+.45*sin(s.info.x*111.));
 }
 float3 d=p-s.cam.xyz;
 float z=dot(d,s.fwd.xyz);
 float4 clip=float4(dot(d,s.right.xyz)*s.cam.w*.5625+s.right.w*z,dot(d,s.up.xyz)*s.cam.w+s.up.w*z,z*1.00026-.08,z);
 if(density<.001 && kind>0)clip=float4(0,0,2,1);
 return {clip,q,density,kind,seed};
}
fragment float4 trail_fs(Trail a [[stage_in]], float4 scene [[color(0)]],texture2d<float> grain [[texture(1)]]){
 float2 q=a.uv;
 if(a.kind<.5)scene.rgb*=1.-a.density*(1.-smoothstep(.59,1.,abs(q.x)));
 else if(a.kind<1.5){
  float n=grain.sample(sm,q*.009+a.seed,level(0)).b;
  float f=saturate(1.-dot(q,q)+.39*(n-.55));
  scene.rgb=mix(scene.rgb,float3(.29,.284,.31)*(.54+n),f*f*a.density);
 }else if(a.kind<2.5)scene.rgb+=float3(24.,5.,.32)*a.density*(1.-abs(q.y));
 else scene.rgb+=float3(22.,6.5,2.1)*exp(-dot(q,q)*4.7)*a.density;
 return scene;
}

// Draw the dashboard after the lens effects to preserve sharp text.
struct DashItem { float4 rect,color,style; };
struct DashRaster { float4 pos [[position]];float2 uv;float4 color;float id; };
vertex DashRaster dash_vs(uint v [[vertex_id]],uint inst [[instance_id]],constant DashItem* items [[buffer(0)]]){
 const float2 square[6]={{0,0},{1,0},{0,1},{0,1},{1,0},{1,1}};
 float2 uv=square[v];
 DashItem it=items[inst];
 float2 p=it.rect.xy+uv*it.rect.zw;
 p.x+=it.style.y*(.5-uv.y);
 return {float4(p*float2(1./640.,-1./360.)+float2(-1,1),0,1),uv,it.color,it.style.x};
}
fragment float4 dash_fs(DashRaster a [[stage_in]],float4 scene [[color(0)]],texture2d<float> atlas [[texture(0)]]){
 float alpha=a.color.a;
 if(a.id>=0){
  float2 cell=float2(fmod(a.id,16.f),floor(a.id/16));
  alpha*=atlas.sample(sp,(cell+a.uv)/16.).r;
 }
 return float4(mix(scene.rgb,a.color.rgb,alpha),1.);
}
