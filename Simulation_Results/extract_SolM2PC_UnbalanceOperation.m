% Extract the last 5 steady-state cycles from IOPC_MPC_Lab_AB and export figures.
% Requires these signals to be logged in the model (exact names):
%   Vdc Idc Id Iq Va Vb Vc Ia Ib Ic
%
% Figures exported (each as .pdf and .eps, vector):
%   SolM2PC_VIabc.pdf      three-phase voltages and currents
%   SolM2PC_Vdc.pdf        DC-link voltage
%   SolM2PC_Idc.pdf        DC current
%   SolM2PC_Idq.pdf        dq currents
%   SolM2PC_Iabc_FFT.pdf   harmonic spectrum and THD of i_abc (fundamental = 50 Hz)
%   SolM2PC_Vdc_FFT.pdf    spectrum and THD of V_dc       (fundamental = DC, 0 Hz)
%   SolM2PC_Eff.pdf        efficiency eta = P_dc/P (trailing window of effCyc cycles)
%   SolM2PC_PF.pdf         power factor PF = P/S and displacement factor cos(phi_1)
%                     (both: each point computed over the last grid cycle,
%                     one-cycle trailing window, values box below the plot)
%
%   Unbalanced-grid analysis (Chapter 4):
%   SolM2PC_Pin.pdf        p_in(t) with its dc, cos(2wt) and sin(2wt) terms
%   SolM2PC_Qin.pdf        q_in(t), same split
%   SolM2PC_Pout.pdf       p_out(t), same split, checked against the DC-side power
%   SolM2PC_Qout.pdf       q_out(t), same split
%   SolM2PC_PQ.pdf         grid-side vs bridge-side active and reactive power
%   SolM2PC_Unbalance.pdf  voltage and current unbalance factors u(t), u_i(t)
%   SolM2PC_AlphaBeta.pdf  alpha-beta loci of e and i with the sequence vectors
%   SolM2PC_SeqV.pdf       grid voltages and their +, -, 0 sequence amplitudes
%   SolM2PC_SeqI.pdf       grid currents and their +, -, 0 sequence amplitudes
%   SolM2PC_Unbalance_Table.tex  LaTeX table: simulation vs sequence model
%   The unbalanced phase(s) are detected from the grid voltages and every file
%   name above gets them after SolM2PC_: SolM2PC_PhaseA_VIabc.pdf,
%   SolM2PC_PhaseBC_VIabc.pdf, ... (SolM2PC_Balanced_* if none is off).
%   All files go to the folder SolM2PC_Unbalance (the normal-operation figures
%   of Chapter 2 have the same names and are not overwritten).
%
% Efficiency: P = mean(v_a i_a + v_b i_b + v_c i_c) is the active power taken
% from the grid (at the measured grid voltages), P_dc = mean(V_dc I_dc) the
% power delivered to the load, eta = P_dc/P. It includes the losses of the
% boost inductors and of the converter.
%
% Equations of the unbalance analysis (notation and signs of Chapter 4,
% Li et al. 2010, de Faria and Mendes 2025). Currents are positive into the
% rectifier, x = 2/3 (x_a + a x_b + a^2 x_c), a = e^{j 2pi/3}:
%   e = E+ e^{jwt} + E- e^{-jwt},   i = I+ e^{jwt} + I- e^{-jwt}
%   E+ = mean(e e^{-jwt}),  E- = mean(e e^{+jwt})   (whole cycles)
%   u   = |E-|/|E+|  (voltage unbalance factor),  u_i = |I-|/|I+|
%   p_in  = 3/2 Re{e i*},  q_in  = 3/2 Im{e i*} = 3/2 (e_b i_a - e_a i_b)
%   v     = e - R i - L di/dt   (bridge voltage, switching-period average)
%   p_out = 3/2 Re{v i*},  q_out = 3/2 Im{v i*}
%   p_in = p_out + p_R + p_L,  p_L = 3/2 Re{L di/dt i*}
%   x(t) = X_0 + X_c2 cos 2wt + X_s2 sin 2wt + rest  (t from window start)
%     X_0 = mean(x), X_c2 = 2 mean(x cos 2wt), X_s2 = 2 mean(x sin 2wt)
%   Sequence model (check):  2/3 (p + jq) = E+I+* + E-I-*
%                                         + E+I-* e^{j2wt} + E-I+* e^{-j2wt}
%     V+ = E+ - (R + jwL) I+,   V- = E- - (R - jwL) I-
%     |p_L ripple| = 3 w L |I+||I-|
%     V_dc ripple  = |p_out ripple| / (V_dc |j2wC + 2/R_load|)
% q uses the cross-product definition of Chapter 4; Li et al. define q with
% the 90-degree delayed voltage, which differs in the sign of the E- part.

mdl = 'IOPC_MPC_Lab_AB';
load_system(mdl);

names = {'Vdc','Idc','Id','Iq','Va','Vb','Vc','Ia','Ib','Ic'};
f0 = 50;                 % grid frequency (Hz)
N  = 5;                  % number of cycles
t1 = 1;                  % end of window (s), equal to the stop time
t0 = t1 - N/f0;          % start of window (s)
tStartup = 0.2;          % start-up transient (s): no analysis window may start before it
effCyc = 10;             % efficiency curve only (SolM2PC_Eff): each point is the mean over the
                         % last effCyc grid cycles. A longer window averages out the slow
                         % energy exchange of the DC-link capacitor, which makes the
                         % one-cycle efficiency wander by a few tenths of a percent.
                         % 1 = one cycle, as the power factor. The mean efficiency
                         % (EFF, box) is always over the N analysis cycles.

% Harmonic analysis settings
% i_abc : fundamental f0 = 50 Hz, harmonics at h*50 Hz, FFT window N/f0
% V_dc  : fundamental is DC (0 Hz). The FFT window is Tdc = 0.5 s, so the
%         frequency resolution is 1/Tdc = 2 Hz and every component of the
%         ripple is read at its own frequency (not forced onto 50 Hz).
hTHD   = 50;             % i_abc: highest harmonic order in the THD (50*50 Hz)
hShow  = 19;             % i_abc: harmonic orders shown (1..hShow)
Tdc    = 0.5;            % V_dc : FFT window (s) -> resolution 1/Tdc Hz (must be < t1 minus start-up)
fTHDdc = hTHD*f0;        % V_dc : highest frequency in the THD (Hz), same band as i_abc
fShowDc = 1000;          % V_dc : frequency range shown (0..fShowDc Hz)
fBarDc  = 50;            % V_dc : width of one bar (Hz). Each bar at k*fBarDc is the
                         %        root-sum-square of all 1/Tdc Hz bins within +/- fBarDc/2
                         %        (the first bar also holds 1..fBarDc/2 Hz), so no
                         %        ripple is lost; the bar at 0 Hz is the DC value.
nMark  = 2;              % number of dominant components marked with arrows
specY  = [];             % y-limit of the spectra in %, [] = automatic
                         % (set e.g. 30 to match Figure 2.6 exactly)

% Unbalance analysis settings (model parameters, Table 2.2)
fsw  = 10e3;             % switching frequency (Hz): signals are averaged over 1/fsw
Lb   = 9.5e-3;           % boost inductance (H)
Rb   = 0.34;             % boost inductor resistance (Ohm)
Cdc  = 220e-6;           % DC-link capacitance (F)
Vnom = 110;              % healthy grid phase voltage amplitude (V peak)
vTol = 0.02;             % a phase further than 2 % from Vnom is the unbalanced one
uCyc = 20;               % grid cycles shown in the u(t) figure (needs Tdc > uCyc/f0)

% The V_dc FFT window must not contain the start-up transient (with a 1 s
% window and a 1 s run it would start at t = 0 and include the pre-charge)
if t0 < tStartup
    error('The %d-cycle window starts at %.3f s, inside the start-up (tStartup = %.3f s). Increase t1.', ...
        N, t0, tStartup);
end
if t0 - effCyc/f0 < tStartup
    effOld = effCyc;
    effCyc = max(1, floor((t0 - tStartup)*f0));
    warning('Efficiency window shortened from %d to %d cycles to exclude the start-up (t < %.3f s).', ...
        effOld, effCyc, tStartup);
end
if t1 - Tdc < tStartup
    TdcOld = Tdc;
    Tdc = max(N/f0, floor((t1 - tStartup)*f0)/f0);
    warning('V_dc FFT window shortened from %.3f s to %.3f s to exclude the start-up (t < %.3f s).', ...
        TdcOld, Tdc, tStartup);
end

out = sim(mdl, 'StopTime', num2str(t1), 'ReturnWorkspaceOutputs', 'on');

% Each name must be logged exactly once
logged = out.logsout.getElementNames;
count  = cellfun(@(n) sum(strcmp(logged, n)), names);
if any(count ~= 1)
    error('Check logging. Missing: [%s]  Duplicated: [%s]', ...
        strjoin(names(count == 0), ' '), strjoin(names(count > 1), ' '));
end

R = struct();  Raw = struct();
for k = 1:numel(names)
    n  = names{k};
    ts = out.logsout.get(n).Values;
    d  = squeeze(ts.Data);
    tw = min(t0, t1 - Tdc);              % long record: V_dc FFT and unbalance analysis
    if ts.Time(1) > tw + 1e-3
        error(['%s starts at %.4f s, after the window start (%.4f s). ' ...
            'Untick "Limit data points to last" for this signal.'], n, ts.Time(1), tw);
    end
    i  = ts.Time > t0 & ts.Time <= t1;
    R.(n).t = (ts.Time(i) - t0)*1e3;     % ms
    R.(n).y = double(d(i));
    i  = ts.Time >= t0 - (max(effCyc, 1) + 1)/f0 & ts.Time <= t1;   % + the trailing windows
    [Raw.(n).t, iu] = unique(ts.Time(i));        % s
    y = double(d(i));  Raw.(n).y = y(iu);
    i  = ts.Time >= t1 - Tdc - 1e-3 & ts.Time <= t1;   % long record (s)
    [Lg.(n).t, iu] = unique(ts.Time(i));
    y = double(d(i));  Lg.(n).y = y(iu);
    if strcmp(n, 'Vdc')                  % long record for the V_dc FFT
        i = ts.Time > t1 - Tdc & ts.Time <= t1;
        Rdc.t = ts.Time(i) - (t1 - Tdc); % s
        Rdc.y = double(d(i));
    end
