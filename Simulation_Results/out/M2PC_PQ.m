function [v_alpha, v_beta] = M2PC_PQ(Vabc, Iabc, Vdc, Pref, Sinusoidal)
%#codegen
% Dead-beat based modulated MPC of the active and reactive power of the AFE.
% Cost function: tracking error + variation of P and Q, equal weights (lambda = 1).
% P* comes from DCLink_PI.m (1 ms), Q* = 0. Call this function every Ts.
% Equation numbers refer to M2PC_PQ_Derivation.pdf.
%   Vabc, Iabc : grid phase voltages [V] and currents [A], positive into the rectifier
%   Vdc        : DC-link voltage [V]
%   Pref       : active-power reference [W], output of DCLink_PI
%   Sinusoidal : 1 = sinusoidal, balanced currents on an unbalanced grid
%                0 = constant P and zero Q
%                It can be changed while running. No effect on a balanced grid.
%   v_alpha, v_beta : average rectifier voltage for the next Ts [V], to the SVM

% ---- Settings -----------------------------------------------------------
DELAY   = false;        % false: MPC_Lab_AB.slx (voltage applied in the same Ts)
                        % true : DSP, or a one-sample delay before the PWM
L       = 9.5e-3;       % filter inductance [H]
R       = 0.34;         % filter resistance [ohm]
Ts      = 100e-6;       % sampling period [s]
w       = 2*pi*50;      % grid angular frequency [rad/s]
Q_REF   = 0;            % reactive-power reference [var]
I_MAX   = 7;            % peak current limit [A]
N4      = 50;           % samples in a quarter grid period, pi/(2*w*Ts)

persistent vPrev buf idx full
if isempty(vPrev)
    vPrev = [0; 0]; buf = zeros(2, N4); idx = 1; full = false;
end

% ---- Clarke transformation, eq. (1) ---------------------------------
Vabc = double(Vabc(:)); Iabc = double(Iabc(:)); Vdc = double(Vdc(1));
T = [2/3, -1/3, -1/3; 0, 1/sqrt(3), -1/sqrt(3)];
e = T*Vabc;
i = T*Iabc;

% ---- Grid voltage used for P and Q: e, or its positive sequence, eq. (37) ----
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

% ---- Power references with the current limit, eqs. (13) and (14) --------
Pmax = 1.5*norm(ep)*I_MAX;
yref = [min(max(double(Pref(1)), -Pmax), Pmax); Q_REF];

% ---- Delay compensation, eq. (30) ---------------------------------------
if DELAY
    [i, e, ep] = zeroVectorStep(i, e, ep, R, L, Ts, w);
    i = i - Ts/L*vPrev;
end

% ---- P, Q now and after Ts with the zero vector, eqs. (4)-(9) -----------
y = 1.5*[ep(1), ep(2); ep(2), -ep(1)]*i;
[i0, ~, ep1] = zeroVectorStep(i, e, ep, R, L, Ts, w);
M  = [ep1(1), ep1(2); ep1(2), -ep1(1)];
y0 = 1.5*M*i0;

% ---- Power target that minimises the cost function, eq. (16) ----------------
yt = (yref + y)/2;

% ---- Dead-beat voltage for this target, eq. (19) -------------------------
u = 2*L/(3*Ts)/max(ep1.'*ep1, 1)*M*(y0 - yt);

% ---- Duty cycles and cost of the six sectors, eqs. (21)-(26) ------------
Vdc  = max(Vdc, 1);
B    = 1.5*Ts/L*M;
Jmin = inf;
v    = [0; 0];
for s = 1:6
    v1 = 2/3*Vdc*[cos((s-1)*pi/3); sin((s-1)*pi/3)];
    v2 = 2/3*Vdc*[cos(s*pi/3);     sin(s*pi/3)];
    D  = v1(1)*v2(2) - v1(2)*v2(1);
    d1 = abs(u(1)*v2(2) - u(2)*v2(1))/D;
    d2 = abs(v1(1)*u(2) - v1(2)*u(1))/D;
    y1 = y0 - B*v1;
    y2 = y0 - B*v2;
    g1 = sum((yref - y1).^2) + sum((y - y1).^2);
    g2 = sum((yref - y2).^2) + sum((y - y2).^2);
    J  = d1*g1 + d2*g2;
    if J < Jmin                             % the lowest J selects the sector
        Jmin = J;
        v = (d1*v1 + d2*v2)/max(d1 + d2, 1);    % over-modulation: d0 = 0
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
