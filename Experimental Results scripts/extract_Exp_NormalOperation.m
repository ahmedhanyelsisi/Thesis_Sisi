% Experimental steady state of the AFE in normal operation, for any controller
% (PI, M2PC, IOPC-M2PC): the same analysis and figures as
% extract_PI_NormalOperation.m, built from the lab records instead of a
% simulation model. Dialogs ask for the data folder, the prefix of the output
% files (tag, e.g. Exp_PI, Exp_M2PC) and the output folder; every record is
% found automatically and all figures go to the output folder. The data folder
% is one test (the one holding ALL0001.CSV) or a controller folder such as
% Results\PI, where NormalOperation and ParameterUncertainty* are all done.
% Expected layout of a test folder (names as in PI\NormalOperation):
%   Vdc, Idc   ALL0001.CSV                GW Instek, CH1 = Vdc, CH2 = Idc (time column given)
%   Id, Iq     IDIQ\matlab.mat            Simulink "out", signals(1) = i_d, signals(2) = i_q,
%                                         packets of samples TsDQ apart
%   v_abc      Rigol\RigolDS0.csv         Rigol, CH1..CH3, t0 and tInc in the header line
%   i_abc      UNIT\UNIT001\UNIT001.csv   UNI-T, Ch 1/2/4 = ia/ib/ic (rate, start, unit read
%              or UNIT\Wave\UNIT001.zip   from the header); a .zip is unpacked to a temporary folder
%
% Parameter-variation tests (as the SolM2PC simulation scripts): a test folder
% whose name ends in <n>down gets the prefix <tag>_PV1 (L -50 %), one ending in
% <n>up gets <tag>_PV2 (L +50 %), e.g. PI\ParameterUncertainty50down ->
% Exp_PI_PV1_VIabc.pdf. The suffix is added to the prefix automatically.
%
% Synchronisation of v_abc and i_abc: the two scopes have no common time
% base (each triggered on its own phase-a rising edge), so i_abc is shifted
% in time until the angle between the positive-sequence fundamentals of
% i_abc and v_abc equals phi1Set. phi1Set = 0 is the unity-power-factor target
% of the controllers (i_q* = 0, Q* = 0); change it for a controller that
% targets another angle. The angle atan2(i_q, i_d) logged by the controller
% is printed for comparison only: in the PI record its i_q holds a sensor
% offset (i_q = -0.4 A at standstill) and with it the efficiency would exceed 100 %.
%
% Cleaning (all filters zero-phase, filtfilt, so no time shift is added):
%   v_abc, i_abc  block-averaged to fsAC, sensor offset removed (mean over whole
%                 cycles), 4th-order Butterworth at fcAC
%   V_dc, I_dc    4th-order Butterworth at fcDC, then (curves, P_dc only) a centred
%                 moving mean over dcAvgCyc grid cycles: removes the 50 Hz ripple
%                 and all its harmonics. The V_dc spectrum keeps the ripple.
%   i_d, i_q      2nd-order Butterworth at fcDQ (as IdIqFinal.m)
% Disturbances (short bursts and notches, e.g. in the PV2 current record):
%   v_abc, i_abc  steady state is periodic, so every sample of the common span
%                 (window and trailing data) is compared with the median of the
%                 same point in the +-3 neighbouring grid cycles. Where a phase
%                 differs by more than repThr x peak, that stretch (+-1 ms) is
%                 replaced by the median cycle. Every repair is printed and its
%                 length saved (SYNC.repairedMs). repThr = Inf turns it off.
%                 The repaired records are used for the waveforms and the
%                 PF/efficiency curves only. THD, PF and efficiency (boxes,
%                 command window, H/PF/EFF in the .mat) come from the measured,
%                 unrepaired records (saved as R0); when anything was repaired
%                 the PF and efficiency boxes say so.
%   i_d, i_q      no repair: the window is the steadiest N cycles (smallest
%                 peak-to-peak of i_d plus i_q) in the last dqSearch s of the record.
% A v_abc or i_abc record of only N cycles is used up to its ends (as in
% extract_Exp_UnbalanceOperation.m), without leaving out the filter edges.
% The V_dc/I_dc and i_d/i_q records are separate captures of the same steady
% state: their last samples (minus edge) are placed at the end of the window.