end

%% Harmonic analysis
% i_abc: window of exactly N cycles of 50 Hz, harmonic h on bin N*h.
% THD = sqrt(sum_{h=2..hTHD} I_h^2) / I_1, with I_1 the 50 Hz component.
H = struct();
for p = 'abc'
    n = ['I' p];
    S = spectrumOf(R.(n).t*1e-3, R.(n).y, N/f0, hTHD*f0);
    hh = (1:min(hTHD, floor((numel(S.A) - 1)/N)))';
    H.(n).h   = hh;
    H.(n).f   = hh*f0;
    H.(n).amp = S.A(N*hh + 1);                       % peak amplitude per order
    H.(n).pct = 100*H.(n).amp/H.(n).amp(1);          % % of the 50 Hz fundamental
    H.(n).thd = 100*sqrt(sum(H.(n).amp(2:end).^2))/H.(n).amp(1);
    fprintf('THD i_%s = %.2f %%  (fundamental %g Hz, h = 2..%d)\n', ...
        p, H.(n).thd, f0, hh(end));
end

% V_dc: fundamental = DC (0 Hz). Every non-zero frequency up to fTHDdc is
% distortion. THD = RMS of the AC part / DC value = sqrt(sum (A_f/sqrt2)^2)/V_dc.
S = spectrumOf(Rdc.t, Rdc.y, Tdc, fTHDdc);
H.Vdc.f   = S.f;
H.Vdc.amp = S.A;                                     % A(1) = |V_dc|, others peak
H.Vdc.dc  = S.dc;
H.Vdc.pct = 100*S.A/abs(S.dc);                       % % of the DC value
H.Vdc.thd = 100*sqrt(sum((S.A(2:end)/sqrt(2)).^2))/abs(S.dc);
vdcPkPk = (max(R.Vdc.y) - min(R.Vdc.y)) / abs(S.dc) * 100;
fprintf(['THD V_dc = %.3f %%  (fundamental 0 Hz = %.2f V, %g Hz resolution, ' ...
    'up to %g Hz), ripple = %.2f %% pk-pk\n'], H.Vdc.thd, S.dc, 1/Tdc, S.f(end), vdcPkPk);

%% Power factor at steady state (same window of N grid cycles)
% True PF          = P / S = mean(sum v_k i_k) / sum(V_rms,k * I_rms,k)
%                    (includes the effect of current harmonics)
% Displacement PF  = cos(phi_1), phi_1 = angle between the 50 Hz components
%                    of v and i (phi_1 > 0: current lags the voltage)
% PF is negative when the average power flows the other way (inverter mode
% for the sign convention of the logged currents).
T  = N/f0;
M  = max(round(T/median(diff(unique(R.Ia.t*1e-3)))), 2000);
tu = T*(1:M)'/M;                             % common uniform grid (s)
e1 = exp(-1j*2*pi*f0*tu);
PF = struct('P',0, 'S',0, 'phi',zeros(1,3));
for k = 1:3
    p = 'abc';  p = p(k);
    v = resampleOn(R.(['V' p]), tu);
    i = resampleOn(R.(['I' p]), tu);
    PF.P = PF.P + mean(v.*i);
    PF.S = PF.S + sqrt(mean(v.^2))*sqrt(mean(i.^2));
    PF.phi(k) = angle(mean(v.*e1) / mean(i.*e1));
end
PF.pf  = PF.P / PF.S;
PF.phi1 = angle(mean(exp(1j*PF.phi)));       % average of the three phases (rad)
PF.dpf = cos(PF.phi1);
if PF.phi1 >= 0, PF.type = 'lagging'; else, PF.type = 'leading'; end
fprintf(['PF = %.15g (%s), cos(phi_1) = %.15g (%s), phi_1 = %.15g deg, ' ...
    'P = %.15g W, S = %.15g VA\n'], PF.pf, PF.type, PF.dpf, PF.type, ...
    rad2deg(PF.phi1), PF.P, PF.S);

% Efficiency over the same window: DC load power / grid active power
vdc = resampleOn(R.Vdc, tu);  idc = resampleOn(R.Idc, tu);
EFF.Pdc = mean(vdc.*idc);
EFF.P   = PF.P;
EFF.eta = 100*EFF.Pdc/EFF.P;
fprintf('Efficiency: eta = %.3f %%  (P_dc = %.2f W, P = %.2f W, losses = %.2f W)\n', ...
    EFF.eta, EFF.Pdc, EFF.P, EFF.P - EFF.Pdc);

% Sliding one-cycle efficiency and power factor (curves of SolM2PC_Eff, SolM2PC_PF)
E = powerCurves(Raw, t0, t1, t0, f0, effCyc);

%% Unbalanced-grid analysis (equations in the header)
selfCheck();                                 % decomposition vs sequence model
w   = 2*pi*f0;
Ng  = max(ceil(20*fsw/f0), ceil(1/(f0*median(diff(Lg.Ia.t)))));  % samples per cycle
dt  = 1/(f0*Ng);
ML  = round(Tdc*f0)*Ng;                      % long record: whole cycles
tL  = t1 - Tdc + (1:ML)'*dt;                 % uniform grid (s)
ns  = max(round(1/(fsw*dt)), 1);             % samples in one switching period
% Averaging over one switching period removes the PWM ripple, so di/dt is the
% slope of the averaged current and v is the averaged bridge voltage.
% shortcut: the centred mean is one-sided in the last T_sw/2 before t1,
% negligible for the 2w terms; log past t1 if the waveforms at the end matter.
av  = @(n) movmean(interp1(Lg.(n).t, Lg.(n).y, tL, 'linear', 'extrap'), ns);
a   = exp(2j*pi/3);
sv  = @(p) 2/3*(av([p 'a']) + a*av([p 'b']) + a^2*av([p 'c']));
eL  = sv('V');   iL = sv('I');
didt = gradient(iL, dt);
vL  = eL - Rb*iL - Lb*didt;                  % bridge (pole) voltage
vdc = av('Vdc');  idc = av('Idc');
pdcL = vdc.*idc + Cdc*vdc.*gradient(vdc, dt); % DC-side bridge power (I_dc = load current)

kw  = (ML - N*Ng + 1:ML)';                   % analysis window: the last N cycles
tau = tL(kw) - t0;                           % time from the window start (s)
Sin  = 1.5*eL(kw).*conj(iL(kw));
Sout = 1.5*vL(kw).*conj(iL(kw));
U = struct('N',N, 'f0',f0, 'tau',tau*1e3, 'e',eL(kw), 'i',iL(kw), 'v',vL(kw));
U.pin  = decompose(real(Sin),  tau, f0);
U.qin  = decompose(imag(Sin),  tau, f0);
U.pout = decompose(real(Sout), tau, f0);
U.qout = decompose(imag(Sout), tau, f0);
U.pdc  = decompose(pdcL(kw),   tau, f0);
U.pL   = decompose(real(1.5*Lb*didt(kw).*conj(iL(kw))), tau, f0);
U.pR   = decompose(1.5*Rb*abs(iL(kw)).^2, tau, f0);

% Sequence phasors and unbalance factors
ph   = @(x, s) mean(x(kw).*exp(-s*1j*w*tau));
U.Ep = ph(eL, 1);  U.En = ph(eL, -1);
U.Ip = ph(iL, 1);  U.In = ph(iL, -1);
U.Vp = U.Ep - (Rb + 1j*w*Lb)*U.Ip;
U.Vn = U.En - (Rb - 1j*w*Lb)*U.In;
U.u  = abs(U.En)/abs(U.Ep);
U.ui = abs(U.In)/abs(U.Ip);
% Fortescue components of the phase quantities, zero sequence included
% (the space vector above has none): X_k = 2 mean(x_k e^{-jwt}),
% [X0; X+; X-] = 1/3 [1 1 1; 1 a a^2; 1 a^2 a] [Xa; Xb; Xc]
for q = 'VI'
    X = arrayfun(@(p) 2*mean(resampleOn(R.([q p]), tu).*exp(-1j*w*tu)), 'abc');
    U.seq.(q) = [1 1 1; 1 a a^2; 1 a^2 a]*X(:)/3;
end
U.modelIn  = seqCoef(U.Ep, U.En, U.Ip, U.In);   % [P0 Pc2 Ps2 Q0 Qc2 Qs2]
U.modelOut = seqCoef(U.Vp, U.Vn, U.Ip, U.In);
U.modelPL  = 3*w*Lb*abs(U.Ip)*abs(U.In);

% DC-link ripple at 2w: measured, and predicted from the p_out ripple with the
% capacitor and the resistive load (C V0 dv/dt = p_out - V^2/R_load, small signal)
V0 = mean(vdc(kw));  Rload = V0/mean(idc(kw));
Zdc = V0*abs(2j*w*Cdc + 2/Rload);
U.V0 = V0;  U.Rload = Rload;
U.dV2w     = abs(2*mean(vdc(kw).*exp(-2j*w*tau)));
U.dV2wPout = U.pout.amp/Zdc;
U.dV2wModel = hypot(U.modelOut(2), U.modelOut(3))/Zdc;

