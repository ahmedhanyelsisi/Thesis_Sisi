/* Two-level active front-end rectifier with four controllers, switched model.
   The circuit is integrated between the exact switching instants (RK4), so the
   PWM has no time quantization. Dead time follows the sign of the leg current.
   Build:  gcc -O2 -o afe afe.c -lm
   Use:    afe name=value ...   (all names are read in main; run.py calls it)   */
#include <stdio.h>
#include <stdlib.h>
#include <math.h>
#include <string.h>
#define PI 3.14159265358979323846
#define S3 1.7320508075688772

static int C_; static char **V_;
static const char *str(const char *n){size_t l=strlen(n);for(int i=1;i<C_;i++)if(!strncmp(V_[i],n,l)&&V_[i][l]=='=')return V_[i]+l+1;return 0;}
static double num(const char *n,double d){const char *s=str(n);return s?atof(s):d;}

/* ---------- plant ---------- */
static double L,R,C,Rl,wg,E,dv,tsag;
static void grid(double t,double *e){            /* phase a: E, b: E-dv, c: E+dv after tsag */
  double d=t<tsag?0:dv,a=E*sin(wg*t),b=(E-d)*sin(wg*t-2*PI/3),c=(E+d)*sin(wg*t+2*PI/3);
  e[0]=(2*a-b-c)/3; e[1]=(b-c)/S3;}
static void deriv(double t,const double *x,const double *s,double *d){
  double e[2],ua=(2*s[0]-s[1]-s[2])/3,ub=(s[1]-s[2])/S3; grid(t,e);
  d[0]=(e[0]-R*x[0]-ua*x[2])/L; d[1]=(e[1]-R*x[1]-ub*x[2])/L; d[2]=(1.5*(ua*x[0]+ub*x[1])-x[2]/Rl)/C;}
static void rk4(double t,double h,double *x,const double *s){
  double a[3],b[3],c[3],d[3],y[3];int i; deriv(t,x,s,a);
  for(i=0;i<3;i++){y[i]=x[i]+h/2*a[i];} deriv(t+h/2,y,s,b);
  for(i=0;i<3;i++){y[i]=x[i]+h/2*b[i];} deriv(t+h/2,y,s,c);
  for(i=0;i<3;i++){y[i]=x[i]+h*c[i];}   deriv(t+h,y,s,d);
  for(i=0;i<3;i++)x[i]+=h/6*(a[i]+2*b[i]+2*c[i]+d[i]);}
static void rot(const double *a,double th,double *b){double c=cos(th),s=sin(th),x=a[0],y=a[1];b[0]=c*x-s*y;b[1]=s*x+c*y;}
static int cmp(const void *a,const void *b){double d=*(double*)a-*(double*)b;return d<0?-1:d>0;}
static double gauss(void){double u=(rand()+1.)/(RAND_MAX+2.),v=(rand()+1.)/(RAND_MAX+2.);return sqrt(-2*log(u))*cos(2*PI*v);}

/* PWM of one period: leg duties dd, pulse centred, dead time td */
static double td; static int cm[3]; static double tc[3]={-1,-1,-1}; static long nsw;
static void period(double t0,double Ts,double *x,const double *dd,FILE *f){
  int n=0,np=(int)(Ts*1e6+.5); double ev[160];
  for(int m=0;m<=np;m++)ev[n++]=m*Ts/np;
  for(int j=0;j<3;j++){double r=(1-dd[j])*Ts/2,q=(1+dd[j])*Ts/2,z[5]={r,q,r+td,q+td,tc[j]+td-t0};for(int i=0;i<5;i++)if(z[i]>0&&z[i]<Ts)ev[n++]=z[i];}
  qsort(ev,n,sizeof(double),cmp); int m=0;
  for(int g=0;g<n-1;g++){
    double a=ev[g],b=ev[g+1],mid=(a+b)/2;
    if(m<np&&a>=m*Ts/np-1e-13){if(f)fwrite(x,sizeof(double),3,f);m++;}
    if(b-a<1e-13)continue;
    int dead=0; for(int j=0;j<3;j++){int c=mid>(1-dd[j])*Ts/2&&mid<(1+dd[j])*Ts/2; if(c!=cm[j]){cm[j]=c;tc[j]=t0+a;nsw++;} dead|=t0+mid-tc[j]<td;}
    int ns=dead?(int)ceil((b-a)/1e-7):1; double h=(b-a)/ns;
    for(int i=0;i<ns;i++){double ia[3]={x[0],-x[0]/2+S3/2*x[1],-x[0]/2-S3/2*x[1]},s[3];
      for(int j=0;j<3;j++)s[j]=t0+mid-tc[j]<td?ia[j]>0:cm[j];
      rk4(t0+a+i*h,h,x,s);}}}