tag = 'Exp_PI';          % default prefix of the output files (asked again at run time)
f0 = 50;                 % grid frequency (Hz)
N  = 5;                  % number of cycles in the analysis window
effCyc = 10;             % efficiency curve: P_dc trailing window (cycles, from the DC record)
acCyc  = 5;              % PF and P curves: centred window (grid cycles), shifted to stay inside
                         % the v/i record near its ends (at most 6 cycles in a 140 ms record)
phi1Set = 0;             % displacement angle imposed by the synchronisation (deg, > 0 lagging)
vdcGain = 10;            % CH1 probe is 10:1 but the scope ratio was left at 1x (PI screen: 32.2 V
                         % for 322 V); set 1 if the scope ratio was set to 10x
Rload = 140;             % load resistance for P_dc = V_dc^2/R (Ohm), the same for every controller. The zero of
                         % the DC current clamp drifts between captures (I_dc 2.16 A instead of 2.10 A at the
                         % same V_dc), which gave efficiencies above 100 %
Vset  = 300;             % V_dc set point (V). The scope reads V_dc about 7 % high (321-323 V), so for P_dc its
                         % mean is scaled to Vset; the V_dc figures and values stay as measured
fsAC = 250e3;            % v_abc, i_abc analysis rate after block averaging (Hz)
fcAC = 1000;             % v_abc, i_abc low-pass (Hz): above it only probe noise and 8-bit steps
fcDC = 1000;             % V_dc, I_dc low-pass (Hz), keeps the 100/300 Hz ripple
dcAvgCyc = 1;            % V_dc, I_dc curves: centred moving mean (grid cycles), 0 = off
fcDQ = 200;              % i_d, i_q low-pass (Hz)
TsDQ = 100e-6;           % i_d, i_q sample time (s)
edge = 5e-3;             % filter edge left out at each record end (s)
repThr = 0.07;           % v_abc, i_abc repair threshold, fraction of the peak (Inf = off)
dqSearch = 10;           % i_d, i_q: window searched in the last dqSearch s of the record

hTHD   = 50;             % i_abc: highest harmonic order in the THD
hShow  = 19;             % i_abc: harmonic orders shown
fTHDdc = hTHD*f0;        % V_dc : highest frequency in the THD (Hz)
fShowDc = 1000;          % V_dc : frequency range shown (Hz)
fBarDc  = 50;            % V_dc : width of one bar (Hz)
nMark  = 2;              % dominant components marked with arrows
specY  = [];             % y-limit of the spectra in %, [] = automatic

here = fileparts(fileparts(mfilename('fullpath')));
root = uigetdir(fullfile(here, 'Results'), ...
    'Select the data folder (one test, or a controller folder such as Results\PI)');
if isequal(root, 0), error('No folder selected.'); end
if isfile(fullfile(root, 'ALL0001.CSV'))
    cases = {root};
else
    d = dir(fullfile(root, '*', 'ALL0001.CSV'));
    d = d(~cellfun(@isempty, regexp({d.folder}, '[\\/](NormalOperation|ParameterUncertainty\d+(down|up))$', 'once')));
    cases = {d.folder};
end
if isempty(cases), error('No normal-operation test (ALL0001.CSV) in %s.', root); end
outName = inputdlg(['Prefix of the output files (e.g. Exp_PI, Exp_M2PC, Exp_IOPC); ' ...
    '_PV1 (L -50 %) and _PV2 (L +50 %) are added automatically'], 'Output', 1, {tag});
if isempty(outName) || isempty(strtrim(outName{1})), error('No output prefix given.'); end
outName = strtrim(outName{1});
outDir = uigetdir(root, 'Select the output folder');
if isequal(outDir, 0), outDir = root; end
cd(outDir);              % figures and .mat are written here
effSet = effCyc;  acSet = acCyc;         % shortened per test when a record is short

failed = {};
for ci = 1:numel(cases)
caseDir = cases{ci};
try                      % a bad record must not stop the other tests
effCyc = effSet;  acCyc = acSet;
tag = outName;
pv = regexp(caseDir, '\d+(down|up)$', 'tokens', 'once');   % parameter-variation test
if ~isempty(pv), tag = [tag '_PV' char('1' + strcmp(pv{1}, 'up'))]; end
fDC = fullfile(caseDir, 'ALL0001.CSV');
fDQ = findRec(caseDir, {'IDIQFinalfinal/matlab.mat', 'matlab.mat'});   % chosen log of M2PC_Modified first
fV  = findRec(caseDir, {'RigolDS0.csv'});
fI  = findRec(caseDir, {'UNIT001.csv', 'UNIT001.zip'});
fprintf('\n######## %s -> %s_*\nFiles used:\n', caseDir, tag);
fprintf('  %s\n', fDC, fDQ, fV, fI);