% Phase currents: RMS, peak and imbalance (largest deviation from the mean RMS)
for p = 'abc'
    U.Irms.(p) = sqrt(mean(resampleOn(R.(['I' p]), tu).^2));
    U.Ipk.(p)  = max(abs(R.(['I' p]).y));
end
Ir = [U.Irms.a U.Irms.b U.Irms.c];
U.Iimb = max(abs(Ir - mean(Ir)))/mean(Ir);

% u(t), u_i(t): sequence phasors over a trailing one-cycle window
uCyc = min(uCyc, round(Tdc*f0) - 1);
mc = @(x) movmean(x, [Ng-1 0]);
ku = (ML - uCyc*Ng + 1:ML)';
sq = @(x) abs(mc(x.*exp(1j*w*tL)))./abs(mc(x.*exp(-1j*w*tL)));
uv = sq(eL);  ui = sq(iL);
U.ut = struct('t',(tL(ku) - (t1 - uCyc/f0))*1e3, 'uv',100*uv(ku), 'ui',100*ui(ku), ...
    'tDiv',uCyc/f0*1e3/10);

% Sequence amplitudes over the analysis window: trailing one-cycle phasor of
% each phase, X_k = 2 mean(x_k e^{-jwt}), then Fortescue at every sample
Fm = [1 1 1; 1 a a^2; 1 a^2 a]/3;              % [X0; X+; X-] = Fm [Xa; Xb; Xc]
for q = 'VI'
    x = [av([q 'a']), av([q 'b']), av([q 'c'])];
    F = 2*mc(x.*exp(-1j*w*tL))*Fm.';           % rows [X0 X+ X-]
    U.seqt.(q) = struct('abc',x(kw,:), 'amp',abs(F(kw,[2 3 1])));   % columns + - 0
end

fprintf(['Unbalance: u = %.2f %% (|E+| = %.2f V, |E-| = %.2f V), ' ...
    'u_i = %.2f %% (|I+| = %.3f A, |I-| = %.3f A)\n'], 100*U.u, abs(U.Ep), abs(U.En), ...
    100*U.ui, abs(U.Ip), abs(U.In));
fprintf('I_rms a/b/c = %.3f / %.3f / %.3f A, peak = %.3f / %.3f / %.3f A, imbalance = %.2f %%\n', ...
    Ir, U.Ipk.a, U.Ipk.b, U.Ipk.c, 100*U.Iimb);
fprintf('%-5s %10s %10s %10s %10s %10s | model: %9s %9s %9s %9s\n', '', 'X_0', 'X_c2', ...
    'X_s2', '|ripple|', 'rest(rms)', 'X_0', 'X_c2', 'X_s2', '|ripple|');
keys = {'pin','qin','pout','qout'};
mdlC = [U.modelIn(1:3); U.modelIn(4:6); U.modelOut(1:3); U.modelOut(4:6)];
for k = 1:4
    D = U.(keys{k});  m = mdlC(k,:);
    fprintf('%-5s %10.2f %10.2f %10.2f %10.2f %10.2f | %16.2f %9.2f %9.2f %9.2f\n', ...
        keys{k}, D.X0, D.Xc, D.Xs, D.amp, D.rest, m, hypot(m(2), m(3)));
end
fprintf('p_dc  %10.2f %10.2f %10.2f %10.2f %10.2f   (V_dc I_dc + C V_dc dV_dc/dt)\n', ...
    U.pdc.X0, U.pdc.Xc, U.pdc.Xs, U.pdc.amp, U.pdc.rest);
fprintf('|p_L ripple| = %.2f W (model 3wL|I+||I-| = %.2f W), p_R mean = %.2f W\n', ...
    U.pL.amp, U.modelPL, U.pR.X0);
fprintf('V_dc 2w ripple = %.3f V amplitude (from p_out: %.3f V, sequence model: %.3f V)\n', ...
    U.dV2w, U.dV2wPout, U.dV2wModel);
fprintf('Zero sequence: |V0| = %.3f V (%.2f %% of |V+|), |I0| = %.4f A\n', ...
    abs(U.seq.V(1)), 100*abs(U.seq.V(1))/abs(U.seq.V(2)), abs(U.seq.I(1)));

% Unbalanced phase(s), from the 50 Hz amplitude of each phase voltage
U.Vamp = arrayfun(@(p) 2*abs(mean(resampleOn(R.(['V' p]), tu).*exp(-1j*w*tu))), 'abc');
U.case = phaseTag(U.Vamp, Vnom, vTol);
pre = ['SolM2PC_' U.case '_'];               % prefix of every output file
fprintf('Phase voltage amplitudes a/b/c = %.2f / %.2f / %.2f V -> %s\n', U.Vamp, U.case);

save(outFile([pre 'Unbalance.mat']), 'R', 'Rdc', 'H', 'PF', 'EFF', 'E', 'U', 'f0', 'N', 't0', 't1', 'Tdc');

%% Figures in oscilloscope style (10 time divisions, 8 vertical divisions)
tDiv = N/f0*1e3/10;                          % ms per division

% Voltages: dark yellow-blue-red, bold. Currents: a separate palette
% (cyan, orange, green), thinner. Both solid; all shades are dark so they
% stay clear in print.
col.Va = [0.80 0.58 0.00];  col.Ia = [0.00 0.60 0.70];   % phase a: yellow / cyan
col.Vb = [0.00 0.22 0.60];  col.Ib = [0.93 0.40 0.00];   % phase b: blue / orange
col.Vc = [0.72 0.05 0.05];  col.Ic = [0.10 0.55 0.15];   % phase c: red / green
col.Vdc = [0.00 0.30 0.60];  col.Idc = [0.64 0.08 0.18];
col.Id  = [0.49 0.18 0.56];  col.Iq  = [0.20 0.62 0.20];

% 1) Three-phase voltages (left scale) and currents (right scale) on one
%    graph, sharing the same zero line.
[fig, ax] = scopeAxes(12.5, tDiv, true);
ax.Position = [0.11 0.33 0.80 0.58];         % room below for the PF box
drawVIabc(ax, R, col);
% Power factor box below the time axis label, so it never hides the
% waveforms. Shown with 4 decimals (full values: Command Window / PF struct).
% phi_1 = angle(v) - angle(i): phi_1 < 0 -> current leads -> leading.
% cos(phi_1) is truncated (not rounded) to 4 decimals, so a value just
% below 1 (e.g. 0.99998) is shown as 0.9999 and not as 1.0000.
dpf4 = fix(PF.dpf*1e4)/1e4;
text(ax, 0.5, -0.16, { ...
    sprintf('PF = %.4f (%s)', PF.pf, PF.type), ...
    sprintf('cos\\phi_1 = %.4f (%s),  \\phi_1 = %.4f\\circ', ...
        dpf4, PF.type, rad2deg(PF.phi1))}, 'Units','normalized', ...
    'HorizontalAlignment','center', 'VerticalAlignment','top', ...
    'BackgroundColor','w', 'Margin',6, 'EdgeColor',[0.2 0.2 0.2], 'LineWidth',1, ...
    'FontName','Times New Roman', 'FontSize',15);
exportFig(fig, [pre 'VIabc']);

% 2) DC-link voltage, DC current and dq currents
groups = {{'Vdc'}, {'Idc'}, {'Id','Iq'}};
tags   = {{'V_{dc}'}, {'I_{dc}'}, {'i_d','i_q'}};
ylab   = {'V_{dc} (V)', 'I_{dc} (A)', 'i_{dq} (A)'};
unit   = {'V', 'A', 'A'};
file   = {[pre 'Vdc'], [pre 'Idc'], [pre 'Idq']};
for k = 1:numel(groups)
    [fig, ax] = scopeAxes(6.5, tDiv, false);
    drawGroup(fig, ax, R, groups{k}, tags{k}, ylab{k}, unit{k}, col);
    exportFig(fig, file{k});
end

% 3) Harmonic spectrum of i_abc (style of Figure 2.6), fundamental = 50 Hz
[fig, ax] = spectrumAxes(6.5);
hs = 1:min(hShow, numel(H.Ia.h));
P  = [H.Ia.pct(hs), H.Ib.pct(hs), H.Ic.pct(hs)];
thd = [H.Ia.thd, H.Ib.thd, H.Ic.thd];           % shown as a small table
drawSpectrum(fig, ax, hs', P, [col.Ia; col.Ib; col.Ic], {'i_a','i_b','i_c'}, ...
    {'Magnitude', '(% of fundamental)'}, ...
    sprintf('Harmonic order (f_1 = %g Hz)', f0), 1:2:hs(end), thd, ...
    @(x, v) sprintf('%.2f(%s)', v, ordinal(x)), nMark, specY);
exportFig(fig, [pre 'Iabc_FFT']);

% 4) Spectrum of V_dc, fundamental = DC (0 Hz), shown as bars every fBarDc Hz
fb = (0:fBarDc:fShowDc)';                    % bar centres (Hz)
Pb = zeros(size(fb));
Pb(1) = H.Vdc.pct(1);                        % DC = 100 %
for j = 2:numel(fb)
    sel = H.Vdc.f >= fb(j) - fBarDc/2 & H.Vdc.f < fb(j) + fBarDc/2;
    if j == 2, sel = sel | (H.Vdc.f > 0 & H.Vdc.f < fb(j)); end
    Pb(j) = sqrt(sum(H.Vdc.pct(sel).^2));
end
H.Vdc.fBar = fb;  H.Vdc.pctBar = Pb;
save(outFile([pre 'Unbalance.mat']), 'H', '-append');
[fig, ax] = spectrumAxes(6.5);
txt = {sprintf('THD: %.3f%%', H.Vdc.thd), sprintf('V_{dc} (0 Hz): %.1f V', H.Vdc.dc)};
drawSpectrum(fig, ax, fb, Pb, col.Vdc, {}, ...
    {'Magnitude', '(% of V_{dc})'}, 'Frequency (Hz)', 0:2*fBarDc:fShowDc, txt, ...
    @(x, v) sprintf('%.2f(%g Hz)', v, x), nMark, specY);
