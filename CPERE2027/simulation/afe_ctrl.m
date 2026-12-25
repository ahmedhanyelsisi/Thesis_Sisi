function [ua, ub] = afe_ctrl(Vabc, Iabc, Vdc, mode)
%#codegen
% Controllers of the paper for a MATLAB Function block, called every Ts = 100 us.
%   mode 0: proposed dead-beat M2PC    1: PI-VOC 100 Hz    2: PI-VOC 500 Hz
%        3: cost-ratio M2PC
%   Vabc, Iabc : grid phase voltages [V] and currents [A], positive into the rectifier
%   ua, ub     : rectifier voltage for the SVM. The voltage found at sample k is
%                returned at sample k+1, which models the processor delay.
% Same laws as afe.c; equation numbers are those of the paper.
L = 20e-3; R = 1; Ts = 100e-6; w = 2*pi*50; E = 310.27; N = 50;
VREF = 600; KP = 2*pi*10*1200e-6*VREF; KI = 2*(2*pi*10)*VREF/300;   % 10 Hz voltage loop

persistent buf idx full xi Pr cnt up vi
if isempty(buf)
    buf = zeros(2,N); idx = 1; full = false; xi = 1221; Pr = 1221; cnt = 0; up = [0;0]; vi = [0;0];
end
T = [2/3 -1/3 -1/3; 0 1/sqrt(3) -1/sqrt(3)];
e = T*double(Vabc(:)); i = T*double(Iabc(:)); V = max(double(Vdc(1)),1); md = double(mode(1));

% ---- Positive and negative sequence of the grid voltage
ed = [e(2); -e(1)];
if full, ed = buf(:,idx); end
buf(:,idx) = e; idx = idx + 1;
if idx > N, idx = 1; full = true; end
ep = 0.5*[e(1)-ed(2); e(2)+ed(1)]; en = e - ep;

% ---- DC-link voltage controller, every 1 ms, trapezoidal: active power reference
if mod(cnt,10) == 0
    err = VREF - V; Pr = KP*err + xi + KI*0.5e-3*err; xi = xi + KI*1e-3*err;
end
cnt = cnt + 1;

% ---- Prediction: grid at k+1 and k+2, current at k+1 and at k+2 with the zero vector
rot = @(x,a) [cos(a)*x(1)-sin(a)*x(2); sin(a)*x(1)+cos(a)*x(2)];
p2 = rot(ep,2*w*Ts); e1 = rot(ep,w*Ts) + rot(en,-w*Ts); e2 = p2 + rot(en,-2*w*Ts);
i1 = (1-R*Ts/L)*i  + Ts/L*((e+e1)/2 - up);
i0 = (1-R*Ts/L)*i1 + Ts/L*(e1+e2)/2;
P0 = 1.5*(p2(1)*i0(1)+p2(2)*i0(2)); Q0 = 1.5*(p2(2)*i0(1)-p2(1)*i0(2));
B  = 1.5*Ts/L; a = 2/3*V; u = [0;0]; er = [0;0]; ki = 0;

if md == 0                                          % ---- dead-beat voltage
    G = 1/(B*max(p2.'*p2,1));
    u = G*[p2(1)*(P0-Pr) + p2(2)*Q0; p2(2)*(P0-Pr) - p2(1)*Q0];
elseif md == 3                                      % ---- duty cycles from the cost ratio
    v = zeros(2,7); g = zeros(1,7); best = inf;
    for s = 1:7
        if s > 1, v(:,s) = a*[cos((s-2)*pi/3); sin((s-2)*pi/3)]; end
        p = P0 - B*(p2(1)*v(1,s)+p2(2)*v(2,s)) - Pr; q = Q0 - B*(p2(2)*v(1,s)-p2(1)*v(2,s));
        g(s) = p*p + q*q;
    end
    for s = 2:7
        r = s + 1; if r > 7, r = 2; end
        den = g(1)*g(s) + g(s)*g(r) + g(1)*g(r) + 1e-12;
        D1 = g(1)*g(r)/den; D2 = g(1)*g(s)/den; J = D1*g(s) + D2*g(r);
        if J < best, best = J; u = D1*v(:,s) + D2*v(:,r); end
    end
else                                                % ---- PI-VOC, feedforward + decoupling
    fc = 100; if md == 2, fc = 500; end
    kp = 2*pi*fc*L; ki = 2*pi*fc*R;
    th = atan2(ep(2),ep(1)); idq = rot(i,-th); er = [Pr/(1.5*E)-idq(1); -idq(2)];
    ud = [w*L*idq(2); -w*L*idq(1)] - (kp*er + vi);
    u  = rot(ud, th+1.5*w*Ts) + (e1+e2)/2;
end

% ---- Duty cycles; outside the hexagon the excess is shared equally
th = atan2(u(2),u(1)); if th < 0, th = th + 2*pi; end
s  = min(floor(th/(pi/3)),5);
v1 = a*[cos(s*pi/3); sin(s*pi/3)]; v2 = a*[cos((s+1)*pi/3); sin((s+1)*pi/3)];
D  = v1(1)*v2(2) - v1(2)*v2(1);
d1 = (u(1)*v2(2)-u(2)*v2(1))/D; d2 = (v1(1)*u(2)-v1(2)*u(1))/D; x = d1 + d2 - 1;
if x > 1e-9
    d1 = min(max(d1-x/2,0),1); d2 = 1 - d1; u = d1*v1 + d2*v2;
elseif md == 1 || md == 2
    vi = vi + ki*Ts*er;                             % PI integrators stop at the voltage limit
end
ua = up(1); ub = up(2);                             % voltage of the previous sample
up = u;
end
