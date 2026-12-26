function [v_alpha, v_beta] = M2PC_PQ_dq(Vabc, Iabc, Vdc, Pref, Sinusoidal)
%#codegen
% Dead-beat based modulated MPC of the active and reactive power of the AFE, dq frame.
% Same inputs, outputs and cost function as M2PC_PQ.m (alpha-beta frame).
% The d axis lies on the positive-sequence grid voltage, so P = 1.5*E*id and Q = -1.5*E*iq.
% Equation numbers refer to the dq version of the CPERE 2027 paper. Call this function every Ts.
%   Vabc, Iabc : grid phase voltages [V] and currents [A], positive into the rectifier
%   Vdc        : DC-link voltage [V]
%   Pref       : active-power reference [W], output of the 1 ms voltage loop
%   Sinusoidal : 1 = sinusoidal, balanced currents on an unbalanced grid
%                0 = constant P and zero Q
%   v_alpha, v_beta : average rectifier voltage for the next Ts [V], to the SVM

% ---- Settings -----------------------------------------------------------
DELAY   = true;        % true: the duty cycles are applied one Ts later
L       = 20e-3;       % filter inductance [H]
R       = 1;           % filter resistance [ohm]
Ts      = 100e-6;      % sampling period [s]
w       = 2*pi*50;     % grid angular frequency [rad/s]
Q_REF   = 0;           % reactive-power reference [var]
I_MAX   = 10;          % peak current limit [A]
N4      = 50;          % samples in a quarter grid period

persistent vPrev buf idx full
if isempty(vPrev)
    vPrev = [0; 0]; buf = zeros(2, N4); idx = 1; full = false;
end

% ---- Clarke transformation ----------------------------------------------
Vabc = double(Vabc(:)); Iabc = double(Iabc(:)); Vdc = max(double(Vdc(1)), 1);
T = [2/3, -1/3, -1/3; 0, 1/sqrt(3), -1/sqrt(3)];
eab = T*Vabc;

% ---- Positive-sequence grid voltage, eq. (7) ----------------------------
eOld = [eab(2); -eab(1)];                   % balanced grid until the buffer is full
if full
    eOld = buf(:, idx);                     % voltage a quarter period ago
end
buf(:, idx) = eab;
idx = idx + 1;
if idx > N4
    idx = 1; full = true;
end
ep = eab;
if Sinusoidal == 1
    ep = 0.5*[eab(1) - eOld(2); eab(2) + eOld(1)];
end

% ---- Angle and amplitude of e+ and Park transformation, eq. (8) ---------
th = atan2(ep(2), ep(1));
E  = max(norm(ep), 1);
e  = park(eab, th);
i  = park(T*Iabc, th);
u  = park(vPrev, th + w*Ts/2);              % the voltage stands still while the frame turns by w*Ts

% ---- Power references with the current limit ----------------------------
Pmax = 1.5*E*I_MAX;
yref = [min(max(double(Pref(1)), -Pmax), Pmax); Q_REF];

% ---- Delay compensation, eq. (4) ----------------------------------------
if DELAY
    i  = zeroVectorStep(i, e, R, L, Ts, w) - Ts/L*u;
    th = th + w*Ts;
end

% ---- P, Q now and after Ts with the zero vector, eq. (9) ----------------
y  = 1.5*E*[i(1); -i(2)];
i0 = zeroVectorStep(i, e, R, L, Ts, w);
y0 = 1.5*E*[i0(1); -i0(2)];

% ---- Power target that minimises the cost function, eq. (12) ------------
yt = (yref + y)/2;

% ---- Dead-beat voltage for this target, eq. (13) ------------------------
cE = 1.5*Ts/L*E;
ud = (y0(1) - yt(1))/cE;
uq = (yt(2) - y0(2))/cE;

% ---- Duty cycles and cost of the six sectors, eqs. (14) to (16) ---------
thv  = th + w*Ts/2;                         % frame angle in the middle of the period
Jmin = inf;
v    = [0; 0];
for s = 1:6
    a1 = (s-1)*pi/3 - thv;
    a2 = s*pi/3 - thv;
    v1 = 2/3*Vdc*[cos(a1); sin(a1)];
    v2 = 2/3*Vdc*[cos(a2); sin(a2)];
    D  = v1(1)*v2(2) - v1(2)*v2(1);
    d1 = abs(ud*v2(2) - uq*v2(1))/D;
    d2 = abs(v1(1)*uq - v1(2)*ud)/D;
    y1 = y0 - cE*[v1(1); -v1(2)];
    y2 = y0 - cE*[v2(1); -v2(2)];
    g1 = sum((yref - y1).^2) + sum((y - y1).^2);
    g2 = sum((yref - y2).^2) + sum((y - y2).^2);
    J  = d1*g1 + d2*g2;
    if J < Jmin                             % the lowest J selects the sector
        Jmin = J;
        v = (d1*v1 + d2*v2)/max(d1 + d2, 1);    % over-modulation: d0 = 0
    end
end

vPrev   = park(v, -thv);                    % back to alpha-beta for the SVM
v_alpha = vPrev(1);
v_beta  = vPrev(2);
end

function y = park(x, th)
y = [cos(th)*x(1) + sin(th)*x(2); -sin(th)*x(1) + cos(th)*x(2)];
end

function i0 = zeroVectorStep(i, e, R, L, Ts, w)
% dq currents after one Ts with the zero vector, eq. (4) with u = 0
i0 = (1 - R*Ts/L)*i + w*Ts*[i(2); -i(1)] + Ts/L*e;
end