exportFig(fig, [pre 'Vdc_FFT']);

% 5) Efficiency and 6) power factor, separate figures (one-cycle trailing window)
powerFigure(E, 'eta', [0 10*tDiv], tDiv, [pre 'Eff'], { ...
    sprintf('Mean over %d cycles:  \\eta = %.2f %%', N, EFF.eta), ...
    sprintf('P_{dc} = %.1f W,    P = %.1f W,    losses = %.1f W', EFF.Pdc, EFF.P, EFF.P - EFF.Pdc), ...
    sprintf('Curve: %d-cycle (%g ms) trailing window', effCyc, effCyc*1e3/f0)});
powerFigure(E, 'pf', [0 10*tDiv], tDiv, [pre 'PF'], { ...
    sprintf('Mean over %d cycles:  PF = %.4f (%s)', N, PF.pf, PF.type), ...
    sprintf('cos\\phi_1 = %.4f,    \\phi_1 = %.3f\\circ', dpf4, rad2deg(PF.phi1))});

% 7) Unbalanced grid: powers with their dc, cos and sin terms
% each power has its own colour set (powerSet), also used in the PQ figure
termsFigure(U, 'pin',  'p', 'in',  'W',   tDiv, [pre 'Pin'],  []);
termsFigure(U, 'qin',  'q', 'in',  'var', tDiv, [pre 'Qin'],  []);
termsFigure(U, 'pout', 'p', 'out', 'W',   tDiv, [pre 'Pout'], ...
    struct('y',U.pdc.y, 'name','V_{dc}I_{dc} + CV_{dc}dV_{dc}/dt'));
termsFigure(U, 'qout', 'q', 'out', 'var', tDiv, [pre 'Qout'], []);
pqFigure(U, tDiv, [pre 'PQ']);
unbalanceFigure(U, [pre 'Unbalance']);
alphaBetaFigure(U, [pre 'AlphaBeta']);
seqFigure(U, 'V', tDiv, [pre 'SeqV']);
seqFigure(U, 'I', tDiv, [pre 'SeqI']);
writeTable(U, H, outFile([pre 'Unbalance_Table.tex']));

%% Local functions
function tag = phaseTag(amp, Vnom, tol)
    % 'PhaseA', 'PhaseBC', ...: the phases whose amplitude is off Vnom
    ph = 'ABC';
    bad = abs(amp - Vnom) > tol*Vnom;
    if any(bad), tag = ['Phase' ph(bad)]; else, tag = 'Balanced'; end
end

function f = outFile(name)
    % All outputs go to one folder, apart from the Chapter 2 files
    d = 'SolM2PC_Unbalance';
    if ~isfolder(d), mkdir(d); end
    f = fullfile(d, name);
end

function exportFig(fig, base)
    % Vector export of one figure as PDF (pdfLaTeX) and EPS (latex/journals)
    exportgraphics(fig, outFile([base '.pdf']), 'ContentType','vector');
    exportgraphics(fig, outFile([base '.eps']), 'ContentType','vector');
end

function D = decompose(x, tau, f0)
    % dc, cos(2wt) and sin(2wt) terms of x over whole cycles (tau in s)
    D.y  = x;
    D.c2 = cos(4*pi*f0*tau);  D.s2 = sin(4*pi*f0*tau);
    D.X0 = mean(x);
    D.Xc = 2*mean(x.*D.c2);
    D.Xs = 2*mean(x.*D.s2);
    D.amp = hypot(D.Xc, D.Xs);
    D.rec = D.X0 + D.Xc*D.c2 + D.Xs*D.s2;
    D.rest = sqrt(mean((x - D.rec).^2));     % RMS of all other ripple (4w, 6w, PWM)
end

function C = seqCoef(Ep, En, Ip, In)
    % [P0 Pc2 Ps2 Q0 Qc2 Qs2] of 3/2 (E+e^{jwt}+E-e^{-jwt})(I+e^{jwt}+I-e^{-jwt})*
    S0 = 1.5*(Ep*conj(Ip) + En*conj(In));
    A  = Ep*conj(In);  B = En*conj(Ip);
    C  = [real(S0), 1.5*(real(A) + real(B)), 1.5*(imag(B) - imag(A)), ...
          imag(S0), 1.5*(imag(A) + imag(B)), 1.5*(real(A) - real(B))];
end

function selfCheck()
    assert(strcmp(phaseTag([70 110 110], 110, 0.02), 'PhaseA'))
    assert(strcmp(phaseTag([110 90 130], 110, 0.02), 'PhaseBC'))
    assert(strcmp(phaseTag([110 109 111], 110, 0.02), 'Balanced'))
    % The time-domain split of a synthetic unbalanced p, q must equal the
    % sequence-model coefficients, and the phasor extraction must return E+-
    f0 = 50;  w = 2*pi*f0;  tau = (1:5*400)'/(f0*400);
    z = [100+20j; -15+8j; 6-2j; -1.5+0.7j];  % E+, E-, I+, I-
    e = z(1)*exp(1j*w*tau) + z(2)*exp(-1j*w*tau);
    i = z(3)*exp(1j*w*tau) + z(4)*exp(-1j*w*tau);
    S = 1.5*e.*conj(i);
    P = decompose(real(S), tau, f0);  Q = decompose(imag(S), tau, f0);
    C = seqCoef(z(1), z(2), z(3), z(4));
    assert(norm([P.X0 P.Xc P.Xs Q.X0 Q.Xc Q.Xs] - C) < 1e-9*norm(C), 'power split');
    assert(abs(mean(e.*exp(-1j*w*tau)) - z(1)) < 1e-9 && ...
           abs(mean(e.*exp(1j*w*tau)) - z(2)) < 1e-9, 'sequence phasors');
    % Fortescue: a sag of phase a to h gives u = (1-h)/(2+h) (Chapter 4)
    h = 0.4;  a = exp(2j*pi/3);  t = tau;
    x = [h*cos(w*t), cos(w*t - 2*pi/3), cos(w*t + 2*pi/3)];
    s = 2/3*(x(:,1) + a*x(:,2) + a^2*x(:,3));
    assert(abs(abs(mean(s.*exp(1j*w*t)))/abs(mean(s.*exp(-1j*w*t))) - (1-h)/(2+h)) < 1e-9, ...
        'unbalance factor');
end

function C = palette()
    % Print colours of the new figures, taken from the palette of the
    % Chapter 2 figures (dark shades that stay clear in print)
    C.blue   = [0.00 0.22 0.60];  C.red    = [0.72 0.05 0.05];
    C.green  = [0.10 0.55 0.15];  C.purple = [0.49 0.18 0.56];
    C.yellow = [0.80 0.58 0.00];  C.cyan   = [0.00 0.60 0.70];
    C.orange = [0.93 0.40 0.00];  C.black  = [0 0 0];
end

function styleAxes(axs, fs, unit)
    % Large fonts for thesis print: ticks fs(1), axis labels fs(2)
    for ax = axs
        ax.FontSize = fs(1);
        ax.YLabel.FontSize = fs(2);  ax.XLabel.FontSize = fs(2);
        divLabel(ax, ax.YTick(2) - ax.YTick(1), unit, 'left', fs(1) - 2);
    end
end

function S = powerSet(key)
    % Colour set of one power: total (top and rest panels), dc term, 2w
    % ripple sum, cos term, sin term, DC-side check. All dark for print, all
    % different within a figure; the 2w sum is black in P_in, Q_in and P_out.
    % Middle panel (one graph): a very dark sum under a cool and a warm hue
    % of clearly different lightness, so the three stay apart in print.
    switch key
        case 'pin'    % top: blue total, burnt-orange dc; middle: black, blue / orange
            S = struct('total',[0.00 0.30 0.75], 'dc',[0.85 0.33 0.00], 'sum',[0 0 0], ...
                'cos',[0.00 0.45 0.90], 'sin',[1.00 0.50 0.00]);
        case 'qin'    % top: red total, teal-blue dc; middle: black, green / magenta
            S = struct('total',[0.80 0.05 0.10], 'dc',[0.00 0.40 0.65], 'sum',[0 0 0], ...
                'cos',[0.00 0.60 0.25], 'sin',[0.80 0.00 0.60]);
        case 'pout'   % top: green total, black dc, orange check; middle: black, violet / gold
            S = struct('total',[0.05 0.50 0.10], 'dc',[0 0 0], 'sum',[0 0 0], ...
                'cos',[0.45 0.15 0.80], 'sin',[0.85 0.60 0.00], ...
                'chk',[0.95 0.50 0.00]);
        case 'qout'
            S = struct('total',[0.50 0.10 0.60], 'dc',[0.00 0.35 0.30], 'sum',[0.00 0.30 0.10], ...
                'cos',[0.80 0.05 0.05], 'sin',[0.00 0.60 0.80]);          % red / cyan
    end
end