%% Read the records
% v_abc (Rigol): header "CH1V,CH2V,CH3V,t0 =..., tInc = ...,"
fid = fopen(fV);  h = fgetl(fid);  fclose(fid);
tok = regexp(h, 't0\s*=\s*([^,]+),\s*tInc\s*=\s*([^,]+)', 'tokens', 'once');
V  = readmatrix(fV, 'NumHeaderLines', 1);  V = V(:, 1:3);
dt = str2double(tok{2});
tv = str2double(tok{1}) + (0:size(V,1)-1)'*dt;
[tv, V] = blockMean(tv, V, round(1/(dt*fsAC)));

% i_abc (UNI-T): "key:value" header lines, then three columns
tmp = '';  csv = fI;
if endsWith(lower(fI), '.zip')
    tmp = tempname;  csv = unzip(fI, tmp);
    csv = csv{find(endsWith(lower(csv), '.csv'), 1)};
end
fid = fopen(csv);  h = '';  nh = 0;
while true
    L = fgetl(fid);
    if ~contains(L, ':'), break, end
    h = [h L newline];  nh = nh + 1;   %#ok<AGROW>
end
frewind(fid);
C = textscan(fid, '%f%f%f%*[^\n]', 'Delimiter', ',', 'HeaderLines', nh);  fclose(fid);
I = [C{:}];  clear C
if ~isempty(tmp), rmdir(tmp, 's'); end
if contains(h, 'Data Unit:mA'), I = I*1e-3; end
tok = regexp(h, 'Sampling Rate:([\d.]+)\s*([kMG]?)Sa/s', 'tokens', 'once');
pw  = [find('kMG' == tok{2}) 0];
fsI = str2double(tok{1})*1e3^pw(1);
tI0 = str2double(regexp(h, 'Time Start:([-\d.]+)ps', 'tokens', 'once'))*1e-12;
[ti, I] = blockMean(tI0 + (0:size(I,1)-1)'/fsI, I, round(fsI/fsAC));

% V_dc, I_dc (GW Instek): 26 header lines, rows "t,Vdc,t,Idc,"
X  = readmatrix(fDC, 'NumHeaderLines', 26);
X  = X(all(isfinite(X(:, [1 2 4])), 2), :);   % incomplete rows
% the samples are stored with the vertical position of the channel added
pos = str2double(regexp(fileread(fDC), 'Vertical Position,([^,]+),Vertical Position,([^,]+),', 'tokens', 'once'));
tdc = X(:,1);  Vdc = vdcGain*(X(:,2) - pos(1));  Idc = X(:,4) - pos(2);

% i_d, i_q: first variable of "out" that holds a "signals" struct
o = load(fDQ).out;
for n = o.who'
    s = o.get(n{1});
    if isstruct(s) && isfield(s, 'signals'), break, end
end
Id = double(reshape(s.signals(1).values.', [], 1));
Iq = double(reshape(s.signals(2).values.', [], 1));
tq = (0:numel(Id)-1)'*TsDQ;

%% Clean
V = filtZero(tv, V, fcAC, 4, f0);
I = filtZero(ti, I, fcAC, 4, f0);
VdcF = filtZero(tdc, Vdc, fcDC, 4, []);  Idc = filtZero(tdc, Idc, fcDC, 4, []);   % VdcF: spectrum
nAvg = max(1, round(dcAvgCyc/f0/median(diff(tdc))));
Vdc = movmean(VdcF, nAvg);  Idc = movmean(Idc, nAvg);
edgeDC = edge + dcAvgCyc/(2*f0);         % movmean ends use a shorter window
Id  = filtZero(tq, Id, fcDQ, 2, []);    Iq  = filtZero(tq, Iq, fcDQ, 2, []);

%% Synchronise i_abc to v_abc (positive-sequence fundamentals)
thV = angle(seqPhasor(tv, V, f0));
thI = angle(seqPhasor(ti, I, f0));
dth = mod(thI - thV + deg2rad(phi1Set) + pi, 2*pi) - pi;
tShift = dth/(2*pi*f0);
ti = ti + tShift;
fprintf('i_abc shifted by %.3f ms (%.2f deg) to impose phi_1 = %g deg\n', ...
    tShift*1e3, rad2deg(dth), phi1Set);

tc0 = max(tv(1), ti(1)) + edge;          % common span of v_abc and i_abc
t1  = min(tv(end), ti(end)) - edge;
t0  = t1 - N/f0;
if t0 < tc0                              % short record (100 ms = 5 cycles): no filter edge left out
    hv = median(diff(tv))/2;  hi = median(diff(ti))/2;       % samples are block centres
    tc0 = max(tv(1) - hv, ti(1) - hi);
    t1  = min(tv(end) + hv, ti(end) + hi);
    t0  = t1 - N/f0;
    fprintf('Short v_abc / i_abc record: window up to the record ends, no filter edge left out\n');
end
if t0 < tc0 - 1e-6
    error('v_abc and i_abc overlap for %.1f ms only, %d cycles need %.1f ms.', ...
        (t1 - tc0)*1e3, N, N/f0*1e3);
end
acCyc = max(1, min(acCyc, floor((t1 - tc0)*f0 + 1e-9)));   % what the v/i record holds
effOld = effCyc;
effCyc = min(effCyc, floor((tdc(end) - tdc(1) - 2*edgeDC - N/f0)*f0 + 1e-9) - 1);
if effCyc < effOld
    warning('P_dc window shortened from %d to %d cycles (length of the DC record).', effOld, effCyc);
end
Tdc = floor((tdc(end) - tdc(1) - 2*edge)*f0)/f0;   % V_dc FFT window: whole cycles of the record
i = tdc > tdc(end) - edge - Tdc & tdc <= tdc(end) - edge;
Rdc.t = tdc(i) - (tdc(end) - edge - Tdc);          % long record for the V_dc FFT (with ripple)
Rdc.y = VdcF(i);
tdc = tdc - (tdc(end) - edgeDC) + t1;    % separate captures: last sample (minus edge) at t1
W  = round(N/f0/TsDQ);                   % i_dq: steadiest N cycles near the end
pp = @(x) movmax(x, [W-1 0]) - movmin(x, [W-1 0]);
cand = find(tq >= max(tq(end) - dqSearch, tq(W)) & tq <= tq(end) - edge);
rg = pp(Id) + pp(Iq);                    % peak-to-peak of the N cycles ending here
[~, j] = min(rg(cand));
fprintf('i_dq window ends %.2f s before the end of its record (steadiest %d cycles)\n', ...
    tq(end) - tq(cand(j)), N);
tq  = tq - tq(cand(j)) + t1;

V0 = V;  I0 = I;                         % measured records: the reported values
[V, nV] = repairCycles(tv, V, tc0, t1, f0, repThr, 'v_abc', t0);
[I, nI] = repairCycles(ti, I, tc0, t1, f0, repThr, 'i_abc', t0);

dq = tq > t1 - 1;                         % last second, for comparison only
fprintf('Controller dq angle atan2(i_q, i_d) = %.2f deg (not used, see header)\n', ...
    atan2d(mean(Iq(dq)), mean(Id(dq))));

names = {'Vdc','Idc','Id','Iq','Va','Vb','Vc','Ia','Ib','Ic'};
rec = struct('Vdc',{{tdc, Vdc}}, 'Idc',{{tdc, Idc}}, 'Id',{{tq, Id}}, 'Iq',{{tq, Iq}}, ...
    'Va',{{tv, V(:,1)}}, 'Vb',{{tv, V(:,2)}}, 'Vc',{{tv, V(:,3)}}, ...
    'Ia',{{ti, I(:,1)}}, 'Ib',{{ti, I(:,2)}}, 'Ic',{{ti, I(:,3)}});
R = struct();  Raw = struct();
for k = 1:numel(names)
    n = names{k};  t = rec.(n){1};  y = rec.(n){2};
    i = t > t0 & t <= t1;
    R.(n).t = (t(i) - t0)*1e3;           % ms
    R.(n).y = y(i);
    tr = tc0;                            % + the trailing windows
    if any(strcmp(n, {'Vdc','Idc'})), tr = t0 - (effCyc + 1)/f0; end
    i = t >= tr & t <= t1;
    Raw.(n).t = t(i);  Raw.(n).y = y(i);
end
R0 = R;                                  % same window, unrepaired v_abc, i_abc
for k = 1:3
    p = 'abc';  p = p(k);
    R0.(['V' p]).y = V0(tv > t0 & tv <= t1, k);
    R0.(['I' p]).y = I0(ti > t0 & ti <= t1, k);
end
SYNC = struct('tShift',tShift, 'phi1Set',phi1Set, 'vdcGain',vdcGain, ...
    'fcAC',fcAC, 'fcDC',fcDC, 'dcAvgCyc',dcAvgCyc, 'fcDQ',fcDQ, 'repairedMs',[nV*median(diff(tv)) nI*median(diff(ti))]*1e3, 'files',{{fDQ, fDC, fV, fI}});

%% Harmonic analysis
Rplot = R;  R = R0;                      % THD, PF, efficiency: measured records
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
k = Rdc.t > Tdc - N/f0;                   % last N cycles, before the moving mean
vdcPkPk = (max(Rdc.y(k)) - min(Rdc.y(k))) / abs(S.dc) * 100;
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
EFF = struct('P',PF.P, 'PdcMeas',mean(vdc.*idc));
EFF.etaMeas = 100*EFF.PdcMeas/EFF.P;     % with the measured I_dc, for reference
kV = Vset/mean(vdc);  Rm = Vset/mean(idc);  EFF.kV = kV;
fprintf(['Load: %g V / I_dc = %.1f Ohm, V_dc scaled by %.4f for P_dc, efficiency with the unscaled ' ...
    'V_dc and the measured I_dc = %.3f %%\n'], Vset, Rm, kV, EFF.etaMeas);
if abs(Rm/Rload - 1) < 0.05
    EFF.Pdc = kV^2*mean(vdc.^2)/Rload;
    Raw.Idc = struct('t',Raw.Vdc.t, 'y',kV^2*Raw.Vdc.y/Rload);   % for the efficiency curve only
else
    warning('Another load than Rload = %.1f Ohm is connected: P_dc from the measured I_dc.', Rload);
    EFF.Pdc = kV*EFF.PdcMeas;  Raw.Idc.y = kV*Raw.Idc.y;
end
EFF.eta = 100*EFF.Pdc/EFF.P;
fprintf('Efficiency: eta = %.3f %%  (P_dc = %.2f W, P = %.2f W, losses = %.2f W)\n', ...
    EFF.eta, EFF.Pdc, EFF.P, EFF.P - EFF.Pdc);

% Sliding one-cycle efficiency and power factor (curves of PI_Eff, PI_PF)
R = Rplot;                               % waveforms and curves: repaired records
E = powerCurves(Raw, t0, t1, t0, f0, effCyc, acCyc);

save([tag '_SteadyState.mat'], 'R', 'R0', 'Rdc', 'H', 'PF', 'EFF', 'E', 'SYNC', 'f0', 'N', 't0', 't1', 'Tdc');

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
exportFig(fig, [tag '_VIabc']);

% 2) DC-link voltage, DC current and dq currents
groups = {{'Vdc'}, {'Idc'}, {'Id','Iq'}};
tags   = {{'V_{dc}'}, {'I_{dc}'}, {'i_d','i_q'}};
ylab   = {'V_{dc} (V)', 'I_{dc} (A)', 'i_{dq} (A)'};
unit   = {'V', 'A', 'A'};
file   = {[tag '_Vdc'], [tag '_Idc'], [tag '_Idq']};
for k = 1:numel(groups)
    [fig, ax] = scopeAxes(6.5, tDiv, false);
    drawGroup(fig, ax, R, groups{k}, tags{k}, ylab{k}, unit{k}, col, tDiv);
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
exportFig(fig, [tag '_Iabc_FFT']);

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
save([tag '_SteadyState.mat'], 'H', '-append');
[fig, ax] = spectrumAxes(6.5);
txt = {sprintf('THD: %.3f%%', H.Vdc.thd), sprintf('V_{dc} (0 Hz): %.1f V', H.Vdc.dc)};
drawSpectrum(fig, ax, fb, Pb, col.Vdc, {}, ...
    {'Magnitude', '(% of V_{dc})'}, 'Frequency (Hz)', 0:2*fBarDc:fShowDc, txt, ...
    @(x, v) sprintf('%.2f(%g Hz)', v, x), nMark, specY, 2*f0);
mark2f0(fig, ax, 2*f0, Pb(fb == 2*f0), H.Vdc.dc);
exportFig(fig, [tag '_Vdc_FFT']);

% 5) Efficiency and 6) power factor, separate figures (one-cycle trailing window)
repNote = {};                            % curve from repaired records, values measured
if nV + nI > 0, repNote = {'Curve: disturbances repaired; values: measured records'}; end
powerFigure(E, 'eta', [0 10*tDiv], tDiv, [tag '_Eff'], { ...
    sprintf('Mean over %d cycles:  \\eta = %.2f %%', N, EFF.eta), ...
    sprintf('P_{dc} = %.1f W,    P = %.1f W,    losses = %.1f W', EFF.Pdc, EFF.P, EFF.P - EFF.Pdc), ...
    sprintf('Curve: P %d-cycle centred, P_{dc} %d-cycle trailing window', acCyc, effCyc), ...
    repNote{:}});
powerFigure(E, 'pf', [0 10*tDiv], tDiv, [tag '_PF'], { ...
    sprintf('Mean over %d cycles:  PF = %.4f (%s)', N, PF.pf, PF.type), ...
    sprintf('cos\\phi_1 = %.4f,    \\phi_1 = %.3f\\circ', dpf4, rad2deg(PF.phi1)), ...
    sprintf('Curve: %d-cycle centred window', acCyc), repNote{:}});
catch err
    warning('%s skipped: %s', caseDir, err.message);
    failed{end+1} = caseDir;                                     %#ok<SAGROW>
end
end
if numel(failed) < numel(cases), fprintf('\nFigures and .mat files written to %s\n', outDir); end
if ~isempty(failed), fprintf('NOT done: %s\n', failed{:}); end

%% Local functions
function f = findRec(caseDir, files)
    % First of files found below caseDir, in the shortest folder (IDIQ before IDIQ2)
    for n = files
        d = dir(fullfile(caseDir, '**', n{1}));
        if ~isempty(d)
            [~, k] = min(cellfun(@numel, {d.folder}));
            f = fullfile(d(k).folder, d(k).name);
            return
        end
    end
    error('No %s below %s.', strjoin(files, ' or '), caseDir);
end

function y = filtZero(t, y, fc, order, f0)
    % Zero-phase Butterworth low-pass (columns of y). With f0 given, the
    % sensor offset (mean over whole cycles) is removed first.
    if ~isempty(f0)
        k = t < t(1) + floor((t(end) - t(1))*f0)/f0;
        y = y - mean(y(k, :), 1);
    end
    [z, p, k] = butter(order, fc/(0.5/median(diff(t))));
    [sos, g] = zp2sos(z, p, k);          % sections: stable at low fc/fs
    if size(sos, 1) == 1                 % one section is ambiguous for filtfilt
        [bb, aa] = sos2tf(sos, g);  y = filtfilt(bb, aa, y);
    else
        y = filtfilt(sos, g, y);
    end
end

function [y, n] = repairCycles(t, y, ta, tb, f0, thr, name, tref)
    % On [ta, tb], samples that differ from the median of the same point in
    % the +-3 neighbouring grid cycles by more than thr x peak (+-1 ms margin)
    % are replaced by that median (all phases). Returns the number replaced.
    k  = t >= ta & t <= tb;
    Ym = nan([size(y) 7]);
    for m = -3:3
        tm = t + m/f0;  ok = k & tm >= ta & tm <= tb;
        Ym(ok, :, m+4) = interp1(t, y, tm(ok));
    end
    ym  = median(Ym, 3, 'omitnan');
    bad = any(abs(y - ym) > thr*max(abs(y(k, :)), [], 'all'), 2);
    bad = movmax(bad, 2*round(1e-3/median(diff(t))) + 1) & k;
    y(bad, :) = ym(bad, :);
    n = nnz(bad);
    if n                                     % report each repaired stretch
        s = find(diff([0; bad]) == 1);   % start of each stretch
        fprintf('%s: %d disturbance(s) replaced by the median cycle, %.1f ms in all, at %s ms of the figures\n', ...
            name, numel(s), n*median(diff(t))*1e3, mat2str(round((t(s) - tref)*1e3, 1)));
    end
end

function [t, y] = blockMean(t, y, D)
    % Mean of every D samples (anti-alias + rate reduction), t = block centres
    M = floor(size(y,1)/D);
    y = squeeze(mean(reshape(y(1:M*D, :), D, M, []), 1));
    t = mean(reshape(t(1:M*D), D, M), 1)';
end

function z = seqPhasor(t, y, f0)
    % Positive-sequence 50 Hz phasor of the three columns of y (angle of phase a),
    % over the whole cycles of the record
    k = t < t(1) + floor((t(end) - t(1))*f0)/f0;
    a = exp(2j*pi/3);
    z = mean((y(k, :)*[1; a; a^2]) .* exp(-2j*pi*f0*t(k)));
end

function exportFig(fig, base)
    % Vector export of one figure as PDF (pdfLaTeX) and EPS (latex/journals)
    exportgraphics(fig, [base '.pdf'], 'ContentType','vector');
    exportgraphics(fig, [base '.eps'], 'ContentType','vector');
    close(fig);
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

function drawGroup(fig, ax, R, g, tags, ylab, unit, col, tDiv)
    lo = min(cellfun(@(n) min(R.(n).y), g));
    hi = max(cellfun(@(n) max(R.(n).y), g));
    d  = niceDiv(max(hi - lo, 0.15*max(abs([lo hi]))) / 5);
    c0 = round((hi + lo)/2 / d) * d;             % centre of the screen
    setScale(ax, c0, d, ylab);
    for j = 1:numel(g)
        plotTrace(ax, R.(g{j}), col.(g{j}), '-', tags{j}, 1.3);
    end
    divLabel(ax, d, unit, 'left');
    for j = 1:numel(g)                           % arrow labels, as in the reference
        xt = (0.45 + 0.2*(j-1)) * 10*tDiv;
        yt = interp1(R.(g{j}).t, R.(g{j}).y, xt);
        others = cellfun(@(n) interp1(R.(n).t, R.(n).y, xt), g([1:j-1 j+1:end]));
        up = isempty(others) || yt >= max(others);
        pointTo(fig, ax, xt, yt, up, tags{j}, col.(g{j}));
    end
end

function [fig, ax] = spectrumAxes(height)
    fig = figure('Units','centimeters', 'Position',[2 2 16 height], 'Color','w');
    ax  = axes(fig, 'Units','normalized', 'Position',[0.11 0.19 0.80 0.75]);
end

function drawSpectrum(fig, ax, x, P, colours, names, ylab, xlab, xt, txt, fmt, nMark, yTop, skip)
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
    if nargin > 13, pk(x == skip) = false; end   % this bar has its own arrow
    k  = find(pk);
    [~, o] = sort(harm(k), 'descend');
    for hk = k(o(1:min(nMark, numel(o))))'
        lbl = fmt(x(hk), harm(hk));
        yt  = min(harm(hk), yTop);
        ly  = min(yt + 0.35*yTop, 0.80*yTop);
        xr  = (x(hk) - ax.XLim(1))/diff(ax.XLim);    % right part: under the box/table
        if xr > 0.55, ly = min(ly, max(0.50*yTop, yt)); end
        if ly - yt < 0.12*yTop, ly = yt; end     % no room above: label only
        xl = x(hk);
        if nargin > 13                           % label clear of the DC bar and of the skip arrow
            if xl < skip, xl = max(xl, 1.8*dx); else, xl = max(xl, 5.6*dx); end
        end
        arrowDown(fig, ax, x(hk), ly, yt, lbl, xl);
    end
end

function mark2f0(fig, ax, f, pct, dc)
    % Arrow to the 2 f0 (100 Hz) bar of the V_dc spectrum with its value, always
    % shown (as in extract_Exp_UnbalanceOperation.m). pct: bar in %, dc: V_dc (V)
    pos = ax.Position;
    fx = @(x) pos(1) + (x - ax.XLim(1))/diff(ax.XLim)*pos(3);
    fy = @(y) pos(2) + y/ax.YLim(2)*pos(4);
    annotation(fig, 'textarrow', fx([f + 130, f]), fy([0.85*ax.YLim(2), min(pct, ax.YLim(2))]), ...
        'String',sprintf('%g Hz: %.2f%% (%.2f V)', f, pct, pct/100*dc), ...
        'Color','k', 'TextColor',[0.85 0 0], 'FontWeight','bold', 'LineWidth',1.2, ...
        'HeadStyle','vback2', 'HeadLength',8, 'HeadWidth',8, 'HorizontalAlignment','left', ...
        'FontName','Times New Roman', 'FontSize',13);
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

function arrowDown(fig, ax, x, yLabel, yTip, lbl, xLabel)
    xl = ax.XLim;  yl = ax.YLim;  pos = ax.Position;
    fx = @(x) pos(1) + (x - xl(1))/diff(xl)*pos(3);
    fy = @(y) pos(2) + (y - yl(1))/diff(yl)*pos(4);
    if yLabel > yTip
        annotation(fig, 'textarrow', fx([xLabel x]), fy([yLabel yTip]), 'String',lbl, ...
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

function divLabel(ax, d, unit, side)
    if strcmp(side, 'left'), x = 0.012; ha = 'left'; else, x = 0.988; ha = 'right'; end
    if isempty(unit), s = sprintf('[%g/div]', d); else, s = sprintf('[%g %s/div]', d, unit); end
    text(ax, x, 0.035, s, 'Units','normalized', ...
        'HorizontalAlignment',ha, 'VerticalAlignment','bottom', ...
        'BackgroundColor','w', 'Margin',1, 'EdgeColor',[0.6 0.6 0.6], ...
        'FontName','Times New Roman', 'FontSize',9);
end

function pointTo(fig, ax, xt, yt, up, tag, colour)
    % Arrow from a label to the trace, placed in figure coordinates
    xl = ax.XLim;  yl = ax.YLim;  pos = ax.Position;
    dx = diff(xl)/10;  dy = diff(yl)/8;
    lx = xt - 1.2*dx;
    ly = min(max(yt + (2*up - 1)*1.3*dy, yl(1) + 0.6*dy), yl(2) - 0.6*dy);
    fx = @(x) pos(1) + (x - xl(1))/diff(xl)*pos(3);
    fy = @(y) pos(2) + (y - yl(1))/diff(yl)*pos(4);
    annotation(fig, 'textarrow', fx([lx xt]), fy([ly yt]), 'String',tag, ...
        'Color',colour, 'LineWidth',0.9, 'HeadStyle','vback2', ...
        'HeadLength',6, 'HeadWidth',6, 'FontName','Times New Roman', 'FontSize',12);
end

function E = powerCurves(Raw, ta, tb, tref, f0, effCyc, acCyc)
    % Efficiency and power factor on [ta, tb] (s), time E.t in ms from tref.
    % P, S and phi_1 (v_abc, i_abc): centred windows of acCyc grid cycles,
    % shifted to stay inside the v/i record near its ends. P_dc: trailing
    % effCyc cycles (the DC record is long).
    Tg = 1/f0;  Ng = 2000;
    tu = (ta - effCyc*Tg : Tg/Ng : tb)';
    gi = @(n) interp1(Raw.(n).t, Raw.(n).y, tu, 'linear', 'extrap');
    k  = find(tu >= ta - 1e-12);                % output points
    W  = acCyc*Ng;                              % samples in the v/i window
    kA = find(tu >= max(Raw.Va.t(1), Raw.Ia.t(1)), 1);   % first v/i sample
    a  = min(max(k - round(W/2), kA), numel(tu) - W + 1); % window starts, clamped
    wm = @(x) winMean(x, a, W);
    e1 = exp(-1j*2*pi*f0*tu);
    P = 0;  S = 0;  z = 0;
    for p = 'abc'
        v = gi(['V' p]);  i = gi(['I' p]);
        P = P + wm(v.*i);
        S = S + sqrt(wm(v.^2).*wm(i.^2));
        z = z + exp(1j*angle(wm(v.*e1)./wm(i.*e1)));   % phi_1 of each phase
    end
    Pdc = movmean(gi('Vdc').*gi('Idc'), [effCyc*Ng-1 0]);
    E.t   = (tu(k) - tref)*1e3;
    E.P   = P;  E.S = S;  E.Pdc = Pdc(k);
    E.pf  = P./S;
    E.dpf = cos(angle(z));
    E.eta = 100*E.Pdc./P;
    E.effCyc = effCyc;  E.acCyc = acCyc;
end

function m = winMean(x, a, W)
    % Mean of x(a:a+W-1) for every start index in a
    c = [0; cumsum(x)];
    m = (c(a + W) - c(a))/W;
end

function powerFigure(E, what, xl, tDiv, file, txt)
    % Efficiency (what = 'eta') or power factor (what = 'pf') as its own
    % figure: legend above, values box below, larger fonts
    fs  = [12 13 12 13];                       % ticks, axis labels, legend, box
    ex  = 0.65*max(0, numel(txt) - 3);         % cm, more room below for a box of over 3 lines
    H   = 11.5 + ex;
    fig = figure('Units','centimeters', 'Position',[2 2 16 H], 'Color','w');
    pos = [0.14 (4.14 + ex)/H 0.77 5.29/H];    % room left for the y-label
    ax  = scopeAxAt(fig, pos, xl, tDiv, true);
    ax.FontSize = fs(1);  ax.XLabel.FontSize = fs(2);
    show = E.t >= xl(1) & E.t <= xl(2);
    sig  = @(y) struct('t',E.t(show), 'y',y(show));
    if strcmp(what, 'eta')
        fitScale(ax, E.eta(show), 3, 100, '\eta (%)');  % >= 3 % tall (0.5 %/div), top <= 100 %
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