int main(int argc,char **argv){ C_=argc;V_=argv;
  int ctrl=num("ctrl",0);          /* 0 proposed dead-beat M2PC, 1 PI-VOC, 2 FCS-MPC, 3 cost-ratio M2PC */
  int prop=num("prop",0);          /* 1: overmodulation by proportional scaling instead of minimum cost */
  int abscost=num("abs",0);        /* cost-ratio M2PC with absolute instead of squared power errors */
  double T=num("T",.6),Ts=1/num("fs",1e4),w=2*PI*50,Vr=num("vdc",600),fc=num("fc",500);
  L=num("L",20e-3);R=num("R",1);C=num("C",1200e-6);Rl=num("rl",300);E=num("E",310.27);dv=num("dv",0);tsag=num("tsag",-1);
  wg=2*PI*num("fg",50);td=num("td",2)*1e-6;srand((unsigned)num("seed",1));
  double tp=num("tp",1e9),dP=num("dp",600),tp2=num("tp2",1e9),tl=num("tl",1e9),rl2=num("rl2",150),noi=num("ni",0),nov=num("nv",0),hold=num("hold",1e9),pm=num("pmax",1e9);   /* pmax: limit of the power reference, W */
  double Lh=L*num("kl",1),Rh=R*num("kr",1);
  double Kp=2*PI*10*C*Vr,Ki=2*(2*PI*10)*Vr/Rl;               /* voltage loop, 10 Hz, output in W */
  double kp=2*PI*fc*Lh,ki=2*PI*fc*Rh;                        /* PI-VOC current loop */
  int K=(int)(T/Ts+.5),N=(int)(PI/(2*w*Ts)+.5),id=0,full=0,nv=(int)(1e-3/Ts+.5),s0=0;
  double (*buf)[2]=calloc(N,16),x[3]={0,0,num("v0",Vr)},vi[2]={0,0},up[2]={0,0},dp[3]={.5,.5,.5},xi=num("xi0",1221),Pr=xi;
  FILE *fo=str("out")?fopen(str("out"),"wb"):0,*fl=str("log")?fopen(str("log"),"wb"):0;
  for(int k=0;k<K;k++){ double t=k*Ts,e[2],ed[2],ep[2],en[2],i[2],V=x[2]; grid(t,e);
    for(int j=0;j<2;j++){i[j]=x[j]+(noi>0?noi*gauss():0);e[j]+=nov>0?nov*gauss():0;}
    if(t>=tl)Rl=rl2;
    /* positive and negative sequence from the present and the quarter-period old sample */
    ed[0]=full?buf[id][0]:e[1];ed[1]=full?buf[id][1]:-e[0];buf[id][0]=e[0];buf[id][1]=e[1];if(++id>=N){id=0;full=1;}
    ep[0]=.5*(e[0]-ed[1]);ep[1]=.5*(e[1]+ed[0]);en[0]=e[0]-ep[0];en[1]=e[1]-ep[1];
    /* dc-link voltage PI every 1 ms, trapezoidal */
    if(k%nv==0&&t<hold){double er=Vr-V;Pr=Kp*er+xi+Ki*.5e-3*er;if(Pr<pm)xi+=Ki*1e-3*er;else Pr=pm;}
    double Pref=Pr+(t>=tp&&t<tp2?dP:0);
    /* grid at k+1, k+2; current at k+1 from the voltage already in the modulator */
    double p1[2],p2[2],n1[2],n2[2],e1[2],e2[2],i1[2],i0[2];
    rot(ep,w*Ts,p1);rot(ep,2*w*Ts,p2);rot(en,-w*Ts,n1);rot(en,-2*w*Ts,n2);
    for(int j=0;j<2;j++){e1[j]=p1[j]+n1[j];e2[j]=p2[j]+n2[j];
      i1[j]=(1-Rh*Ts/Lh)*i[j]+Ts/Lh*((e[j]+e1[j])/2-up[j]);
      i0[j]=(1-Rh*Ts/Lh)*i1[j]+Ts/Lh*(e1[j]+e2[j])/2;}        /* zero vector during k+1..k+2 */
    double P0=1.5*(p2[0]*i0[0]+p2[1]*i0[1]),Q0=1.5*(p2[1]*i0[0]-p2[0]*i0[1]),B=1.5*Ts/Lh,a=2./3*V;
    double u[2]={0,0},d1=0,d2=0,ex,dd[3];int sec;
    if(ctrl==0){double G=1/(B*(p2[0]*p2[0]+p2[1]*p2[1])),x1=P0-Pref,y1=Q0;u[0]=G*(p2[0]*x1+p2[1]*y1);u[1]=G*(p2[1]*x1-p2[0]*y1);}
    double cs=0,sn=0,er=0,eq=0;
    if(ctrl==1){double th=atan2(ep[1],ep[0]),tm=th+1.5*w*Ts;cs=cos(th);sn=sin(th);
      double idd=cs*i[0]+sn*i[1],iq=-sn*i[0]+cs*i[1];er=Pref/(1.5*E)-idd;eq=-iq;
      double ud=w*Lh*iq-(kp*er+vi[0]),uq=-w*Lh*idd-(kp*eq+vi[1]);cs=cos(tm);sn=sin(tm);
      u[0]=cs*ud-sn*uq+(e1[0]+e2[0])/2;u[1]=sn*ud+cs*uq+(e1[1]+e2[1])/2;}
    if(ctrl>=2){double v[7][2]={{0,0}},g[7],best=1e99;
      for(int s=0;s<7;s++){if(s){v[s][0]=a*cos((s-1)*PI/3);v[s][1]=a*sin((s-1)*PI/3);}
        double p=P0-B*(p2[0]*v[s][0]+p2[1]*v[s][1])-Pref,q=Q0-B*(p2[1]*v[s][0]-p2[0]*v[s][1]);g[s]=abscost?fabs(p)+fabs(q):p*p+q*q;}
      if(ctrl==2){for(int s=0;s<7;s++)if(g[s]<best){best=g[s];s0=s;}u[0]=v[s0][0];u[1]=v[s0][1];}
      else for(int s=1;s<7;s++){int r=s%6+1;double den=g[0]*g[s]+g[s]*g[r]+g[0]*g[r]+1e-12,D1=g[0]*g[r]/den,D2=g[0]*g[s]/den,J=D1*g[s]+D2*g[r];
        if(J<best){best=J;for(int j=0;j<2;j++)u[j]=D1*v[s][j]+D2*v[r][j];}}}
    /* duty cycles of the two adjacent vectors, limited to the hexagon */
    double us[2]={u[0],u[1]},th=atan2(u[1],u[0]);if(th<0)th+=2*PI;sec=(int)(th/(PI/3));if(sec>5)sec=5;
    double v1[2]={a*cos(sec*PI/3),a*sin(sec*PI/3)},v2[2]={a*cos((sec+1)*PI/3),a*sin((sec+1)*PI/3)},D=v1[0]*v2[1]-v1[1]*v2[0];
    d1=(u[0]*v2[1]-u[1]*v2[0])/D;d2=(v1[0]*u[1]-v1[1]*u[0])/D;ex=d1+d2-1;
    if(ex>1e-9){if(prop){d1/=1+ex;d2/=1+ex;}else{d1-=ex/2;d2-=ex/2;if(d1<0){d1=0;d2=1;}if(d2<0){d2=0;d1=1;}}
      for(int j=0;j<2;j++)us[j]=d1*v1[j]+d2*v2[j];}
    else if(ctrl==1){vi[0]+=ki*Ts*er;vi[1]+=ki*Ts*eq;}         /* PI integrators stop at the voltage limit */
    /* leg duties: min-max injection, or the switching state itself for FCS-MPC */
    double ua[3]={us[0],-us[0]/2+S3/2*us[1],-us[0]/2-S3/2*us[1]},mx=fmax(ua[0],fmax(ua[1],ua[2])),mn=fmin(ua[0],fmin(ua[1],ua[2]));
    for(int j=0;j<3;j++){dd[j]=.5+(ua[j]-(mx+mn)/2)/V;dd[j]=dd[j]>1-1e-9?1:dd[j]<1e-9?0:dd[j];}
    if(ctrl==2&&s0==0){double q=dp[0]+dp[1]+dp[2]>1.5;for(int j=0;j<3;j++)dd[j]=q;}
    if(fl){double r[12]={t,Pref,1.5*(ep[0]*i[0]+ep[1]*i[1]),1.5*(ep[1]*i[0]-ep[0]*i[1]),u[0],u[1],us[0],us[1],d1,d2,sec,V};fwrite(r,sizeof(double),12,fl);}
    period(t,Ts,x,dp,fo);                                     /* the voltage found one sample earlier acts now */
    for(int j=0;j<3;j++)dp[j]=dd[j];up[0]=us[0];up[1]=us[1];}
  if(fo)fclose(fo);if(fl)fclose(fl);printf("%.1f\n",nsw/(6*T));return 0;}