function termsFigure(U, key, sym, side, unit, tDiv, file, extra)
    % Top: instantaneous power and its dc term (and an optional check
    % trace). Middle: the cos and sin terms and their sum.
    % Bottom: the rest, x - (dc + 2w terms).
    D   = U.(key);  t = U.tau;
    sig = @(y) struct('t',t, 'y',y);
    nm  = @(s) sprintf('%s_{%s,%s}', upper(sym), side, s);
    lbl = sprintf('%s_{%s}', sym, side);
    fs  = [14 15 13 15];                     % ticks, axis labels, legend, box
    fig = figure('Units','centimeters', 'Position',[2 2 16 24], 'Color','w');
    xl  = [0 10*tDiv];
    posA = [0.15 0.69 0.76 0.21];  posM = [0.15 0.45 0.76 0.16];
    posB = [0.15 0.22 0.76 0.16];

    axA = scopeAxAt(fig, posA, xl, tDiv, false);
    Y = D.y;  if ~isempty(extra), Y = [Y; extra.y]; end
    fitScale(axA, Y, max(10, 0.05*abs(D.X0)), [], sprintf('%s (%s)', lbl, unit));
    S = powerSet(key);
    plotTrace(axA, sig(D.y), S.total, '-', lbl, 1.2);
    if ~isempty(extra)
        plotTrace(axA, sig(extra.y), S.chk, '-', extra.name, 1.0);
    end
    plotTrace(axA, sig(D.X0 + 0*t), S.dc, '-', [nm('0') ' (dc term)'], 2.2);

    axM = scopeAxAt(fig, posB, xl, tDiv, true);     % rest: bottom panel
    fitScale(axM, D.y - D.rec, 1, [], sprintf('Rest (%s)', unit));
    plotTrace(axM, sig(D.y - D.rec), S.total, '-', [lbl ' - (dc + 2\omega terms)'], 1.2);

    axB = scopeAxAt(fig, posM, xl, tDiv, false);    % 2w terms: middle panel
    cT = D.Xc*D.c2;  sT = D.Xs*D.s2;
    fitScale(axB, [cT; sT; cT + sT], 1, [], sprintf('2\\omega terms (%s)', unit));
    plotTrace(axB, sig(cT + sT), S.sum, '-', ['2\omega ripple of ' lbl], 2.6);
    plotTrace(axB, sig(cT), S.cos, '-', [nm('c2') ' cos2\omegat'], 1.8);
    plotTrace(axB, sig(sT), S.sin, '-', [nm('s2') ' sin2\omegat'], 1.8);

    styleAxes([axA axB axM], fs, unit);
    legendAbove(axA, 2, posA, fs(3));
    legendAbove(axB, 3, posM, fs(3));
    legendAbove(axM, 1, posB, fs(3));
    arrowLabels(fig, [axA axB axM], fs(3));
    pct = 100*D.amp/max(abs(U.pin.X0), eps);
    boxBelow(fig, axM, { ...
        sprintf('%s = %.1f %s,   %s = %.1f %s,   %s = %.1f %s', nm('0'), D.X0, unit, ...
            nm('c2'), D.Xc, unit, nm('s2'), D.Xs, unit), ...
        sprintf('2\\omega amplitude = %.1f %s  (%.2f %% of P_{in,0})', D.amp, unit, pct), ...
        sprintf('Other ripple (4\\omega, 6\\omega, PWM) = %.1f %s rms', D.rest, unit)}, fs(4));
    exportFig(fig, file);
end

function pqFigure(U, tDiv, file)
    % Grid-side and bridge-side active (top) and reactive (bottom) power
    t   = U.tau;  sig = @(y) struct('t',t, 'y',y);
    fs  = [14 15 13 15];
    fig = figure('Units','centimeters', 'Position',[2 2 16 23], 'Color','w');
    xl  = [0 10*tDiv];
    posA = [0.15 0.63 0.76 0.26];  posB = [0.15 0.34 0.76 0.20];
    axA = scopeAxAt(fig, posA, xl, tDiv, false);
    fitScale(axA, [U.pin.y; U.pout.y; U.pdc.y], 10, [], 'p (W)');
    po = powerSet('pout');
    plotTrace(axA, sig(U.pdc.y),  po.chk, '-', 'V_{dc}I_{dc} + CV_{dc}dV_{dc}/dt', 1.0);
    plotTrace(axA, sig(U.pout.y), po.total, '-', 'p_{out}', 1.3);
    plotTrace(axA, sig(U.pin.y),  getfield(powerSet('pin'), 'total'), '-', 'p_{in}', 1.3);
    axB = scopeAxAt(fig, posB, xl, tDiv, true);
    fitScale(axB, [U.qin.y; U.qout.y], 10, [], 'q (var)');
    plotTrace(axB, sig(U.qin.y),  getfield(powerSet('qin'),  'total'), '-', 'q_{in}', 1.5);
    plotTrace(axB, sig(U.qout.y), getfield(powerSet('qout'), 'total'), '-', 'q_{out}', 1.5);
    styleAxes(axA, fs, 'W');
    styleAxes(axB, fs, 'var');
    legendAbove(axA, 3, posA, fs(3));
    legendAbove(axB, 2, posB, fs(3));
    arrowLabels(fig, [axA axB], fs(3));
    boxBelow(fig, axB, { ...
        sprintf('P_{in,0} = %.1f W,   P_{out,0} = %.1f W', U.pin.X0, U.pout.X0), ...
        sprintf('2\\omega amplitude:  p_{in} %.1f W,   p_{out} %.1f W', U.pin.amp, U.pout.amp), ...
        sprintf('Q_{in,0} = %.1f var,   Q_{out,0} = %.1f var', U.qin.X0, U.qout.X0), ...
        sprintf('2\\omega amplitude:  q_{in} %.1f var,   q_{out} %.1f var', U.qin.amp, U.qout.amp)}, fs(4));
    exportFig(fig, file);
end

function unbalanceFigure(U, file)
    % Voltage and current unbalance factors, one-cycle trailing window
    C   = palette();
    T   = U.ut;
    fs  = [14 15 13 15];
    fig = figure('Units','centimeters', 'Position',[2 2 16 15], 'Color','w');
    pos = [0.15 0.47 0.76 0.38];
    ax  = scopeAxAt(fig, pos, [0 10*T.tDiv], T.tDiv, true);
    zeroScale(ax, [T.uv; T.ui; 1], 'Unbalance factor (%)');
    plotTrace(ax, struct('t',T.t, 'y',T.uv), C.blue, '-',  'u = |V^-| / |V^+|', 2.0);
    plotTrace(ax, struct('t',T.t, 'y',T.ui), C.red,  '-',  'u_i = |I^-| / |I^+|', 2.0);
    styleAxes(ax, fs, '%');
    legendAbove(ax, 2, pos, fs(3));
    arrowLabels(fig, ax, fs(3));
    boxBelow(fig, ax, { ...
        sprintf('Mean over %d cycles:  u = %.2f %%,   u_i = %.2f %%', U.N, 100*U.u, 100*U.ui), ...
        sprintf('|V^+| = %.2f V,   |V^-| = %.2f V', abs(U.Ep), abs(U.En)), ...
        sprintf('|I^+| = %.3f A,   |I^-| = %.3f A', abs(U.Ip), abs(U.In)), ...
        'Curve: one-cycle (20 ms) trailing window'}, fs(4));
    exportFig(fig, file);
end

function alphaBetaFigure(U, file)
    % alpha-beta loci of e and i over the N cycles, with x+ and x- at t = 0
    C   = palette();
    fs  = [14 15 13 15];
    fig = figure('Units','centimeters', 'Position',[2 2 17 11.5], 'Color','w');
    S = {U.e, U.Ep, U.En, 'v', 'V', C.blue; ...
         U.i, U.Ip, U.In, 'i', 'A', C.purple};
    for k = 1:2
        [x, P, Nv, s, unit, c] = S{k,:};
        ax = axes(fig, 'Units','normalized', 'Position',[0.11 + 0.5*(k-1) 0.36 0.36 0.50]);
        hold(ax, 'on');
        step = max(1, floor(numel(x)/10000));
        plot(ax, real(x(1:step:end)), imag(x(1:step:end)), '-', 'Color',c, 'LineWidth',1.8, ...
            'DisplayName','locus');
        quiver(ax, 0, 0, real(P), imag(P), 0, 'Color',C.orange, 'LineWidth',2.2, ...
            'MaxHeadSize',0.3, 'DisplayName',sprintf('%s^+', s));
        quiver(ax, real(P), imag(P), real(Nv), imag(Nv), 0, 'Color',C.green, ...
            'LineWidth',2.2, 'MaxHeadSize',0.8, 'DisplayName',sprintf('%s^-', s));
        r = niceDiv(1.1*max(abs(x)));
        axis(ax, 'equal');
        set(ax, 'XLim',[-r r], 'YLim',[-r r], 'XTick',[-r 0 r], 'YTick',[-r 0 r], ...
            'Box','on', 'XGrid','on', 'YGrid','on', ...
            'GridColor',[0.15 0.15 0.15], 'GridAlpha',0.25, 'LineWidth',0.6, ...
            'FontName','Times New Roman', 'FontSize',fs(1), 'Layer','top');
        xlabel(ax, sprintf('%s_\\alpha (%s)', s, unit), 'FontSize',fs(2));
        ylabel(ax, sprintf('%s_\\beta (%s)', s, unit), 'FontSize',fs(2));
        lg = legend(ax, 'Location','northoutside', 'NumColumns',3, 'Box','off', ...
            'FontSize',fs(3));
        lg.ItemTokenSize = [15 18];          % short line samples (set after creation)
        text(ax, 0.5, -0.42, sprintf('semi-axes %.2f / %.2f %s', abs(P) + abs(Nv), ...
            abs(abs(P) - abs(Nv)), unit), 'Units','normalized', 'HorizontalAlignment','center', ...
            'VerticalAlignment','top', 'BackgroundColor','w', 'Margin',6, ...
            'EdgeColor',[0.2 0.2 0.2], 'LineWidth',1, 'FontName','Times New Roman', ...
            'FontSize',fs(4));
    end
    exportFig(fig, file);
end

