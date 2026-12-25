function [v_alpha, v_beta] = M2PC_PQ(Vabc, Iabc, Vdc, Sinusoidal)
%#codegen
% Dead-beat based modulated MPC of the active and reactive power of the AFE.
% P* comes from the DC-link voltage controller, Q* = 0. Call it every Ts.
% Equation numbers refer to M2PC_PQ_Derivation.pdf.
%   Vabc, Iabc : grid phase voltages [V] and currents [A], positive into the rectifier
%   Vdc        : DC-link voltage [V]
%   Sinusoidal : 1 = sinusoidal, balanced currents on an unbalanced grid
%                0 = constant P and zero Q at every instant
%                It can be changed while running. No effect on a balanced grid.
%   v_alpha, v_beta : average rectifier voltage for the next Ts [V], to the SVM

% ---- Settings -----------------------------------------------------------
DELAY   = false;        % false: MPC_Lab_AB.slx (voltage applied in the same Ts)
                        % true : DSP, or a one-sample delay before the PWM
L       = 9.5e-3;       % filter inductance [H]
R       = 0.34;         % filter resistance [ohm]
Ts      = 100e-6;       % sampling period [s]
w       = 2*pi*50;      % grid angular frequency [rad/s]
VDC_REF = 300;          % DC-link reference [V]
Q_REF   = 0;            % reactive-power reference [var]
KP      = 4.147;        % DC-link PI, eq. (12) [W/V]
KI      = 269.3;        % [W/(V s)]
I_MAX   = 7;            % peak current limit [A]
N4      = 50;           % samples in a quarter grid period, pi/(2*w*Ts)

persistent xi vPrev buf idx full
if isempty(xi)
    xi = 0; vPrev = [0; 0]; buf = zeros(2, N4); idx = 1; full = false;
end

% ---- Clarke transformation, eq. (1) ---------------------------------
Vabc = double(Vabc(:)); Iabc = double(Iabc(:)); Vdc = double(Vdc(1));
T = [2/3, -1/3, -1/3; 0, 1/sqrt(3), -1/sqrt(3)];
e = T*Vabc;
i = T*Iabc;

% ---- Grid voltage used for P and Q: e, or its positive sequence, eq. (30) ----
ed = [e(2); -e(1)];                         % balanced grid until the buffer is full
if full
    ed = buf(:, idx);                       % e a quarter period ago
end
buf(:, idx) = e;                            % always updated, so the input can change
idx = idx + 1;
if idx > N4
    idx = 1; full = true;
end
ep = e;
if Sinusoidal == 1
    ep = 0.5*[e(1) - ed(2); e(2) + ed(1)];
end

% ---- DC-link voltage controller gives P*, eqs. (11) and (13) ------------
err  = VDC_REF - Vdc;
Pref = KP*err + xi;
Pmax = 1.5*norm(ep)*I_MAX;
if abs(Pref) < Pmax || Pref*err < 0         % anti-windup
    xi = xi + KI*Ts*err;
end
yref = [min(max(Pref, -Pmax), Pmax); Q_REF];

% ---- Delay compensation, eq. (24) ---------------------------------------
if DELAY
    [i, e, ep] = zeroVectorStep(i, e, ep, R, L, Ts, w);
    i = i - Ts/L*vPrev;
end

% ---- P, Q now and after Ts with the zero vector, eqs. (4)-(9) -----------
y = 1.5*[ep(1), ep(2); ep(2), -ep(1)]*i;
[i0, ~, ep1] = zeroVectorStep(i, e, ep, R, L, Ts, w);
M  = [ep1(1), ep1(2); ep1(2), -ep1(1)];
y0 = 1.5*M*i0;

% ---- Dead-beat voltage reference, eq. (16) -------------------------------
u = 2*L/(3*Ts)/max(ep1.'*ep1, 1)*M*(y0 - yref);

% ---- Duty cycles and cost of the six sectors, eqs. (18)-(23) ------------
Vdc  = max(Vdc, 1);
B    = 1.5*Ts/L*M;
Jmin = inf;
v    = [0; 0];
for s = 1:6
    v1 = 2/3*Vdc*[cos((s-1)*pi/3); sin((s-1)*pi/3)];
    v2 = 2/3*Vdc*[cos(s*pi/3);     sin(s*pi/3)];
    D  = v1(1)*v2(2) - v1(2)*v2(1);
    d1 = (u(1)*v2(2) - u(2)*v2(1))/D;
    d2 = (v1(1)*u(2) - v1(2)*u(1))/D;
    if d1 < -1e-9 || d2 < -1e-9             % u is not in this sector
        continue
    end
    k  = 1/max(d1 + d2, 1);                 % over-modulation: d0 = 0
    d1 = k*max(d1, 0);
    d2 = k*max(d2, 0);
    y1 = y0 - B*v1;
    y2 = y0 - B*v2;
    g1 = sum(abs(yref - y1)) + sum(abs(y - y1));
    g2 = sum(abs(yref - y2)) + sum(abs(y - y2));
    J  = d1*g1 + d2*g2;
    if J < Jmin
        Jmin = J;
        v = d1*v1 + d2*v2;
    end
end

vPrev   = v;
v_alpha = v(1);
v_beta  = v(2);
end

function [i0, e1, ep1] = zeroVectorStep(i, e, ep, R, L, Ts, w)
% State after one Ts with the zero vector applied, eqs. (7) and (8)
c  = cos(w*Ts);
s  = sin(w*Ts);
e1  = [c*e(1) - s*e(2); s*e(1) + c*e(2)];
ep1 = [c*ep(1) - s*ep(2); s*ep(1) + c*ep(2)];
i0  = (1 - R*Ts/L)*i + Ts/L*(e + e1)/2;
end