function seqFigure(U, q, tDiv, file)
    % Phase quantities (top) and the amplitudes of their positive-, negative-
    % and zero-sequence components (bottom), one-cycle trailing window
    P   = palette();
    T   = U.seqt.(q);  t = U.tau;  F = U.seq.(q);   % F = [X0; X+; X-] over the window
    if q == 'V'
        s = 'v';  unit = 'V';  col = [P.yellow; P.blue; P.red];       % as v_abc
    else
        s = 'i';  unit = 'A';  col = [P.cyan; P.orange; P.green];     % as i_abc
    end
    S   = upper(s);  ph = 'abc';
    fs  = [14 15 13 15];                     % ticks, axis labels, legend, box
    fig = figure('Units','centimeters', 'Position',[2 2 16 20], 'Color','w');
    xl  = [0 10*tDiv];
    posA = [0.15 0.62 0.76 0.28];  posB = [0.15 0.30 0.76 0.22];
    sig = @(y) struct('t',t, 'y',y);

    axA = scopeAxAt(fig, posA, xl, tDiv, false);
    setScale(axA, 0, niceDiv(max(abs(T.abc(:)))/3.5), sprintf('%s_{abc} (%s)', s, unit));
    for p = 1:3
        plotTrace(axA, sig(T.abc(:,p)), col(p,:), '-', sprintf('%s_%s', s, ph(p)), 1.8);
    end

    axB = scopeAxAt(fig, posB, xl, tDiv, true);
    zeroScale(axB, T.amp(:), sprintf('Amplitude (%s)', unit));
    tags = {'+','-','0'};  cs = [P.blue; P.red; P.green];
    for k = 1:3
        plotTrace(axB, sig(T.amp(:,k)), cs(k,:), '-', sprintf('|%s^%s|', S, tags{k}), 2.2);
    end

    styleAxes([axA axB], fs, unit);
    legendAbove(axA, 3, posA, fs(3));
    legendAbove(axB, 3, posB, fs(3));
    arrowLabels(fig, [axA axB], fs(3));
    boxBelow(fig, axB, { ...
        sprintf('|%s^+| = %.2f %s,   |%s^-| = %.2f %s,   |%s^0| = %.2f %s', ...
            S, abs(F(2)), unit, S, abs(F(3)), unit, S, abs(F(1)), unit), ...
        sprintf('|%s^-| / |%s^+| = %.2f %%,   |%s^0| / |%s^+| = %.2f %%', S, S, ...
            100*abs(F(3))/abs(F(2)), S, S, 100*abs(F(1))/abs(F(2))), ...
        'Amplitudes: one-cycle (20 ms) trailing window'}, fs(4));
    exportFig(fig, file);
end

function arrowLabels(fig, axs, fsz)
    % Arrow with its name to every named trace (style of the V_dc, I_dc and
    % i_dq figures). For each trace a grid of label and target positions is
    % searched; the chosen label covers the fewest trace points, never
    % another label or the scale box, stays inside the axes, and its arrow
    % points where the trace stands apart from the others without crossing
    % them. Labels have a white background, so the grid does not run through.
    drawnow;
    for ax = axs
        L = flipud(findobj(ax, 'Type','line', '-not', 'DisplayName',''));
        n = numel(L);
        if n == 0, continue, end
        xl = ax.XLim;  yl = ax.YLim;  P = ax.Position;
        ug = linspace(0, 1, 2000);           % common grid, axes-normalised units
        V  = nan(n, numel(ug));
        for j = 1:n
            [x, iu] = unique((L(j).XData - xl(1))/diff(xl));
            V(j,:) = interp1(x, (L(j).YData(iu) - yl(1))/diff(yl), ug, 'linear', NaN);
        end
        V(V < -1e-9 | V > 1 + 1e-9) = NaN;   % keep traces lying on the border
        gi = @(u) min(max(round(u*(numel(ug) - 1)) + 1, 1), numel(ug));
        boxes = [0 0.22 0 0.13];              % scale box "[x/div]", lower left
        uPrev = [];
        for j = 1:n
            h = text(ax, 0.5, 0.5, L(j).DisplayName, 'Units','normalized', ...
                'FontName','Times New Roman', 'FontSize',fsz, 'Color',L(j).Color, ...
                'HorizontalAlignment','center', 'VerticalAlignment','middle', ...
                'BackgroundColor','w', 'Margin',1);
            e  = h.Extent;
            hw = e(3)/2 + 0.008;  hh = e(4)/2 + 0.008;   % half size with padding
            best = inf;  sel = [];
            for ut = linspace(0.06, 0.94, 23)            % arrow target on the trace
                vt = V(j, gi(ut));
                if isnan(vt), continue, end
                oth = V([1:j-1 j+1:n], gi(ut));
                sep = min([abs(oth(~isnan(oth)) - vt); 1]);
                cT  = 300*(sep < 0.04) + 2/max(sep, 0.01) + 60*any(abs(uPrev - ut) < 0.1);
                for uc = ut + [-0.24 -0.16 -0.09 0 0.09 0.16 0.24]   % label centre
                    if uc - hw < 0.01 || uc + hw > 0.99, continue, end
                    in = ug >= uc - hw & ug <= uc + hw;
                    for vc = 0.06:0.04:0.94
                        b = [uc - hw, uc + hw, vc - hh, vc + hh];
                        if b(3) < 0.01 || b(4) > 0.99, continue, end
                        if ut >= b(1) && ut <= b(2) && vt >= b(3) && vt <= b(4), continue, end
                        ovl = 1e4*any(boxes(:,1) < b(2) & boxes(:,2) > b(1) & ...
                                      boxes(:,3) < b(4) & boxes(:,4) > b(3));
                        cov = sum(sum(V(:,in) >= b(3) & V(:,in) <= b(4)));
                        [s0, len] = edgePoint(b, [ut vt]);
                        f  = linspace(0, 0.85, 15);           % arrow body, not its head
                        pu = s0(1) + f*(ut - s0(1));  pv = s0(2) + f*(vt - s0(2));
                        cross = sum(sum(abs(V(:, gi(pu)) - pv) < 0.015));
                        c = cT + ovl + 5*cov + 4*cross + 15*len + 100*(len < 0.06);
                        if c < best, best = c;  sel = {b, s0, ut, vt}; end
                    end
                end
            end
            if isempty(sel)                      % label wider than the axes
                warning('arrowLabels: no room for the label "%s".', L(j).DisplayName);
                delete(h);  continue
            end
            [b, s0, ut, vt] = sel{:};
            h.Position = [mean(b(1:2)), mean(b(3:4)), 0];
            boxes(end+1, :) = b + [-0.01 0.01 -0.01 0.01]; %#ok<AGROW>
            uPrev(end+1) = ut; %#ok<AGROW>
            fx = @(u) P(1) + u*P(3);  fy = @(v) P(2) + v*P(4);
            annotation(fig, 'arrow', fx([s0(1) ut]), fy([s0(2) vt]), 'Color',L(j).Color, ...
                'LineWidth',1.0, 'HeadStyle','vback2', 'HeadLength',7, 'HeadWidth',7);
        end
    end
end

function [s0, len] = edgePoint(b, t)
    % Point where the line from the centre of box b to t leaves the box
    c = [mean(b(1:2)), mean(b(3:4))];  d = t - c;
    s = min([(b(2) - b(1))/2/max(abs(d(1)), eps), (b(4) - b(3))/2/max(abs(d(2)), eps), 1]);
    s0 = c + s*d;
    len = norm(t - s0);
end

function zeroScale(ax, Y, label)
    % 8 divisions for a quantity >= 0, from -2 to 6 divisions, so a trace at
    % zero lies inside the axes (not on the border); negative values unlabelled
    d = niceDiv(max([Y(:); eps])/5.5);
    setScale(ax, 2*d, d, label);
    lb = ax.YTickLabel;  lb(ax.YTick < 0) = {''};  ax.YTickLabel = lb;
end

function boxBelow(fig, ax, txt, fsz)
    % values box below the time-axis label (style of the PF box)
    drawnow;
    hCm = ax.Position(4)*fig.Position(4);
    text(ax, 0.5, -1.5/hCm, txt, 'Units','normalized', ...
        'HorizontalAlignment','center', 'VerticalAlignment','top', ...
        'BackgroundColor','w', 'Margin',6, 'EdgeColor',[0.2 0.2 0.2], 'LineWidth',1, ...
        'FontName','Times New Roman', 'FontSize',fsz);
end

function writeTable(U, H, file)
    % LaTeX table (booktabs) of the unbalance results; sequence-model values in brackets
    fid = fopen(file, 'w');
    cl = onCleanup(@() fclose(fid));
    row = @(a, b) fprintf(fid, '%s & %s \\\\\n', a, b);
    f = @(x) sprintf('%.2f', x);
    fprintf(fid, '%% Generated by %s.m\n', mfilename);
    fprintf(fid, '%s\n', '\begin{tabular}{l r}', '\toprule', ...
        'Quantity & Simulation \\', '\midrule');
    row('Voltage unbalance factor $u$ (\%)', f(100*U.u));
    row('Current unbalance factor $u_i$ (\%)', f(100*U.ui));
    row('$|\sv{V}^{+}|$, $|\sv{V}^{-}|$ (V)', [f(abs(U.Ep)) ', ' f(abs(U.En))]);
    row('$|\sv{I}^{+}|$, $|\sv{I}^{-}|$ (A)', [f(abs(U.Ip)) ', ' f(abs(U.In))]);
    row('$|\sv{V}^{0}|$, $|\sv{I}^{0}|$ (V, A)', [f(abs(U.seq.V(1))) ', ' f(abs(U.seq.I(1)))]);
    row('$I_{a,b,c}$ rms (A)', sprintf('%.2f, %.2f, %.2f', U.Irms.a, U.Irms.b, U.Irms.c));
    row('Current imbalance (\%)', f(100*U.Iimb));
    row('THD $i_{a,b,c}$ (\%)', sprintf('%.2f, %.2f, %.2f', H.Ia.thd, H.Ib.thd, H.Ic.thd));
    fprintf(fid, '%s\n', '\midrule');
    row('$|\tilde{p}_{L}|$ (W)', [f(U.pL.amp) ' (' f(U.modelPL) ')']);
    row('$V_{dc}$ $2\omega$ ripple amplitude (V)', [f(U.dV2w) ' (' f(U.dV2wModel) ')']);
    fprintf(fid, '%s\n', '\bottomrule', '\end{tabular}');
end

function S = spectrumOf(t, y, T, fMax)
    % One-sided amplitude spectrum of a record of length T (s), bins every
    % 1/T Hz from 0 to fMax. A(1) = |mean|, A(k>1) = peak amplitude at f(k).
    % The record is resampled on a uniform grid first (logged data may be
    % variable-step).
    [t, iu] = unique(t(:));
    y = y(iu);
    M  = max(round(T/median(diff(t))), 4*ceil(fMax*T));
    tu = T*(1:M)'/M;
    yu = interp1(t, y, tu, 'linear', 'extrap');
    X  = fft(yu)/M;
    K  = min(round(fMax*T), floor(M/2) - 1);
    S.f  = (0:K)'/T;
    S.dc = real(X(1));
    S.A  = [abs(X(1)); 2*abs(X(2:K+1))];
end

function y = resampleOn(s, tu)
    % Signal s (time in ms) interpolated on the uniform grid tu (s)
    [t, iu] = unique(s.t*1e-3);
    y = interp1(t, s.y(iu), tu, 'linear', 'extrap');
end

function drawVIabc(ax, R, col)
    vDiv = niceDiv(peakOf(R, {'Va','Vb','Vc'}) / 3.5);
    iDiv = niceDiv(peakOf(R, {'Ia','Ib','Ic'}) / 3.5);
    yyaxis(ax, 'left');
    setScale(ax, 0, vDiv, 'v_{abc} (V)');
    for p = 'abc'
        plotTrace(ax, R.(['V' p]), col.(['V' p]), '-', ['v_' p], 2.2);
    end
    divLabel(ax, vDiv, 'V', 'left');
    yyaxis(ax, 'right');
    setScale(ax, 0, iDiv, 'i_{abc} (A)');
    for p = 'abc'
        plotTrace(ax, R.(['I' p]), col.(['I' p]), '-', ['i_' p], 1.0);
    end
    divLabel(ax, iDiv, 'A', 'right');
    legend(ax, 'Location','northoutside', 'NumColumns',6, 'Box','off', 'FontSize',10);
end

function drawGroup(fig, ax, R, g, tags, ylab, unit, col)
    lo = min(cellfun(@(n) min(R.(n).y), g));
    hi = max(cellfun(@(n) max(R.(n).y), g));
    d  = niceDiv(max(hi - lo, 0.15*max(abs([lo hi]))) / 5);
    c0 = round((hi + lo)/2 / d) * d;             % centre of the screen
    setScale(ax, c0, d, ylab);
    for j = 1:numel(g)
        plotTrace(ax, R.(g{j}), col.(g{j}), '-', tags{j}, 1.3);
    end
    divLabel(ax, d, unit, 'left');
    arrowLabels(fig, ax, 12);                    % arrow labels, as in the reference
end

function [fig, ax] = spectrumAxes(height)
    fig = figure('Units','centimeters', 'Position',[2 2 16 height], 'Color','w');
    ax  = axes(fig, 'Units','normalized', 'Position',[0.11 0.19 0.80 0.75]);
end

function drawSpectrum(fig, ax, x, P, colours, names, ylab, xlab, xt, txt, fmt, nMark, yTop)
    % Bar spectrum in the style of Figure 2.6. P is numel(x) x nSeries (in %).
    % The first bin is the fundamental (100 %): it is clipped so the small
    % components stay readable, as in the thesis figure.
    hold(ax, 'on');
    x  = x(:);
    dx = x(2) - x(1);
    nS = size(P,2);
    w  = min(0.6, 0.8/nS)*dx;                    % width of one bar
    dense = numel(x) > 60;                       % many bins: draw bars as lines
    b  = gobjects(nS, 1);
    for j = 1:nS                                 % side-by-side bars per bin
        if dense
            b(j) = bar(ax, x, P(:,j), 1, 'FaceColor',colours(j,:), ...
                'EdgeColor',colours(j,:), 'LineWidth',1.8);
        else
            b(j) = bar(ax, x + (j - (nS+1)/2)*w, P(:,j), w/dx, ...
                'FaceColor',colours(j,:), 'EdgeColor','none');
        end
        if j <= numel(names), b(j).DisplayName = names{j}; end
    end
    harm = max(P, [], 2);                        % largest series in each bin
    harm(1) = 0;                                 % fundamental is not a harmonic
    if isempty(yTop)
        yTop = niceDiv(max(2.5*max(harm), 0.05));
    end
    set(ax, 'XLim',[x(1) - 0.7*dx*~dense - 0.01*(x(end)-x(1))*dense, ...
                    x(end) + 0.7*dx*~dense + 0.01*(x(end)-x(1))*dense], ...
        'XTick',xt, 'YLim',[0 yTop], ...
        'Box','on', 'YGrid','on', 'GridColor',[0.15 0.15 0.15], 'GridAlpha',0.25, ...
        'LineWidth',0.6, 'TickLength',[0.008 0.008], ...
        'FontName','Times New Roman', 'FontSize',10, 'Layer','top');
    xlabel(ax, xlab, 'FontSize',11);
    ylabel(ax, ylab, 'FontSize',11);
    if nS > 1                                    % legend right of the fundamental
        lg = legend(b, 'NumColumns',nS, 'Box','off', 'FontSize',10, 'Location','north');
        drawnow;                                 % legend size is known only after drawing
        lg.Location = 'none';
        pos = ax.Position;
        lg.Position(1:2) = [pos(1) + 0.12*pos(3), pos(2) + pos(4) - lg.Position(4) - 0.01];
    end
    if isnumeric(txt)                            % THD values -> small table
        thdTable(fig, ax, txt, names, colours);
    else
        text(ax, 0.985, 0.94, txt, 'Units','normalized', 'HorizontalAlignment','right', ...
            'VerticalAlignment','top', 'BackgroundColor','w', 'Margin',2, ...
            'FontName','Times New Roman', 'FontSize',12);
    end

    % Red arrows with "value(order or frequency)" on the dominant peaks
    % (local maxima only, so the neighbouring bins of one peak are skipped)
    pk = harm > 0 & harm >= [0; harm(1:end-1)] & harm >= [harm(2:end); 0];
    k  = find(pk);
    [~, o] = sort(harm(k), 'descend');
    for hk = k(o(1:min(nMark, numel(o))))'
        lbl = fmt(x(hk), harm(hk));
        yt  = min(harm(hk), yTop);
        ly  = min(yt + 0.35*yTop, 0.80*yTop);
        xr  = (x(hk) - ax.XLim(1))/diff(ax.XLim);    % right part: under the box/table
        if xr > 0.55, ly = min(ly, max(0.50*yTop, yt)); end
        if ly - yt < 0.12*yTop, ly = yt; end     % no room above: label only
        arrowDown(fig, ax, x(hk), ly, yt, lbl);
    end
end

function thdTable(fig, ax, thd, names, colours)
    % THD of every phase as a small two-row table in the upper-right corner
    % of the spectrum axes (an inset axes, so it has real cell lines)
    pos = ax.Position;
    n = numel(thd);
    w = (0.17 + 0.075*n)*pos(3);  h = 0.30*pos(4);
    ia = axes(fig, 'Units','normalized', 'Position', ...
        [pos(1) + pos(3) - w - 0.012*pos(3), pos(2) + pos(4) - h - 0.035*pos(4), w, h], ...
        'XLim',[0 1], 'YLim',[0 1], 'XTick',[], 'YTick',[], 'Box','on', 'Color','w', ...
        'LineWidth',0.8, 'XColor',[0.2 0.2 0.2], 'YColor',[0.2 0.2 0.2]);
    ia.Toolbar.Visible = 'off';
    hold(ia, 'on');
    x0 = 0.17/(0.17 + 0.075*n);                % width of the first column
    xc = x0 + ((1:n) - 0.5)*(1 - x0)/n;        % centres of the phase columns
    plot(ia, [0 1], [0.5 0.5], '-', 'Color',[0.2 0.2 0.2], 'LineWidth',0.6);
    plot(ia, [x0 x0], [0 1], '-', 'Color',[0.2 0.2 0.2], 'LineWidth',0.6);
    t = @(x, y, s, varargin) text(ia, x, y, s, 'HorizontalAlignment','center', ...
        'VerticalAlignment','middle', 'FontName','Times New Roman', 'FontSize',11, varargin{:});
    t(x0/2, 0.75, 'Phase');
    t(x0/2, 0.25, 'THD (%)');
    for k = 1:n
        t(xc(k), 0.75, names{k}, 'Color',colours(k,:), 'FontWeight','bold');
        t(xc(k), 0.25, sprintf('%.2f', thd(k)));
    end
end

function arrowDown(fig, ax, x, yLabel, yTip, lbl)
    xl = ax.XLim;  yl = ax.YLim;  pos = ax.Position;
    fx = @(x) pos(1) + (x - xl(1))/diff(xl)*pos(3);
    fy = @(y) pos(2) + (y - yl(1))/diff(yl)*pos(4);
    if yLabel > yTip
        annotation(fig, 'textarrow', fx([x x]), fy([yLabel yTip]), 'String',lbl, ...
            'Color','k', 'TextColor',[0.85 0 0], 'FontWeight','bold', ...
            'LineWidth',0.8, 'HeadStyle','vback2', 'HeadLength',6, 'HeadWidth',6, ...
            'VerticalAlignment','bottom', 'FontName','Times New Roman', 'FontSize',9);
    else
        text(ax, x, yTip, lbl, 'Color',[0.85 0 0], 'FontWeight','bold', ...
            'HorizontalAlignment','center', 'VerticalAlignment','bottom', ...
            'FontName','Times New Roman', 'FontSize',9);
    end
end

function s = ordinal(n)
    if any(mod(n,100) == 11:13), s = sprintf('%dth', n); return, end
    sfx = {'st','nd','rd'};
    r = mod(n,10);
    if r >= 1 && r <= 3, s = sprintf('%d%s', n, sfx{r}); else, s = sprintf('%dth', n); end
end

function p = peakOf(R, names)
    p = max(cellfun(@(n) max(abs(R.(n).y)), names));
end

function d = niceDiv(x)
    % Round up to a 1-2-5 oscilloscope step
    if x <= 0, d = 1; return, end
    e = 10^floor(log10(x));
    steps = [1 2 5 10];
    d = steps(find(steps >= x/e*(1 - 1e-9), 1)) * e;
end

function [fig, ax] = scopeAxes(height, tDiv, twoScales)
    fig = figure('Units','centimeters', 'Position',[2 2 16 height], 'Color','w');
    ax = axes(fig, 'Units','normalized', 'Position',[0.11 0.17 0.80 0.75]);
    if twoScales, yyaxis(ax, 'left'); end
    hold(ax, 'on');
    set(ax, 'XLim',[0 10*tDiv], 'XTick',0:tDiv:10*tDiv, 'XTickLabel',[], ...
        'Box','on', 'XGrid','on', 'YGrid','on', 'GridColor',[0.15 0.15 0.15], ...
        'GridAlpha',0.25, 'LineWidth',0.6, 'TickLength',[0.008 0.008], ...
        'FontName','Times New Roman', 'FontSize',10, 'Layer','top');
    xlabel(ax, sprintf('Time (%g ms/div)', tDiv), 'FontSize',11);
end

function setScale(ax, c0, d, label)
    % 8 vertical divisions around c0, value printed every second division
    t  = c0 + (-4:4)*d;
    lb = arrayfun(@(v) sprintf('%g', round(v, 10)), t, 'UniformOutput', false);
    lb(2:2:end) = {''};
    set(ax, 'YLim',t([1 end]), 'YTick',t, 'YTickLabel',lb, 'YColor',[0 0 0]);
    ylabel(ax, label, 'FontSize',11);
end

function plotTrace(ax, s, colour, style, name, width)
    step = max(1, floor(numel(s.y)/10000));  % thin only long records (lighter PDF)
    k = 1:step:numel(s.y);
    plot(ax, s.t(k), s.y(k), style, 'Color',colour, 'LineWidth',width, 'DisplayName',name);
end

function divLabel(ax, d, unit, side, fsz)
    if nargin < 5, fsz = 9; end
    if strcmp(side, 'left'), x = 0.012; ha = 'left'; else, x = 0.988; ha = 'right'; end
    if isempty(unit), s = sprintf('[%g/div]', d); else, s = sprintf('[%g %s/div]', d, unit); end
    text(ax, x, 0.035, s, 'Units','normalized', ...
        'HorizontalAlignment',ha, 'VerticalAlignment','bottom', ...
        'BackgroundColor','w', 'Margin',1, 'EdgeColor',[0.6 0.6 0.6], ...
        'FontName','Times New Roman', 'FontSize',fsz);
end

function E = powerCurves(Raw, ta, tb, tref, f0, effCyc)
    % Efficiency and power factor on [ta, tb] (s). The power factor is
    % computed over the last grid cycle, the efficiency over the last effCyc
    % cycles (trailing windows). Time E.t in ms from tref.
    if nargin < 6, effCyc = 1; end
    Tg = 1/f0;  Ng = 2000;
    nE = max(round(effCyc), 1)*Ng;              % samples in the efficiency window
    tu = (ta - max(effCyc, 1)*Tg : Tg/Ng : tb)';
    gi = @(n) interp1(Raw.(n).t, Raw.(n).y, tu, 'linear', 'extrap');
    mm = @(x) movmean(x, [Ng-1 0]);
    e1 = exp(-1j*2*pi*f0*tu);
    P = 0;  S = 0;  z = 0;  pin = 0;
    for p = 'abc'
        v = gi(['V' p]);  i = gi(['I' p]);
        pin = pin + v.*i;                       % instantaneous grid power
        P = P + mm(v.*i);
        S = S + sqrt(mm(v.^2).*mm(i.^2));
        z = z + exp(1j*angle(mm(v.*e1)./mm(i.*e1)));   % phi_1 of each phase
    end
    pdc = gi('Vdc').*gi('Idc');
    Pdc = mm(pdc);
    mE  = @(x) movmean(x, [nE-1 0]);            % efficiency window
    PE  = mE(pin);  PdcE = mE(pdc);
    k = tu >= ta - 1e-12;                       % full trailing windows available
    E.t   = (tu(k) - tref)*1e3;
    E.P   = P(k);  E.S = S(k);  E.Pdc = Pdc(k);
    E.pf  = P(k)./S(k);
    E.dpf = cos(angle(z(k)));
    E.eta = 100*PdcE(k)./PE(k);
    E.effCyc = effCyc;
end

function powerFigure(E, what, xl, tDiv, file, txt)
    % Efficiency (what = 'eta') or power factor (what = 'pf') as its own
    % figure: legend above, values box below, larger fonts
    fs  = [12 13 12 13];                       % ticks, axis labels, legend, box
    fig = figure('Units','centimeters', 'Position',[2 2 16 11.5], 'Color','w');
    pos = [0.14 0.36 0.77 0.46];          % room left for the y-label
    ax  = scopeAxAt(fig, pos, xl, tDiv, true);
    ax.FontSize = fs(1);  ax.XLabel.FontSize = fs(2);
    show = E.t >= xl(1) & E.t <= xl(2);
    sig  = @(y) struct('t',E.t(show), 'y',y(show));
    if strcmp(what, 'eta')
        fitScale(ax, E.eta(show), 1, [], '\eta (%)');
        plotTrace(ax, sig(E.eta), [0.00 0.30 0.60], '-', '\eta = P_{dc} / P', 1.5);
        divLabel(ax, ax.YTick(2) - ax.YTick(1), '%', 'left');
    else
        fitScale(ax, [E.pf(show); E.dpf(show)], 1e-3, 1, 'PF');
        plotTrace(ax, sig(E.pf),  [0.49 0.18 0.56], '-',  'PF = P / S', 1.5);
        plotTrace(ax, sig(E.dpf), [0.20 0.62 0.20], '--', 'cos\phi_1', 1.5);
        divLabel(ax, ax.YTick(2) - ax.YTick(1), '', 'left');
    end
    ax.YLabel.FontSize = fs(2);
    legendAbove(ax, 2, pos, fs(3));

    % values box below the time-axis label (style of the PF box)
    drawnow;
    hCm = ax.Position(4)*fig.Position(4);
    text(ax, 0.5, -1.25/hCm, txt, 'Units','normalized', ...
        'HorizontalAlignment','center', 'VerticalAlignment','top', ...
        'BackgroundColor','w', 'Margin',4, 'EdgeColor',[0.2 0.2 0.2], 'LineWidth',1, ...
        'FontName','Times New Roman', 'FontSize',fs(4));
    exportFig(fig, file);
end

function ax = scopeAxAt(fig, pos, xl, tDiv, xLabel)
    % Oscilloscope-style axes at pos, 10 time divisions
    ax = axes(fig, 'Units','normalized', 'Position',pos);
    hold(ax, 'on');
    set(ax, 'XLim',xl, 'XTick',xl(1) + (0:10)*tDiv, 'XTickLabel',[], ...
        'Box','on', 'XGrid','on', 'YGrid','on', 'GridColor',[0.15 0.15 0.15], ...
        'GridAlpha',0.25, 'LineWidth',0.6, 'TickLength',[0.008 0.008], ...
        'FontName','Times New Roman', 'FontSize',10, 'Layer','top');
    if xLabel, xlabel(ax, sprintf('Time (%g ms/div)', tDiv), 'FontSize',11); end
end

function legendAbove(ax, nCol, pos, fs)
    % Legend just above axes that keep the position pos
    if nargin < 4, fs = 10; end
    lg = legend(ax, 'Location','northoutside', 'NumColumns',nCol, 'Box','off', ...
        'FontSize',fs, 'AutoUpdate','off', 'Orientation','horizontal');
    drawnow;
    lg.Location = 'none';
    ax.Position = pos;
    lg.Position(1:2) = [pos(1) + (pos(3) - lg.Position(3))/2, pos(2) + pos(4) + 0.003];
end

function fitScale(ax, Y, minSpan, yMax, label)
    % 8 divisions of a 1-2-5 step that hold all of Y (at least minSpan
    % tall, so a flat steady-state trace is not magnified). yMax: upper
    % limit kept when the data stay below it (1 for the power factor).
    y = Y(isfinite(Y));
    lo = min(y);  hi = max(y);
    d = niceDiv(max(hi - lo, minSpan)/6);
    while true
        c0 = round((hi + lo)/2/d)*d;
        if ~isempty(yMax) && hi <= yMax && c0 + 4*d > yMax, c0 = yMax - 4*d; end
        if c0 - 4*d <= lo + 1e-12 && c0 + 4*d >= hi - 1e-12, break, end
        d = niceDiv(d*1.0001);
    end
    setScale(ax, c0, d, label);
end
