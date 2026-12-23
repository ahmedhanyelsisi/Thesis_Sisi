% Experimental load-variation test of the AFE, for any controller (PI, M2PC,
% IOPC-M2PC): the same analysis and figures as extract_PI_LoadVariation.m,
% built from the lab records instead of a simulation. Records and cleaning as
% extract_Exp_NormalOperation.m. Dialogs ask for the data folder, the prefix
% of the output files (Exp_PI, Exp_M2PC, Exp_IOPC) and the output folder. The
% data folder is one load-step test (the one holding ALL0001.CSV) or a folder
% of tests such as Results\PI, where every LoadStep* subfolder is done.
%
% Output, named as in the simulation: a load decrease (underloading) gives
% <prefix>_LS1_*, a load increase (overloading) <prefix>_LS2_* (a second test
% of the same kind _LS1b_, ...): Pre_*, Full_*, Zoom_*, Step_VIabc, Post_*,
% Overview and Table.tex (see extract_PI_LoadVariation.m), all results in
% <prefix>_LoadVariation.mat.
%
% Time alignment. The records come from separate instruments with no common
% time base, so each is placed on its own (load step at t = 0):
%   V_dc, I_dc  knee of the one-cycle trailing mean of G = I_dc/V_dc
%   i_d, i_q    knee of the one-cycle trailing mean of i_d
%   i_abc       the measured UNI-T capture as recorded; t = 0 at the jump of its
%               amplitude sqrt(2/3 (i_a^2 + i_b^2 + i_c^2)) (one-cycle mean,
%               at least acStepMin within one cycle). A capture that holds no
%               step (triggered after it) is placed by fitting that amplitude
%               to |i_d| of the controller log (printed with its misfit).
%   v_abc       the measured Rigol capture, same trigger as i_abc, shifted by less
%               than half a cycle so that phi_1 = phi1Set over the steadiest N
%               cycles of i_abc (as extract_Exp_NormalOperation.m). A capture that
%               ends within N cycles of the load step is first moved by whole grid
%               cycles to cover i_abc: the grid voltage is steady over the record,
%               and in the 300 ohm tests the scopes did not share a trigger (M2PC:
%               v_abc and i_abc are 170 deg apart on a common trigger time)
% Every figure shows its own record(s); only the overview and the efficiency
% curve combine DC and AC records, lined up at their own load steps.
% A v_abc or i_abc record that does not cover a window gives NaN for the
% values that need it (THD, PF, P, efficiency) and those figures are skipped
% with a warning.

%% Settings
prefix  = 'Exp_PI';      % default prefix of the output files (asked again at run time)
names   = {'Vdc','Idc','Id','Iq','Va','Vb','Vc','Ia','Ib','Ic'};
f0      = 50;            % grid frequency (Hz)
N       = 5;             % cycles in the steady-state windows before / after
Tg      = 1/f0;
% Records and cleaning (as extract_Exp_NormalOperation.m)
vdcGain = 10;            % CH1 probe 10:1 with the scope ratio left at 1x
fsAC    = 250e3;         % v_abc, i_abc rate after block averaging (Hz)
fcAC    = 1000;          % v_abc, i_abc low-pass (Hz)
fcDC    = 1000;          % V_dc, I_dc low-pass (Hz), keeps the 100/300 Hz ripple
fcDQ    = 200;           % i_d, i_q low-pass (Hz)
TsDQ    = 100e-6;        % i_d, i_q sample time (s)
edge    = 5e-3;          % filter edge left out at each record end (s)
phi1Set = 0;             % displacement angle imposed on v_abc vs i_abc (deg)
acSearch = 1;            % i_abc envelope fit: shifts searched, +/- acSearch s
acStepMin = 0.05;        % i_abc: smallest change of the one-cycle mean amplitude in one
                         % cycle taken as the step
acJump  = 0.20;          % i_abc: amplitude jump AGAINST the load change (within 2 ms) that
                         % marks older data at the start of the capture (cut off)
% Settling and windows (as extract_PI_LoadVariation.m)
bandVdc   = 0.02;        % V_dc settling band: +/- 2 % of the pre-step V_dc (measured V_dc
                         % ends 0.3-1.1 % below it: 4 V scope steps, sensor drift)
bandId    = 0.01;        % i_d settling band: +/- 1 % of the i_d step
bandFloor = 1.5;         % bands widened (1-2-5) above the residual ripple
settleCyc = 10;          % cycles in the band to be "settled"
zoomCyc   = [1 4];       % zoom window: grid cycles before / after the step
preDiv    = 1;           % full transient: divisions shown before the step
pwCyc     = 3;            % P, PF, efficiency during the transient: centred window of
                         % pwCyc grid cycles (the measured curves are ragged over one)
stepCyc   = [2 10];      % Step_VIabc: grid cycles before / after the step
tFilt     = 0.5e-3;      % Step_VIabc: moving-average length of the bold traces (s)
stepFont  = [13 14 13 12];
Cdc       = 220e-6;      % DC-link capacitance (F), Table 2.2
Lb        = 0.0095;      % boost inductance (H), Table 2.2
% Grid-power calibration: the AC (Rigol, UNI-T) and DC (GW Instek) records come
% from separate instruments whose scales differ by a few %. One gain kP on the
% measured grid power is set so that the transient efficiency of the calCase
% test averages etaRef, and the same gain is used for every test.
calCase   = '';                % reference test, e.g. 'LoadStep122_5' ('' = no calibration, kP = 1):
                         % off, it was set with the uncorrected V_dc I_dc
acShift   = {'[\\/]PI[\\/].*LoadStep(280|300)$', 0.016};  % test folder (regexp), s: v_abc, i_abc
                         % shifted against V_dc, I_dc for the P, PF and efficiency
                         % curves (deskew of the separate AC / DC instruments)
% Efficiency of every test: P_dc = V_dc^2/R, as extract_Exp_NormalOperation.m. The
% scope reads V_dc about 7 % high, so V_dc is scaled until its mean before the step is
% Vset (P_dc only, the V_dc figures stay as measured). The measured I_dc only checks R:
% where Vset/I_dc is more than tolR away, another load was connected and Vset/I_dc is used.
% P, PF come from the logged i_d, i_q before and after the i_abc record.
loadR     = {'LoadStep(280|300)$', [140 280]      % test folder (regexp), load before / after (Ohm)
             'LoadStep122_5$',     [140 122.5]};
Vset      = 300;         % V_dc set point (V)
% The IOPC-M2PC 280 ohm test (prefix with solmpc, or folder M2PC_Modified) was stored with
% copies of the DC and i_d, i_q files of the M2PC test, its own are lost. It is known by the
% MD5 of that ALL0001.CSV, so a repeated test is treated as any other. P, PF then end with its
% own i_abc and the efficiency is drawn before / after the step only, with V_dc = Vset.
copyMD5   = 'effeeff0504c97db24185a2a60a30687';
tolR      = 0.10;        % wider than the clamp error at light load (7 % at 280 Ohm)
etaRef    = 98.4;        % % : simulated PI efficiency (extract_PI_NormalOperation.m)
nameMode  = 'type';      % 'type': decrease -> _LS1, increase -> _LS2; 'order'
typeNo    = struct('decrease',1, 'increase',2);
closeFigs = true;
hTHD    = 50;  hShow = 19;  Tdc = 0.5;  fTHDdc = hTHD*f0;
fShowDc = 1000;  fBarDc = 50;  nMark = 2;  specY = [];
c = struct('f0',f0, 'N',N, 'hTHD',hTHD, 'hShow',hShow, 'fTHDdc',fTHDdc, ...
    'fShowDc',fShowDc, 'fBarDc',fBarDc, 'nMark',nMark, 'specY',specY, ...
    'bandVdc',bandVdc, 'bandId',bandId, 'closeFigs',closeFigs, 'stepFont',stepFont, ...
    'Cdc',Cdc, 'Lb',Lb, 'kP',1, 'acShift',0, 'Rdc',[], 'kV',1);

here = fileparts(fileparts(mfilename('fullpath')));
root = uigetdir(fullfile(here, 'Results'), ...
    'Select the data folder (one load step, or a controller folder such as Results\PI)');
if isequal(root, 0), error('No folder selected.'); end
cases = [dir(fullfile(root, 'ALL0001.CSV')); dir(fullfile(root, '*', 'ALL0001.CSV'))];
if isempty(cases), error('No ALL0001.CSV in %s or its subfolders.', root); end
[~, dirName] = cellfun(@fileparts, {cases.folder}, 'UniformOutput', false);
isLS = startsWith(dirName, 'LoadStep');    % a controller folder holds other tests too
if any(isLS), cases = cases(isLS); end
if ~isempty(calCase)                       % the reference test first: it sets kP
    [~, o] = sort(~endsWith({cases.folder}, calCase));  cases = cases(o);
    if ~endsWith(cases(1).folder, calCase)
        warning('Reference test %s not found: grid power not calibrated (kP = 1).', calCase);
    end
end
outName = inputdlg('Prefix of the output files (e.g. Exp_PI, Exp_M2PC, Exp_IOPC)', ...
    'Output', 1, {prefix});
if isempty(outName) || isempty(strtrim(outName{1})), error('No output prefix given.'); end
outName = strtrim(outName{1});
prefix  = [outName '_LS'];
outDir  = uigetdir(root, 'Select the output folder');
if isequal(outDir, 0), outDir = root; end

nKind = struct('decrease',0, 'increase',0);
ALL = {};
for ci = 1:numel(cases)
caseDir = cases(ci).folder;
c.acShift = 0;
if ~isempty(regexp(caseDir, acShift{1}, 'once'))
    c.acShift = acShift{2};  fprintf('Power curves: v_abc, i_abc shifted by %+.0f ms\n', 1e3*c.acShift);
end
c.Rdc = [];  c.kV = 1;
k = find(~cellfun(@isempty, regexp(caseDir, loadR(:,1), 'once')), 1);
if ~isempty(k), c.Rdc = loadR{k,2};  Rnom = c.Rdc;     % Rnom: shown in the efficiency box
else, warning('No load given in loadR for %s: efficiency from the measured V_dc I_dc.', caseDir); end
fprintf('\n######## %s\n', caseDir);
c.noLog = (contains(outName, 'solmpc', 'IgnoreCase',true) || contains(caseDir, 'M2PC_Modified')) && ...
    strcmp(md5(fullfile(caseDir, 'ALL0001.CSV')), copyMD5);
if c.noLog
    warning(['IOPC-M2PC 280 ohm test: the DC and i_d, i_q files are copies of the M2PC ones. Only v_abc, ' ...
        'i_abc, PF and the efficiency (V_dc = %g V assumed) are results of this controller.'], Vset);
end
if ~isempty(c.Rdc)
    fprintf('Efficiency: P_dc = V_dc^2/R, R = %g -> %g Ohm (I_dc measured is shown, only checks R)\n', c.Rdc);
end

%% Read and clean the records
[tv, V, ti, I, tdc, Vdc, Idc, tq, Id, Iq] = readCase(caseDir, fsAC, vdcGain, TsDQ);
V   = filtZero(tv, V, fcAC, 4, f0);       I   = filtZero(ti, I, fcAC, 4, f0);
Vdc = filtZero(tdc, Vdc, fcDC, 4, []);    Idc = filtZero(tdc, Idc, fcDC, 4, []);
Id  = filtZero(tq, Id, fcDQ, 2, []);      Iq  = filtZero(tq, Iq, fcDQ, 2, []);

%% Place every record on the load step (t = 0)
[tsDC, dirs] = stepOnset(tdc, Idc./Vdc, Tg);
[tsDQ, dirDQ] = stepOnset(tq, Id, Tg);
if dirDQ ~= dirs
    warning('i_d and I_dc/V_dc change in opposite directions: check the records.');
end
tdc = tdc - tsDC;  tq = tq - tsDQ;
k = abs(tq) <= acSearch + 2;              % the dq log is tens of seconds long
tq = tq(k);  Id = Id(k);  Iq = Iq(k);
% i_abc: current amplitude sqrt(2/3 sum i^2) on a 10 kHz grid, 1 ms mean
iEdge = edge;
d  = max(1, round(1e-4/median(diff(ti))));
tA = ti(1:d:end);  dA = tA(2) - tA(1);
A  = movmean(sqrt(2/3*sum(I(1:d:end,:).^2, 2)), round(1e-3/dA));
% A jump of the amplitude against the load change means the capture holds
% older data up to there (e.g. 280 ohm: 2.1 A, the after-step level, then 4.2 A
% = i_d before the step): those samples are cut off
m  = round(2e-3/dA);
j  = find(-dirs*(A(1+m:end) - A(1:end-m)) > acJump*A(1:end-m), 1, 'last');
if ~isempty(j)
    t0 = tA(j + m) + 1e-3;               % jump over (+1 ms of filter settling)
    ti = ti(ti >= t0);  I = I(end-numel(ti)+1:end, :);
    k  = tA >= t0;  tA = tA(k);  A = A(k);
    iEdge = 0;                           % no filter edge to drop at the new start
    fprintf(['i_abc: amplitude jumps against the load change at %.1f ms of the capture, ' ...
        'the samples before it are cut off\n'], t0*1e3);
end
% Load step = knee of the steepest one-cycle change in the load direction
k  = tA >= tA(1) + iEdge & tA <= tA(end) - edge;    % filter edges left out
tA = tA(k);  A = A(k);
n  = round(Tg/dA);
M  = movmean(A, n);                       % one-cycle mean: short bursts do not count
dn = [M(n+1:end) - M(1:end-n); nan(n, 1)];
[~, kp] = max(dirs*dn);  rel = abs(dn(kp))/M(kp);
k  = (max(1, kp - 2*n):min(numel(A), kp + 2*n))';
eI = sqrt(2/3*movmean(sum(I.^2, 2), round(Tg/median(diff(ti)))));
if rel >= acStepMin
    tsAC = knee(tA(k), A(k));  sh = -tsAC;
    fprintf('i_abc: load step at %.1f ms of the capture (amplitude %+.0f %% in one cycle)\n', ...
        tsAC*1e3, 100*dirs*rel);
else                                      % no step in the capture: fit to |i_d|
    eQ  = abs(movmean(Id, round(Tg/TsDQ)));
    te  = (ti(1) + Tg : 1e-3 : ti(end) - Tg)';
    eIt = interp1(ti, eI, te);
    s   = (-acSearch : 1e-3 : acSearch)' - mean(te);
    cost = arrayfun(@(x) mean((eIt - interp1(tq, eQ, te + x)).^2), s);
    [cmin, j] = min(cost);  sh = s(j);
    fprintf(['i_abc: no load step in the capture (largest change %.0f %% in one cycle), ' ...
        'placed %.0f..%.0f ms from the step by fitting its amplitude to |i_d| (misfit %.1f %%)\n'], ...
        100*rel, (ti(1) + sh)*1e3, (ti(end) + sh)*1e3, 100*sqrt(cmin)/mean(eIt));
end
ti = ti + sh;  tv = tv + sh;              % the two AC scopes share their trigger
if tv(end) - edge < N*Tg                  % v_abc ends within N cycles of the step
    nc = ceil((ti(end) - tv(end))*f0 + 0.5);   % + 1/2 cycle: margin for the phase shift below
    tv = tv + nc*Tg;
    fprintf(['v_abc: the capture ends %.0f ms from the load step, moved by %d whole grid ' ...
        'cycles to cover i_abc\n'], (tv(end) - nc*Tg)*1e3, nc);
end
% v_abc: phi_1 = phi1Set over the steadiest N cycles of i_abc
a = max(tv(1), ti(1)) + edge;  b = min(tv(end), ti(end)) - edge;
if b - a < N*Tg
    error('v_abc and i_abc overlap for %.1f ms only, %d cycles are needed.', (b - a)*1e3, N);
end
k  = find(ti >= a + N*Tg & ti <= b);
W  = round(N*Tg/median(diff(ti)));
pp = movmax(eI, [W-1 0]) - movmin(eI, [W-1 0]);
[~, j] = min(pp(k));  tb = ti(k(j));      % end of the steadiest N cycles
ki = ti > tb - N*Tg & ti <= tb;  kv = tv > tb - N*Tg & tv <= tb;
dth = mod(angle(seqPhasor(ti(ki), I(ki,:), f0)) - angle(seqPhasor(tv(kv), V(kv,:), f0)) ...
    + deg2rad(phi1Set) + pi, 2*pi) - pi;
tv = tv - dth/(2*pi*f0);
fprintf('v_abc shifted by %.3f ms (phi_1 = %g deg over %.0f..%.0f ms)\n', ...
    -dth/(2*pi*f0)*1e3, phi1Set, (tb - N*Tg)*1e3, tb*1e3);

% Raw signals: V_dc, I_dc, i_dq over their common span, v_abc, i_abc over their own
tBeg = max(tdc(1), tq(1)) + edge;  tEnd = min(tdc(end), tq(end)) - edge;
rec = {tdc, Vdc; tdc, Idc; tq, Id; tq, Iq; tv, V(:,1); tv, V(:,2); tv, V(:,3); ...
    ti, I(:,1); ti, I(:,2); ti, I(:,3)};
Raw = struct();
for k = 1:numel(names)
    t = rec{k,1};
    if k <= 4, in = t >= tBeg & t <= tEnd;
    elseif k >= 8, in = t >= t(1) + iEdge & t <= t(end) - edge;   % i_abc: no edge after a cut
    else, in = t >= t(1) + edge & t <= t(end) - edge; end
    Raw.(names{k}).t = t(in);  Raw.(names{k}).y = rec{k,2}(in);
end
clear rec V I
fprintf('From the step: V_dc, i_dq %.0f..%.0f ms, v_abc %.0f..%.0f ms, i_abc %.0f..%.0f ms\n', ...
    [tBeg tEnd Raw.Va.t([1 end])' Raw.Ia.t([1 end])']*1e3);

% One-cycle means on a uniform grid for the settling analysis
Ng  = 2000;  dtu = Tg/Ng;
tg  = (ceil(tBeg/dtu)*dtu : dtu : tEnd)';
U   = struct();
for n = {'Vdc','Idc','Id','Iq'}
    U.(n{1}) = interp1(Raw.(n{1}).t, Raw.(n{1}).y, tg, 'linear', 'extrap');   % grid ends
end
nT = numel(tg);
tSteps = 0;
%% Settling and transient indices of every step (same criteria for all)
Vce  = movmean(U.Vdc, Ng);                     % centred one-cycle means
Idce = movmean(U.Id, Ng);
Iqce = movmean(U.Iq, Ng);
holdN = round(settleCyc*Ng);
rawMean = @(n, a, b) mean(Raw.(n).y(Raw.(n).t > a & Raw.(n).t <= b));

EV = struct([]);
tSteady = tBeg;                                % steady data start before the next step
for e = 1:numel(tSteps)
    ev = struct();
    ev.ts = tSteps(e);
    if dirs(e) > 0
        ev.kind = 'increase';  ev.type = 'Load increase (overloading)';
    else
        ev.kind = 'decrease';  ev.type = 'Load decrease (underloading)';
    end
    ev.tLim = tEnd;                            % end of the data of this step
    if e < numel(tSteps), ev.tLim = tSteps(e + 1); end
    if ev.ts - N*Tg < tSteady - 1e-9
        error(['Load step %d at %.4f s comes less than %d cycles after the ' ...
            'previous one has settled (%.4f s): no steady state before it.'], ...
            e, ev.ts, N, tSteady);
    end
    ev.tSteadyPrev = tSteady;
    ev.Vref  = rawMean('Vdc', ev.ts - N*Tg, ev.ts);
    ev.IdPre = rawMean('Id',  ev.ts - N*Tg, ev.ts);
    ev.IqPre = rawMean('Iq',  ev.ts - N*Tg, ev.ts);
    kts  = find(tg >= ev.ts, 1);
    kEnd = find(tg <= ev.tLim, 1, 'last');            % last sample of this step
    kLim = find(tg <= ev.tLim - N*Tg, 1, 'last');     % latest start of the N "after" cycles
    if isempty(kLim) || kLim <= kts + Ng
        error(['Not enough data after the load step at %.4f s (next step or end ' ...
            'of simulation at %.4f s): at least %d cycles are needed.'], ev.ts, ev.tLim, N + 1);
    end
    seg = (kts:kEnd)';                         % the hold cycles may use all of it
    nOk = kLim - kts + 1;                      % a settling instant must be <= kLim
    ev.settled = true;

    % Band floor from the residual ripple of the one-cycle means before the step
    kpre = tg > ev.ts - N*Tg & tg <= ev.ts - Tg/2;
    ev.ripV = max(Vce(kpre)) - min(Vce(kpre));
    ev.ripI = max(Idce(kpre)) - min(Idce(kpre));
    ev.bandV = niceBand(bandVdc, bandFloor*ev.ripV/2/abs(ev.Vref));

    % V_dc settling: back inside +/- bandV of the pre-step value
    out = abs(Vce(seg) - ev.Vref) > ev.bandV*abs(ev.Vref);
    kSv = firstSettled(out, holdN);
    if ~isempty(kSv) && kSv > nOk, kSv = []; end
    vSettled = ~isempty(kSv);
    if ~vSettled
        warning(['V_dc has not settled within +/-%g %% for %d cycles after the ' ...
            'step at %.4f s before %.4f s. Settling time = NaN, the "after" window ' ...
            'is the last %d cycles before %.4f s. Increase the stop time or the ' ...
            'time between the steps.'], ev.bandV*100, settleCyc, ev.ts, ev.tLim, N, ev.tLim);
        ev.settled = false;
        kSv = nOk;
    elseif kSv == 1
        warning(['V_dc never left the +/-%g %% band after the step at %.4f s: ' ...
            'settling time = 0. Consider a smaller bandVdc.'], ev.bandV*100, ev.ts);
    end
    kSv = kts - 1 + kSv;

    % i_d settling: back inside +/- bandI * |delta i_d| of its new value
    % final value: last N cycles of the log (the measured i_d still creeps
    % for some 100 ms after V_dc has settled)
    ev.IdFin = mean(Idce(kLim:kEnd));
    dId   = ev.IdFin - ev.IdPre;
    ev.bandI = niceBand(bandId, max(bandFloor*ev.ripI/2, ...
        1e-3*max(abs(Idce(seg))))/abs(dId));
    bandI = ev.bandI*abs(dId);
    out = abs(Idce(seg) - ev.IdFin) > bandI;
    kSi = firstSettled(out, holdN);
    if ~isempty(kSi) && kSi > nOk, kSi = []; end
    idSettled = ~isempty(kSi);
    if ~idSettled
        warning('i_d has not settled within +/-%g %% of its step after the step at %.4f s.', ...
            ev.bandI*100, ev.ts);
        ev.settled = false;
        kSi = nOk;
    end
    kSi = kts - 1 + kSi;

    kS = max(kSv, kSi);
    ev.tSettleV  = tg(kSv);
    ev.tSettleId = tg(kSi);
    ev.tSettle   = tg(kS);                     % start of the "after" window
    if ~vSettled,  ev.tSettleV  = NaN; end
    if ~idSettled, ev.tSettleId = NaN; end
    if ~ev.settled, ev.tSettle = tg(kLim); end  % last N cycles before tLim
    ev.tPost = ev.tSettle + [0, N*Tg];
    kPe = find(tg <= ev.tPost(2), 1, 'last');

    % i_d dynamics (one-cycle mean, switching ripple removed)
    r = (Idce(kts:kPe) - ev.IdPre) / dId;
    i10 = find(r >= 0.1, 1);  i90 = find(r >= 0.9, 1);
    if isempty(i10) || isempty(i90), ev.IdRise = NaN;
    else, ev.IdRise = (i90 - i10)*dtu; end
    ev.IdOS  = max(0, (max(r) - 1)*100);
    ev.dIqMax = max(abs(Iqce(kts:kPe) - ev.IqPre));

    % V_dc peak deviation (raw signal, as seen on the scope)
    i = Raw.Vdc.t >= ev.ts & Raw.Vdc.t <= ev.tPost(1);
    tv = Raw.Vdc.t(i);  dv = Raw.Vdc.y(i) - ev.Vref;
    [~, j] = max(abs(dv));
    ev.dVpk  = dv(j);
    ev.dVpkPct = 100*dv(j)/ev.Vref;
    ev.tVpk  = tv(j) - ev.ts;

    % Peak phase current during the transient
    ev.IpkTr = 0;
    for p = 'abc'
        i = Raw.(['I' p]).t >= ev.ts & Raw.(['I' p]).t <= ev.tPost(1);
        ev.IpkTr = max(ev.IpkTr, max(abs(Raw.(['I' p]).y(i))));
    end

    if ~acCovers(Raw, ev.ts, ev.tPost(1), {'Ia','Ib','Ic'}), ev.IpkTr = NaN; end   % i_abc misses the transient
    if isempty(EV), EV = ev; else, EV(e) = ev; end
    tSteady = ev.tPost(1);
end
clear U Gtr rel Vce Idce Iqce tg out r seg

%% Analysis and figures for every step
if ~exist(outDir, 'dir'), mkdir(outDir); end
col = colours();
cyc = @(T) max(N, floor(T*f0 + 1e-6))/f0;     % whole cycles, at least N
RES = struct([]);
for e = 1:numel(EV)
    ev = EV(e);
    nKind.(ev.kind) = nKind.(ev.kind) + 1;
    switch nameMode
        case 'type'                            % PI_LS1 = decrease, PI_LS2 = increase
            tag = sprintf('%s%d', prefix, typeNo.(ev.kind));
            if nKind.(ev.kind) > 1, tag = [tag char('a' + nKind.(ev.kind) - 1)]; end
        case 'order'
            tag = sprintf('%s%d', prefix, e);
        otherwise
            error('nameMode must be ''type'' or ''order''.');
    end
    ev.tag = tag;
    base = fullfile(outDir, [tag '_']);

    % Steady-state windows: N cycles before the step and N cycles from the
    % settling instant. The V_dc spectra use one window length on both sides,
    % as long as the steady data before AND after the step allow.
    TdcW = cyc(min([Tdc, ev.ts - ev.tSteadyPrev, ev.tLim - ev.tPost(1)]));
    ev.Tdc = TdcW;
    [Rpre, RdcPre]   = cutSteady(Raw, names, ev.ts - N*Tg, ev.ts, ev.ts - TdcW, ev.ts);
    [Rpost, RdcPost] = cutSteady(Raw, names, ev.tPost(1), ev.tPost(2), ...
        ev.tPost(1), min(ev.tPost(1) + TdcW, tEnd));
    Rpre  = nanAC(Rpre,  Raw, ev.ts - N*Tg, ev.ts, 'before the step');
    Rpost = nanAC(Rpost, Raw, ev.tPost(1), ev.tPost(2), 'after settling');
    [Hpre,  PFpre,  Mpre]  = steadyAnalysis(Rpre,  RdcPre,  c);
    [Hpost, PFpost, Mpost] = steadyAnalysis(Rpost, RdcPost, c);
    if ~isempty(c.Rdc)
        c.kV = Vset/Mpre.Vdc;
        fprintf('V_dc scaled by %.4f for P_dc (%.1f V on the scope = %g V)\n', c.kV, Mpre.Vdc, Vset);
        Rm = c.kV*[Mpre.Vdc/Mpre.Idc, Mpost.Vdc/Mpost.Idc];
        fprintf('Load from the scaled V_dc / measured I_dc: %.1f -> %.1f Ohm\n', Rm);
        k = abs(Rm./c.Rdc - 1) > tolR;
        if any(k)
            warning('Another load than %g -> %g Ohm is connected: the measured %.1f -> %.1f Ohm is used where it differs.', ...
                c.Rdc(1), c.Rdc(2), Rm(1), Rm(2));
            c.Rdc(k) = Rm(k);
        end
        Mpre.Pdc  = c.kV^2*mean(Rpre.Vdc.y.^2)/c.Rdc(1);   Mpre.eta = 100*Mpre.Pdc/PFpre.P;
        Mpost.Pdc = c.kV^2*mean(Rpost.Vdc.y.^2)/c.Rdc(2);
    end
    % i_abc capture ends before settling: harmonics of i_abc (Post FFT, THD)
    % from its last N recorded cycles after the step instead
    ev.tAcPost = ev.tPost;  ev.acPostLate = false;
    iEnd = min([ev.tPost(2), Raw.Ia.t(end), Raw.Ib.t(end), Raw.Ic.t(end)]);
    if ~acCovers(Raw, ev.tPost(1), ev.tPost(2), {'Ia','Ib','Ic'}) && iEnd - N*Tg >= ev.ts
        ev.tAcPost = iEnd - [N*Tg, 0];  ev.acPostLate = true;
        Rl = cutSteady(Raw, names, ev.tAcPost(1), ev.tAcPost(2), ev.tAcPost(1), ev.tAcPost(2));
        Rl = nanAC(Rl, Raw, ev.tAcPost(1), ev.tAcPost(2), 'of the last recorded cycles');
        [Hl, PFl] = steadyAnalysis(Rl, RdcPost, c);
        for p = {'Ia','Ib','Ic'}, Hpost.(p{1}) = Hl.(p{1});  Rpost.(p{1}) = Rl.(p{1}); end
        fprintf(['i_abc after the step: harmonics from the last %d recorded cycles ' ...
            '(%.0f..%.0f ms from the step), the capture ends before settling\n'], ...
            N, 1e3*(ev.tAcPost - ev.ts));
    end
    % Windows of the steady-state efficiency. Fewer than N cycles of v_abc, i_abc
    % recorded before the step: the whole cycles there are
    ev.tEffPre = ev.ts - [N*Tg, 0];  ev.tEffPost = ev.tPost;
    nB = floor((ev.ts - max(Raw.Va.t(1), Raw.Ia.t(1)))*f0 + 0.05);
    if ~isfinite(PFpre.pf) && nB >= 1
        ev.tEffPre = ev.ts - [nB*Tg, 0];  cB = c;  cB.N = nB;
        [~, PFpre] = steadyAnalysis(cutSteady(Raw, names, ev.tEffPre(1), ev.ts, ev.tEffPre(1), ev.ts), RdcPre, cB);
        Mpre.eta = 100*Mpre.Pdc/PFpre.P;
        fprintf('P, PF, efficiency before the step: the %d recorded cycles\n', nB);
    end
    if c.noLog && ev.acPostLate
        ev.tEffPost = ev.tAcPost;  PFpost = PFl;
        Mpost.Pdc = Vset^2/c.Rdc(2);  Mpost.eta = 100*Mpost.Pdc/PFpost.P;
    end

    ev.N = N;
    ev.tPreMs      = -N*Tg*1e3;
    ev.tSettleMs   = (ev.tSettle   - ev.ts)*1e3;
    ev.tSettleVMs  = (ev.tSettleV  - ev.ts)*1e3;   % NaN if not settled
    ev.tSettleIdMs = (ev.tSettleId - ev.ts)*1e3;
    ev.tPostEndMs  = (ev.tPost(2)  - ev.ts)*1e3;
    ev.IdcPre = Mpre.Idc;  ev.IdcPost = Mpost.Idc;

    % Windows of the transient figures (time from the window start, ms):
    % full transient = preDiv divisions before the step up to the end of the
    % N "after" cycles, ending with the data; zoom = zoomCyc cycles around it
    [taF, tbF, tDivF] = transWindow(ev.ts, ev.tPost(2), tBeg, ev.tLim, preDiv);
    evF = shiftEv(ev, taF);
    taZ = ev.ts - zoomCyc(1)*Tg;  tbZ = min(ev.ts + zoomCyc(2)*Tg, ev.tLim);
    tDivZ = (tbZ - taZ)*1e3/10;
    evZ = shiftEv(ev, taZ);
    % v_abc / i_abc figures (and P, PF, efficiency): the same windows cut to
    % the span both AC captures hold, so no empty area is drawn
    acA = max(Raw.Va.t(1), Raw.Ia.t(1));  acB = min(Raw.Va.t(end), Raw.Ia.t(end));
    [taFA, tDivFA] = acWin(taF, tbF, acA, acB, Tg);  tbFA = taFA + tDivFA/100;
    [taZA, tDivZA] = acWin(taZ, tbZ, acA, acB, Tg);  tbZA = taZA + tDivZA/100;
    % P, PF, efficiency: centred pwCyc-cycle window, so half of it inside both ends
    hw = (pwCyc + 1)*Tg/2;                     % + half a cycle for the mean of W
    sA = c.acShift;                            % AC deskew of the power curves
    if isempty(c.Rdc) || c.noLog
        [taFP, tDivFP] = acWin(taF, tbF, acA + sA + hw, acB + sA - hw, Tg);
    else       % the logged i_d, i_q cover the rest: N cycles before the step to the end of "after"
        taFP = max(ev.ts - N*Tg, tBeg + hw);
        tDivFP = 10*min(ceil((ev.tPost(2) - taFP)*10 - 1e-9), floor((tEnd - hw - taFP)*10));   % ms, tens
    end
    tbFP = taFP + tDivFP/100;
    [taZP, tDivZP] = acWin(taZ, tbZ, acA + sA + hw, acB + sA - hw, Tg);  tbZP = taZP + tDivZP/100;
    evFP = shiftEv(ev, taFP);

    % Efficiency and PF curves over the whole transient (also for the table)
    Ef = powerCurves(Raw, taFP, tbFP, taFP, c, pwCyc);
    if ~isempty(calCase) && endsWith(caseDir, calCase)
        c.kP = mean(Ef.eta(isfinite(Ef.eta)))/etaRef;   % grid power x kP -> mean eta = etaRef
        fprintf('Grid power calibrated on this test: kP = %.4f (mean eta %.2f %% -> %.2f %%)\n', ...
            c.kP, etaRef*c.kP, etaRef);
        Ef = powerCurves(Raw, taFP, tbFP, taFP, c, pwCyc);
        PFpre.P  = c.kP*PFpre.P;   PFpre.S  = c.kP*PFpre.S;     % computed before kP was known
        PFpost.P = c.kP*PFpost.P;  PFpost.S = c.kP*PFpost.S;
        Mpre.eta = Mpre.eta/c.kP;  Mpost.eta = Mpost.eta/c.kP;
    end
    if ~isempty(c.Rdc) && ~isfinite(PFpost.pf)      % "after" window past the i_abc record: from the curves
        k = Ef.t >= evFP.tSettleMs & Ef.t <= evFP.tPostEndMs;
        PFpost.P  = mean(Ef.P(k));  PFpost.S = mean(Ef.S(k));  PFpost.pf = PFpost.P/PFpost.S;
        PFpost.dpf = mean(Ef.dpf(k));
        Mpost.eta = 100*mean(Ef.Pdc(k) + Ef.Pw(k))/PFpost.P;   % V_dc still falls slightly there
    end
    if ~isempty(c.Rdc) && ~isfinite(PFpre.pf)       % i_abc not recorded before the step: from the curves
        k = Ef.t <= evFP.tStepMs - hw*1e3;           % points whose window ends before the step
        PFpre.P  = mean(Ef.P(k));  PFpre.S = mean(Ef.S(k));  PFpre.pf = PFpre.P/PFpre.S;
        PFpre.dpf = mean(Ef.dpf(k));
        Mpre.eta = 100*mean(Ef.Pdc(k) + Ef.Pw(k))/PFpre.P;
    end
    ev.tScope = (Ef.tScope - evFP.tStepMs);          % ms from the step: P, PF from v_abc, i_abc
    tr = Ef.t >= evFP.tStepMs & Ef.t <= evFP.tStepMs + max(ev.tSettleMs, 1e3*Tg);
    ev.pfMin   = min(Ef.pf(tr));                 % step -> settled (>= 1 cycle)
    ev.dpfMin  = min(Ef.dpf(tr));

    % Texts shown on the transient figures
    ev.txtVdc = { ...
        sprintf('\\DeltaV_{dc,max} = %+.2f V (%+.2f %%) at %.1f ms', ...
            ev.dVpk, ev.dVpkPct, ev.tVpk*1e3), ...
        settleText('Settling time', ev.bandV, ev.tSettleVMs)};
    ev.txtIdc = { ...
        sprintf('I_{dc}: %.4g A \\rightarrow %.4g A (%+.1f %%)', Mpre.Idc, Mpost.Idc, ...
            100*(Mpost.Idc - Mpre.Idc)/abs(Mpre.Idc)), ...
        sprintf('P_{dc}: %.4g W \\rightarrow %.4g W', Mpre.Pdc, Mpost.Pdc)};
    ev.txtIdq = { ...
        sprintf('i_d: %.4g A \\rightarrow %.4g A,  t_r = %.1f ms,  %s', ...
            ev.IdPre, ev.IdFin, ev.IdRise*1e3, settleText('t_s', ev.bandI, ev.tSettleIdMs)), ...
        sprintf('i_d overshoot = %.1f %%,  max|\\Deltai_q| = %.3g A', ev.IdOS, ev.dIqMax)};
    ev.txtVI = { ...
        sprintf('%s:  P_{dc} %.4g W \\rightarrow %.4g W', ev.type, Mpre.Pdc, Mpost.Pdc), ...
        sprintf('Peak |i_{abc}|: %.3g A (before),  %.3g A (transient),  %.3g A (after)', ...
            Mpre.Ipk, ev.IpkTr, Mpost.Ipk)};
    % Before / after values: the N-cycle steady windows, or (v_abc, i_abc not
    % recorded there) the first and last points of the curve, with their times
    fe = find(isfinite(Ef.eta) & isfinite(Ef.pf));  fe = fe([1 end]);
    tFE = Ef.t(fe) - evFP.tStepMs;               % ms from the step
    if isfinite(PFpre.pf) && isfinite(PFpost.pf)
        pfLine = sprintf('PF: %.4f \\rightarrow %.4f,    cos\\phi_1: %.4f \\rightarrow %.4f', ...
            PFpre.pf, PFpost.pf, fix(PFpre.dpf*1e4)/1e4, fix(PFpost.dpf*1e4)/1e4);
    else
        pfLine = sprintf('At %.0f ms \\rightarrow %.0f ms:  PF %.4f \\rightarrow %.4f,   cos\\phi_1 %.4f \\rightarrow %.4f', ...
            tFE, Ef.pf(fe), fix(Ef.dpf(fe)*1e4)/1e4);
    end
    ev.txtEff = {sprintf('\\eta (before \\rightarrow after):  %.2f %% \\rightarrow %.2f %%', Mpre.eta, Mpost.eta)};
    ev.txtPF = { ...
        pfLine, ...
        sprintf('Step to settled:  min PF = %.4f,   min cos\\phi_1 = %.4f', ev.pfMin, ev.dpfMin)};
    if c.noLog, ev.txtPF{2} = strrep(ev.txtPF{2}, 'Step to settled', 'After the step'); end
    if c.kP ~= 1
        ev.txtEff{end+1} = sprintf('Grid power \\times %.4f (calibrated on the %s test to \\eta = %g %%)', ...
            c.kP, strrep(calCase, '_', '.'), etaRef);
    end
    if ~isempty(c.Rdc)
        ev.txtEff{end+1} = sprintf('Nominal load: %.4g \\Omega \\rightarrow %.4g \\Omega,  V_{dc} scaled to %g V', Rnom, Vset);   % R used: c.Rdc (console, Table.tex)
        if c.noLog, ev.txtEff{end} = strrep(ev.txtEff{end}, 'scaled to', '='); end
    end
    etaR = [min(Ef.eta), max(Ef.eta)];  if c.noLog, etaR = [Mpre.eta, Mpost.eta]; end
    if max([etaR, Mpre.eta, Mpost.eta]) > 100
        warning('%s: efficiency above 100 %% (up to %.2f %%): check the records.', tag, max([etaR, Mpre.eta, Mpost.eta]));
    end

    % Console summary
    fprintf('\n=== %s: load step at t = %.4f s: %s ===\n', tag, ev.ts, ev.type);
    if ~ev.settled
        fprintf('    NOT SETTLED before %.4f s: "after" values are the last %d cycles.\n', ...
            ev.tLim, N);
    end
    fprintf(['Settling bands: V_dc +/-%g %% (residual ripple of the one-cycle mean %.3f V pk-pk), ' ...
        'i_d +/-%g %% of the step (%.4f A pk-pk)\n'], ev.bandV*100, ev.ripV, ev.bandI*100, ev.ripI);
    if ev.bandV > bandVdc || ev.bandI > bandId
        fprintf('    Band widened by the floor (bandFloor = %g): nominal V_dc +/-%g %%, i_d +/-%g %%.\n', ...
            bandFloor, bandVdc*100, bandId*100);
    end
    fprintf('Before: '); printSteady(Hpre, PFpre, Mpre);
    fprintf('After : '); printSteady(Hpost, PFpost, Mpost);
    fprintf(['Transient: dVdc,max = %+.3f V (%+.3f %%) at %.2f ms, Vdc settling ' ...
        '(+/-%g %%) = %.2f ms\n'], ev.dVpk, ev.dVpkPct, ev.tVpk*1e3, ev.bandV*100, ev.tSettleVMs);
    fprintf(['           id %.4g -> %.4g A, rise (10-90 %%) = %.2f ms, overshoot = %.2f %%, ' ...
        'settling (+/-%g %%) = %.2f ms, max|d iq| = %.4g A, peak |i_abc| = %.4g A\n'], ...
        ev.IdPre, ev.IdFin, ev.IdRise*1e3, ev.IdOS, ev.bandI*100, ev.tSettleIdMs, ...
        ev.dIqMax, ev.IpkTr);
    fprintf('           eta curve %.2f .. %.2f %%, P from v_abc, i_abc %.0f .. %.0f ms from the step\n', etaR, ev.tScope);
    if isfinite(Ef.logErr)
        fprintf('           outside it from the logged i_d, i_q (%+.0f ms, follows i_abc within %.1f %% rms)\n', ...
            1e3*Ef.logLag, 100*Ef.logErr);
    end
    fprintf('           min PF = %.4f, min cos(phi1) = %.5f\n', ev.pfMin, ev.dpfMin);
    fprintf('           windows: before %.4f-%.4f s, after %.4f-%.4f s, V_dc FFT %.3f s\n', ...
        ev.ts - N*Tg, ev.ts, ev.tPost, TdcW);

    % Steady-state figures: all before the step, spectra only after it
    Hpre  = steadyFigures(Rpre,  Hpre,  PFpre,  col, c, [base 'Pre_'], false);
    Hpost = steadyFigures(Rpost, Hpost, PFpost, col, c, [base 'Post_'], true);

    % Efficiency and PF: N cycles before, N cycles after (steady state)
    tDivS = N*Tg*1e3/10;
    if acCovers(Raw, ev.ts - N*Tg, ev.ts)          % only with v_abc, i_abc all over
        E = powerCurves(Raw, ev.ts - N*Tg, ev.ts, ev.ts - N*Tg, c);
        powerFigures(E, [], [0 10*tDivS], tDivS, [base 'Pre_'], c, false, ...
            steadyPowText(Mpre, PFpre, N));
    end
    if acCovers(Raw, ev.tPost(1), ev.tPost(2))
        E = powerCurves(Raw, ev.tPost(1), ev.tPost(2), ev.tPost(1), c);
        powerFigures(E, [], [0 10*tDivS], tDivS, [base 'Post_'], c, false, ...
            steadyPowText(Mpost, PFpost, N));
    end

    % Full transient and zoom (time from the window start, step = red line)
    evF = shiftEv(ev, taF);  evZ = shiftEv(ev, taZ);   % with all texts now
    evFA = shiftEv(ev, taFA);  evZA = shiftEv(ev, taZA);
    evFP = shiftEv(ev, taFP);  evZP = shiftEv(ev, taZP);
    for f = {'txtVdc','txtIdc','txtIdq','txtVI','txtEff','txtPF'}   % not recorded: --
        ev.(f{1}) = strrep(ev.(f{1}), 'NaN', '--');
        [evF.(f{1}), evZ.(f{1}), evFA.(f{1}), evZA.(f{1})] = deal(ev.(f{1}));
    end
    Tx = struct('eff',{ev.txtEff}, 'pf',{ev.txtPF});
    if c.noLog, evFP.tSettleMs = NaN;  evFP.tPostEndMs = NaN; end   % from the other test's V_dc, i_d
    xlF = [0, 10*tDivF];
    Wf = cutWin(Raw, names, taF, tbF, taF);
    transientFigures(Wf, evF, col, xlF, tDivF, [base 'Full_'], c, true, 'dc');
    transientFigures(cutWin(Raw, names, taFA, tbFA, taFA), evFA, col, [0, 10*tDivFA], ...
        tDivFA, [base 'Full_'], c, true, 'ac');
    overviewFigure(Wf, evF, col, xlF, tDivF, [base 'Overview'], c);
    Tz = Tx;  Tz.eff = {};                     % PF only
    if c.noLog
        powerFigures(Ef, evFP, [0, 10*tDivFP], tDivFP, [base 'Full_'], c, true, Tz);
        RawE = Raw;  RawE.Vdc.y(:) = Vset/c.kV;     % its own V_dc is lost
        cE = c;  cE.Cdc = [];  cE.Lb = [];          % steady state: P_dc / P
        effPanels(powerCurves(RawE, ev.tEffPre(1),  ev.tEffPre(2),  ev.ts, cE), ...
                  powerCurves(RawE, ev.tEffPost(1), ev.tEffPost(2), ev.ts, cE), ...
            1e3*Tg/2, [base 'Full_Eff'], c, Tx.eff);
    else
        powerFigures(Ef, evFP, [0, 10*tDivFP], tDivFP, [base 'Full_'], c, true, Tx);
    end

    xlZ = [0, 10*tDivZ];
    Wz = cutWin(Raw, names, taZ, tbZ, taZ);
    transientFigures(Wz, evZ, col, xlZ, tDivZ, [base 'Zoom_'], c, false, 'dc');
    transientFigures(cutWin(Raw, names, taZA, tbZA, taZA), evZA, col, [0, 10*tDivZA], ...
        tDivZA, [base 'Zoom_'], c, false, 'ac');
    Ez = powerCurves(Raw, taZP, tbZP, taZP, c, pwCyc);
    powerFigures(Ez, evZP, [0, 10*tDivZP], tDivZP, [base 'Zoom_'], c, true, Tz);

    % Step figure: up to stepCyc cycles before / after the step, cut to the AC span
    % (capture starting after the step: its first sum(stepCyc) cycles)
    taS = max(ev.ts - stepCyc(1)*Tg, acA);
    ev.acLateStart = taS > ev.ts;          % i_abc capture starts after the step
    if taS <= ev.ts
        cycS = [(ev.ts - taS)*f0, min(stepCyc(2), floor((acB - ev.ts)*f0 + 1e-9))];
    else                                   % capture starts after the step: the window
        % runs from the first recorded sample to the end of the data (cycS(1) < 0)
        nS   = floor((acB - taS)*f0 + 1e-9);   % every whole cycle recorded
        cycS = [(ev.ts - taS)*f0, nS - (ev.ts - taS)*f0];   % sum(cycS) = nS
    end
    stepVIFigure(Raw, ev, col, c, cycS, tFilt, Hpre, Hpost, [base 'Step_VIabc']);

    writeTable([base 'Table.tex'], ev, Hpre, Hpost, PFpre, PFpost, Mpre, Mpost, c);

    res = struct('ev',ev, 'Rpre',Rpre, 'RdcPre',RdcPre, 'Rpost',Rpost, ...
        'RdcPost',RdcPost, 'Hpre',Hpre, 'Hpost',Hpost, 'PFpre',PFpre, ...
        'PFpost',PFpost, 'Mpre',Mpre, 'Mpost',Mpost, 'Wfull',Wf, 'Wzoom',Wz, ...
        'Efull',Ef, 'Ezoom',Ez);
    if isempty(RES), RES = res; else, RES(e) = res; end
end
ALL{end+1} = RES;                              %#ok<SAGROW>
end
save(fullfile(outDir, [outName '_LoadVariation.mat']), 'ALL', 'c', 'zoomCyc', ...
    'settleCyc', 'phi1Set', 'acStepMin');
fprintf('\nFigures, tables and %s_LoadVariation.mat written to %s\n', outName, outDir);

%% Local functions: experimental records
function [tv, V, ti, I, tdc, Vdc, Idc, tq, Id, Iq] = readCase(caseDir, fsAC, vdcGain, TsDQ)
    % The four records of one test folder (layout of extract_Exp_NormalOperation.m)
    fDC = fullfile(caseDir, 'ALL0001.CSV');
    fDQ = findRec(caseDir, {'matlab.mat'});
    fV  = findRec(caseDir, {'RigolDS0.csv'});
    fI  = findRec(caseDir, {'UNIT001.csv', 'UNIT001.zip'});
    fprintf('Records: %s\n', strjoin(strrep({fDC, fDQ, fV, fI}, [caseDir filesep], ''), ', '));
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
end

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

function [ts, s, rel] = stepOnset(t, y, Tg)
    % Single load step of a record: start of the jump of the one-cycle
    % trailing mean of y. The steepest one-cycle change is found, then a
    % level + ramp (hinge) is fitted over the cycles before it; the knee is
    % the step (exact for an ideal step of y). s = direction of the change,
    % rel = that change relative to the level before it.
    n = round(Tg/median(diff(t)));
    m = movmean(y, [n-1 0]);
    d = [nan(n, 1); m(n+1:end) - m(1:end-n)];
    [~, kp] = max(abs(d));
    s = sign(d(kp));
    rel = abs(d(kp))/abs(m(kp - n));
    k = (max(n, kp - 4*n):kp)';
    ts = knee(t(k), m(k));
end

function ts = knee(t, y)
    % Start of a change: level up to ts, straight ramp after it (least squares)
    sse = inf(size(t));
    for j = 2:numel(t) - 1
        g0 = mean(y(1:j));
        x = t(j:end) - t(j);  r = y(j:end) - g0;
        sse(j) = sum((y(1:j) - g0).^2) + sum((r - x*(x\r)).^2);
    end
    [~, j] = min(sse);
    ts = t(j);
end

function [ta, tDiv] = acWin(ta, tb, a, b, Tg)
    % Window [ta, tb] cut to the recorded span [a, b]: 10 divisions of a whole
    % number of ms (0.1 ms below 2 ms/div) that end inside the data, so no
    % empty area is drawn. Less than one cycle recorded: the window unchanged
    % (its v/i figures are then skipped)
    lo = max(ta, a);  hi = min(tb, b);
    if hi - lo < Tg, tDiv = (tb - ta)*1e3/10;  return, end
    x = (hi - lo)*1e3/10;  g = 1;  if x < 2, g = 0.1; end
    tDiv = floor(x/g + 1e-9)*g;  ta = lo;
end

function ok = acCovers(Raw, a, b, sig)
    % true if the signals sig (default v_abc and i_abc) hold samples over all of [a, b] (s)
    if nargin < 4, sig = {'Va','Vb','Vc','Ia','Ib','Ic'}; end
    ok = all(cellfun(@(n) ~isempty(Raw.(n).t) && Raw.(n).t(1) <= a + 1e-3 && ...
        Raw.(n).t(end) >= b - 1e-3, sig));
end

function R = nanAC(R, Raw, a, b, what)
    % v_abc / i_abc signals that do not cover [a, b] (s) are set to NaN: the
    % values that need them are NaN and their figures are skipped
    t = linspace(0, (b - a)*1e3, 2001)';  miss = {};
    for n = {'Va','Vb','Vc','Ia','Ib','Ic'}
        r = Raw.(n{1});
        if isempty(r.t) || r.t(1) > a + 1e-3 || r.t(end) < b - 1e-3
            R.(n{1}) = struct('t', t, 'y', nan(size(t)));  miss{end+1} = n{1}; %#ok<AGROW>
        end
    end
    if ~isempty(miss)
        warning('%s not recorded over the window %s: the values that need them are NaN.', ...
            strjoin(miss, ', '), what);
    end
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

%% Local functions: detection and analysis
function k = firstSettled(o, h)
    % First index k with o(k:k+h) all false (signal inside its band). Near the
    % end of the record the hold is cut by the end of the data: inside the band
    % from k to the end also counts (the caller still keeps N cycles after k)
    o = o(:);  n = numel(o);
    cs = cumsum([0; double(o)]);
    kk = (1:n)';
    k  = find(cs(min(kk + h, n) + 1) - cs(kk) == 0, 1);
end

function [R, Rdc] = cutSteady(Raw, names, t0, t1, tDc0, tDc1)
    % N-cycle window [t0, t1] (time in ms from t0) and V_dc FFT window
    for k = 1:numel(names)
        n = names{k};
        i = Raw.(n).t > t0 & Raw.(n).t <= t1;
        R.(n).t = (Raw.(n).t(i) - t0)*1e3;
        R.(n).y = Raw.(n).y(i);
    end
    i = Raw.Vdc.t > tDc0 & Raw.Vdc.t <= tDc1;
    Rdc.t = Raw.Vdc.t(i) - tDc0;
    Rdc.y = Raw.Vdc.y(i);
    Rdc.T = tDc1 - tDc0;
end

function W = cutWin(Raw, names, ta, tb, tref)
    % Window [ta, tb], time in ms from tref (the load step)
    for k = 1:numel(names)
        n = names{k};
        i = Raw.(n).t >= ta & Raw.(n).t <= tb;
        W.(n).t = (Raw.(n).t(i) - tref)*1e3;
        W.(n).y = Raw.(n).y(i);
    end
end

function [H, PF, M] = steadyAnalysis(R, Rdc, c)
    % Same harmonic and power-factor analysis as extract_PI_NormalOperation.m
    f0 = c.f0;  N = c.N;
    H = struct();
    for p = 'abc'
        n = ['I' p];
        S = spectrumOf(R.(n).t*1e-3, R.(n).y, N/f0, c.hTHD*f0);
        hh = (1:min(c.hTHD, floor((numel(S.A) - 1)/N)))';
        H.(n).h   = hh;
        H.(n).f   = hh*f0;
        H.(n).amp = S.A(N*hh + 1);
        H.(n).pct = 100*H.(n).amp/H.(n).amp(1);
        H.(n).thd = 100*sqrt(sum(H.(n).amp(2:end).^2))/H.(n).amp(1);
    end
    S = spectrumOf(Rdc.t, Rdc.y, Rdc.T, c.fTHDdc);
    H.Vdc.f   = S.f;
    H.Vdc.amp = S.A;
    H.Vdc.dc  = S.dc;
    H.Vdc.pct = 100*S.A/abs(S.dc);
    H.Vdc.thd = 100*sqrt(sum((S.A(2:end)/sqrt(2)).^2))/abs(S.dc);
    H.Vdc.T   = Rdc.T;

    % Power factor over the N-cycle window
    T  = N/f0;
    Mg = max(round(T/median(diff(unique(R.Ia.t*1e-3)))), 2000);
    tu = T*(1:Mg)'/Mg;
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
    PF.P = c.kP*PF.P;  PF.S = c.kP*PF.S;       % grid-power calibration
    PF.pf   = PF.P / PF.S;
    PF.phi1 = angle(mean(exp(1j*PF.phi)));
    PF.dpf  = cos(PF.phi1);
    if PF.phi1 >= 0, PF.type = 'lagging'; else, PF.type = 'leading'; end

    % Mean values over the N-cycle window
    vdc = resampleOn(R.Vdc, tu);  idc = resampleOn(R.Idc, tu);
    M.Vdc  = mean(vdc);
    M.Idc  = mean(idc);
    M.Pdc  = mean(vdc.*idc);
    M.eta  = 100*M.Pdc/PF.P;                   % efficiency, DC load power / grid power
    M.Id   = mean(resampleOn(R.Id, tu));
    M.Iq   = mean(resampleOn(R.Iq, tu));
    M.VdcPkPk = (max(R.Vdc.y) - min(R.Vdc.y))/abs(H.Vdc.dc)*100;
    M.Ipk  = max([max(abs(R.Ia.y)), max(abs(R.Ib.y)), max(abs(R.Ic.y))]);
end

function printSteady(H, PF, M)
    fprintf(['Vdc = %.3f V (ripple %.3f %% pk-pk, THD %.3f %%), Idc = %.4g A, ' ...
        'Pdc = %.5g W, id = %.4g A, iq = %.4g A\n        THD i_abc = %.2f / %.2f / %.2f %%, ' ...
        'PF = %.5f (%s), cos(phi1) = %.5f, P = %.5g W, eta = %.2f %%\n'], M.Vdc, M.VdcPkPk, ...
        H.Vdc.thd, M.Idc, M.Pdc, M.Id, M.Iq, H.Ia.thd, H.Ib.thd, H.Ic.thd, PF.pf, PF.type, ...
        PF.dpf, PF.P, M.eta);
end

function S = spectrumOf(t, y, T, fMax)
    % One-sided amplitude spectrum of a record of length T (s), bins every
    % 1/T Hz from 0 to fMax. A(1) = |mean|, A(k>1) = peak amplitude at f(k).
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

function writeTable(file, ev, Hpre, Hpost, PFpre, PFpost, Mpre, Mpost, c)
    % Before/after values and transient indices as a booktabs tabular.
    % Layout and symbols follow Tables 2.1 and 2.2 of the thesis: upper case
    % (V_dc, I_dc, I_d, I_q, P, P_out) for steady-state values, lower case
    % (v_dc, i_d, i_q) for the signals whose transient is measured.
    fid = fopen(file, 'w');
    if fid < 0, error('Cannot write %s', file); end
    cl = onCleanup(@() fclose(fid));
    fprintf(fid, '%% Generated by extract_Exp_LoadVariation.m (needs \\usepackage{booktabs})\n');
    fprintf(fid, '%% Load step at t = %.4f s: %s\n', ev.ts, ev.type);
    if ~ev.settled
        fprintf(fid, '%% NOT SETTLED before %.4f s: "after" = last %d cycles before it\n', ...
            ev.tLim, c.N);
    end
    if ev.acPostLate
        fprintf(fid, '%% THD of i_abc after the step: last %d recorded cycles (%.0f..%.0f ms from the step)\n', ...
            c.N, 1e3*(ev.tAcPost - ev.ts));
    end
    if ~isempty(c.Rdc)
        fprintf(fid, ['%% P_out = (%.4f V_dc)^2/R with R = %.4g -> %.4g Ohm: V_dc scaled to the set point, ' ...
            'measured I_dc only checks R\n' ...
            '%% P, PF, efficiency: %.0f..%.0f ms and %.0f..%.0f ms from the step\n'], c.kV, c.Rdc, ...
            1e3*([ev.tEffPre, ev.tEffPost] - ev.ts));
        if c.noLog
            fprintf(fid, ['%% V_dc, I_dc, i_d, i_q and their indices are NOT of this controller (copied files); ' ...
                'after the step P_out = Vset^2/R\n']);
        else
            fprintf(fid, ['%% P, PF from v_abc, i_abc at %.0f..%.0f ms from the step, from the logged i_d, i_q ' ...
                'outside it\n'], ev.tScope);
        end
    end
    fprintf(fid, '\\begin{tabular}{l c r r}\n\\toprule\n');
    fprintf(fid, ['\\textbf{Parameter} & \\textbf{Symbol} & \\textbf{Before the Step} & ' ...
        '\\textbf{After the Step} \\\\\n\\midrule\n']);
    row = @(name, sym, fmt, a, b) fprintf(fid, ['%s & %s & ' fmt ' & ' fmt ' \\\\\n'], ...
        name, sym, a, b);
    row('Output Power (W)',                    '$P_{\mathrm{out}}$',     '%.1f', Mpre.Pdc, Mpost.Pdc);
    row('Three-Phase Grid Active Power (W)',   '$P$',                    '%.1f', PFpre.P, PFpost.P);
    row('Efficiency (\%)',                     '$\eta$',                 '%.2f', Mpre.eta, Mpost.eta);
    row('DC Bus Voltage (V)',                  '$V_{dc}$',      '%.2f', Mpre.Vdc, Mpost.Vdc);
    row('DC Bus Voltage Ripple, pk--pk (\%)',  '$\Delta V_{dc}$', '%.3f', Mpre.VdcPkPk, Mpost.VdcPkPk);
    row('DC Bus Voltage THD (\%)',             '$\mathrm{THD}_{v_{dc}}$', '%.3f', Hpre.Vdc.thd, Hpost.Vdc.thd);
    row('Load Current (A)',                    '$I_{dc}$',      '%.3f', Mpre.Idc, Mpost.Idc);
    row('Synchronous $d$-Axis Grid Current (A)', '$I_d$',                  '%.3f', Mpre.Id, Mpost.Id);
    z0 = @(x) x*(abs(x) >= 5e-4) + 0;           % print 0.000, never -0.000
    row('Synchronous $q$-Axis Grid Current (A)', '$I_q$',                  '%.3f', z0(Mpre.Iq), z0(Mpost.Iq));
    row('Peak Grid Current per Phase (A)',     '$\hat{I}$',              '%.3f', Mpre.Ipk, Mpost.Ipk);
    row('Grid Current THD, Phase $a$ (\%)',    '$\mathrm{THD}_{i_a}$',   '%.2f', Hpre.Ia.thd, Hpost.Ia.thd);
    row('Grid Current THD, Phase $b$ (\%)',    '$\mathrm{THD}_{i_b}$',   '%.2f', Hpre.Ib.thd, Hpost.Ib.thd);
    row('Grid Current THD, Phase $c$ (\%)',    '$\mathrm{THD}_{i_c}$',   '%.2f', Hpre.Ic.thd, Hpost.Ic.thd);
    row('Power Factor',                        '$\mathrm{PF}$',          '%.4f', PFpre.pf, PFpost.pf);
    row('Displacement Power Factor',           '$\cos\varphi_1$',        '%.4f', ...
        fix(PFpre.dpf*1e4)/1e4, fix(PFpost.dpf*1e4)/1e4);
    fprintf(fid, '\\midrule\n\\multicolumn{4}{l}{\\textit{Transient Indices}} \\\\\n');
    one = @(name, sym, val) fprintf(fid, '%s & %s & \\multicolumn{2}{c}{%s} \\\\\n', name, sym, val);
    one('Maximum Deviation (V)', '$v_{dc}$', ...
        sprintf('$%+.2f$ ($%+.2f$~\\%%)', ev.dVpk, ev.dVpkPct));
    one('Time of Maximum Deviation (ms)', '$v_{dc}$', sprintf('%.1f', ev.tVpk*1e3));
    one(sprintf('Settling Time, $\\pm%g$~\\%% (ms)', ev.bandV*100), '$v_{dc}$', ...
        msOrDash(ev.tSettleVMs));
    one('Rise Time, 10--90~\% (ms)', '$i_d$', sprintf('%.2f', ev.IdRise*1e3));
    one('Overshoot (\%)', '$i_d$', sprintf('%.1f', ev.IdOS));
    one(sprintf('Settling Time, $\\pm%g$~\\%% (ms)', ev.bandI*100), '$i_d$', ...
        msOrDash(ev.tSettleIdMs));
    one('Maximum Deviation (A)', '$i_q$', sprintf('%.3f', ev.dIqMax));
    one('Peak Grid Current per Phase (A)', '$\hat{I}$', sprintf('%.3f', ev.IpkTr));
    one('Minimum Power Factor, One Cycle', '$\mathrm{PF}$', sprintf('%.4f', ev.pfMin));
    fprintf(fid, '\\bottomrule\n\\end{tabular}\n');
end

function s = msOrDash(x)
    % Time in ms for the table, a dash if the signal has not settled
    if isnan(x), s = '--'; else, s = sprintf('%.1f', x); end
end

function b = niceBand(nominal, needed)
    % Smallest of nominal x [1 2 5 10 20 50 100] that is >= needed
    s = nominal*[1 2 5 10 20 50 100];
    k = find(s >= needed*(1 - 1e-9), 1);
    if isempty(k), k = numel(s); end
    b = s(k);
end

function s = settleText(name, band, tMs)
    if isnan(tMs)
        s = sprintf('%s (\\pm%g %% band): not settled', name, band*100);
    else
        s = sprintf('%s (\\pm%g %% band): %.1f ms', name, band*100, tMs);
    end
end

function T = steadyPowText(M, PF, N)
    % Values boxes of the steady-state efficiency and PF figures
    T.eff = { ...
        sprintf('Mean over %d cycles:  \\eta = %.2f %%', N, M.eta), ...
        sprintf('P_{dc} = %.1f W,    P = %.1f W,    losses = %.1f W', M.Pdc, PF.P, PF.P - M.Pdc)};
    T.pf = { ...
        sprintf('Mean over %d cycles:  PF = %.4f (%s)', N, PF.pf, PF.type), ...
        sprintf('cos\\phi_1 = %.4f,    \\phi_1 = %.3f\\circ', fix(PF.dpf*1e4)/1e4, rad2deg(PF.phi1))};
end

function E = powerCurves(Raw, ta, tb, tref, c, K)
    % Efficiency and power factor on [ta, tb] (s). Every point is computed over
    % the last grid cycle (K absent: trailing window) or over K grid cycles
    % centred on it. Time E.t in ms from tref.
    Tg = 1/c.f0;  Ng = 2000;
    if nargin < 6, K = 1;  nb = Ng;  else, nb = round(K*Ng/2); end
    M  = round(K*Ng);  nf = M - nb;            % window, samples back / ahead
    tb = min([tb, Raw.Vdc.t(end), Raw.Idc.t(end)]);   % NaN where v_abc, i_abc are missing
    tu = (ta - nb*Tg/Ng : Tg/Ng : tb + nf*Tg/Ng)';
    isAC = @(n) any(strcmp(n, {'Va','Vb','Vc','Ia','Ib','Ic'}));
    gi = @(n) interp1(Raw.(n).t + c.acShift*isAC(n), Raw.(n).y, tu);   % AC deskew
    % v_abc past its record: its nearest recorded cycle again (steady grid), for P only
    tv = Raw.Va.t([1 end]) + c.acShift;
    tw = tu + ceil(max(tv(1) - tu, 0)/Tg)*Tg - ceil(max(tu - tv(2), 0)/Tg)*Tg;
    gv = @(n) interp1(Raw.(n).t + c.acShift, Raw.(n).y, tw);
    mm = @(x) movmean(x, [M-1-nf, nf]);
    e1 = exp(-1j*2*pi*c.f0*tu);
    P = 0;  S = 0;  z = 0;
    for p = 'abc'
        v = gv(['V' p]);  i = gi(['I' p]);
        P = P + mm(v.*i);
        S = S + sqrt(mm(v.^2).*mm(i.^2));
        z = z + exp(1j*angle(mm(v.*e1)./mm(i.*e1)));   % phi_1 of each phase
    end
    kl = find(isfinite(P), 1, 'last');  kf = find(isfinite(P), 1);
    E.logErr = NaN;  E.logLag = NaN;
    E.tScope = (tu([kf kl])' - tref)*1e3;      % P, PF from v_abc, i_abc; outside it from i_d, i_q
    if isempty(c.Rdc) || c.noLog || nargin < 6, kl = []; end
    if ~isempty(kl)
        % The log is first set on i_abc: the lag (within 40 ms) where |i_dq| follows the
        % recorded current best. A few ms off would be several % at a joint in the transient
        lags = (-40:40)*1e-3;  err = inf(size(lags));
        logAt = @(d) interp1(Raw.Id.t, Raw.Id.y + 1j*Raw.Iq.y, tu + d);
        for j = 1:numel(lags)
            x = S./abs(mm(logAt(lags(j))));  x = x(isfinite(x));
            err(j) = std(x)/mean(x);
        end
        [E.logErr, j] = min(err);  E.logLag = lags(j);  idq = logAt(E.logLag);
        % Before / after the i_abc record: the change of the logged current vector from the
        % nearest recorded point, in amplitude and angle (v_abc is steady, |v| constant)
        q = mm(idq);
        for j = 1:2
            if j == 1, k0 = kl;  n = (kl+1:numel(tu))'; else, k0 = kf;  n = (1:kf-1)'; end
            u  = q(n)/q(k0);  ph = angle(z(k0)) - angle(u);          % i_q > 0 leads
            P(n) = P(k0)/cos(angle(z(k0)))*abs(u).*cos(ph);
            S(n) = S(k0)*abs(u);  z(n) = exp(1j*ph);
        end
    end
    P = c.kP*P;  S = c.kP*S;                   % grid-power calibration (PF unchanged)
    vdc = c.kV*gi('Vdc');
    if isempty(c.Rdc), idc = gi('Idc'); else, idc = vdc./c.Rdc(1 + (tu >= 0))'; end   % step at 0
    Pdc = mm(vdc.*idc);
    % Energy stored in the DC-link capacitor and in the boost inductors. Its
    % mean rate over the window is (W(end) - W(start))/window, so that
    % P = P_dc + dW/dt + P_loss holds for the one-cycle means. The signals
    % are smoothed over 1 ms so the switching ripple at the window ends
    % does not count.
    sm = @(x) movmean(x, round(Ng/20));
    W  = zeros(size(tu));
    if ~isempty(c.Cdc), W = W + 0.5*c.Cdc*sm(vdc).^2; end
    if ~isempty(c.Lb)
        i2 = sm(gi('Ia')).^2 + sm(gi('Ib')).^2 + sm(gi('Ic')).^2;
        if ~isempty(kl)
            n = isnan(i2);  iq2 = 1.5*abs(idq).^2;
            i2(n) = iq2(n)*mean(i2(~n))/mean(iq2(~n), 'omitnan');   % no jump at the joints
        end
        W = W + 0.5*c.Lb*i2;
    end
    W  = movmean(W, Ng);                       % one-cycle mean: no 100 Hz ripple at the ends
    Pw = nan(size(tu));
    Pw(nb+1:end-nf) = (W(nb+1+nf:end) - W(1:end-nb-nf))/(K*Tg);
    k = false(size(tu));  k(nb+1:end-nf) = true;   % whole window available
    E.t   = (tu(k) - tref)*1e3;
    E.P   = P(k);   E.S = S(k);  E.Pdc = Pdc(k);  E.Pw = Pw(k);
    E.pf  = P(k)./S(k);
    E.dpf = cos(angle(z(k)));
    E.eta = 100*(Pdc(k) + Pw(k))./P(k);         % overall efficiency
end

function powerFigures(E, ev, xl, tDiv, base, c, transient, T)
    % Efficiency (base + 'Eff') and power factor (base + 'PF'), each as its
    % own figure with a values box below it. transient = true: with the
    % power from C and L and the event lines. T.eff empty: PF only.
    show = E.t >= xl(1) & E.t <= xl(2);
    if ~any(isfinite(E.pf(show)))
        warning('%sEff / PF skipped: no v_abc, i_abc in the window.', base);  return
    end
    sig  = @(y) struct('t',E.t(show), 'y',y(show));
    fs   = [12 13 12 13];                      % ticks, axis labels, legend, box
    off  = 1.25;                               % box below the time-axis label (cm)

    if ~isempty(T.eff)                         % overall efficiency
        lbl = '\eta = P_{dc} / P';
        if transient, lbl = '\eta = (P_{dc} + dW/dt) / P'; end
        [fig, ax, pos] = powerAxes(xl, tDiv, fs);
        fitScale(ax, E.eta(show), 1, 100, '\eta (%)');
        ax.YLabel.FontSize = fs(2);
        plotTrace(ax, sig(E.eta), [0.00 0.30 0.60], '-', lbl, 1.5);
        divLabel(ax, ax.YTick(2) - ax.YTick(1), '%', 'left');
        if transient, eventLines(ax, ev, true); end
        legendAbove(ax, 2 + ~transient, pos, fs(3));
        belowBox(ax, T.eff, off, fs(4));
        exportFig(fig, [base 'Eff'], c.closeFigs);
    end

    % Power factor and displacement factor
    [fig, ax, pos] = powerAxes(xl, tDiv, fs);
    fitScale(ax, [E.pf(show); E.dpf(show)], 1e-3, 1, 'PF');
    ax.YLabel.FontSize = fs(2);
    plotTrace(ax, sig(E.pf),  [0.49 0.18 0.56], '-',  'PF = P / S', 1.5);
    plotTrace(ax, sig(E.dpf), [0.20 0.62 0.20], '--', 'cos\phi_1', 1.5);
    divLabel(ax, ax.YTick(2) - ax.YTick(1), '', 'left');
    if transient, eventLines(ax, ev, true); end
    legendAbove(ax, 2 + ~transient, pos, fs(3));
    belowBox(ax, T.pf, off, fs(4));
    exportFig(fig, [base 'PF'], c.closeFigs);
end

function effPanels(E1, E2, tDiv, file, c, txt)
    % Efficiency before and after the load step (E.t in ms from it) in two panels of one
    % scale, for a test without its own V_dc through the step
    lim = @(E) E.t([find(isfinite(E.eta), 1), find(isfinite(E.eta), 1, 'last')])';
    win = [lim(E1); lim(E2)];
    fs = [12 13 12 13];
    [fig, a0, pos] = powerAxes([0 1], 0.1, fs);  a0.Visible = 'off';   % holds the values box
    T = diff(win, 1, 2)';  gap = 0.03;
    w = (pos(3) - gap)*T/sum(T);  x = [pos(1), pos(1) + w(1) + gap];
    E = {E1, E2};  name = {'Before the step', 'After the step'};
    for k = 1:2
        ax = scopeAx(fig, [x(k) pos(2) w(k) pos(4)], [0 T(k)], tDiv, false, 'div');
        ax.FontSize = fs(1);  ax.XLabel.FontSize = fs(2);
        fitScale(ax, [E1.eta; E2.eta], 1, 100, '\eta (%)');
        ax.YLabel.FontSize = fs(2);
        if k == 2, ax.YTickLabel = [];  ax.YLabel.String = ''; end
        plotTrace(ax, struct('t',E{k}.t - win(k,1), 'y',E{k}.eta), [0.00 0.30 0.60], '-', '', 1.5);
        title(ax, sprintf('%s (%.0f to %.0f ms)', name{k}, win(k,:)), 'FontWeight','normal', 'FontSize',fs(3));
        if k == 1, divLabel(ax, ax.YTick(2) - ax.YTick(1), '%', 'left'); end
    end
    belowBox(a0, txt, 1.25, fs(4));
    exportFig(fig, file, c.closeFigs);
end

function h = md5(file)
    f = fopen(file, 'r');  b = fread(f, Inf, '*uint8');  fclose(f);
    d = java.security.MessageDigest.getInstance('MD5');
    h = sprintf('%02x', typecast(d.digest(b), 'uint8'));
end

function [fig, ax, pos] = powerAxes(xl, tDiv, fs)
    % One oscilloscope-style axes with room for a legend above and a values
    % box below, larger fonts than the other figures
    fig = newFig(11.5);
    pos = [0.14 0.36 0.77 0.46];          % room left for the y-label
    ax = scopeAx(fig, pos, xl, tDiv, false, 'div');
    ax.FontSize = fs(1);
    ax.XLabel.FontSize = fs(2);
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

function [ta, tb, tDiv] = transWindow(ts, tNeed, tFirst, tLast, preDiv)
    % Window of 10 divisions of a 1-2-5 step (ms/div): preDiv divisions
    % before the step ts and enough after it to reach tNeed. If that runs
    % past the data (tLast), the window is moved left so that it ends with
    % the data; it never starts before tFirst. Times in s, tDiv in ms.
    tDiv = niceDiv((tNeed - ts)*1e3/(10 - preDiv));
    while true
        tb = ts + (10 - preDiv)*tDiv/1e3;
        if tb > tLast, tb = tLast; end
        ta = tb - 10*tDiv/1e3;
        if ta >= tFirst - 1e-9 || tDiv <= 1e-3, break, end
        tDiv = niceDiv(tDiv*0.9999/2);         % not enough data before: shorter
    end
    if ta < tFirst
        ta = tFirst;  tDiv = (tb - ta)*1e3/10;
    end
end

function e = shiftEv(ev, ta)
    % Event marks in ms from the window start ta (all >= 0 inside the window)
    off = (ev.ts - ta)*1e3;
    e = ev;
    e.tStepMs    = off;
    e.tSettleMs  = ev.tSettleMs  + off;
    e.tPreMs     = ev.tPreMs     + off;
    e.tPostEndMs = ev.tPostEndMs + off;
    e.tVpkMs     = ev.tVpk*1e3   + off;
end

%% Local functions: figures
function col = colours()
    % Same palette as extract_PI_NormalOperation.m
    col.Va = [0.80 0.58 0.00];  col.Ia = [0.00 0.60 0.70];
    col.Vb = [0.00 0.22 0.60];  col.Ib = [0.93 0.40 0.00];
    col.Vc = [0.72 0.05 0.05];  col.Ic = [0.10 0.55 0.15];
    col.Vdc = [0.00 0.30 0.60];  col.Idc = [0.64 0.08 0.18];
    col.Id  = [0.49 0.18 0.56];  col.Iq  = [0.20 0.62 0.20];
end

function H = steadyFigures(R, H, PF, col, c, base, fftOnly)
    % The six figures of extract_PI_NormalOperation.m for one N-cycle window
    % (fftOnly = true: only the two harmonic spectra)
    tDiv = c.N/c.f0*1e3/10;
    if ~fftOnly

    % 1) Three-phase voltages and currents with the power factor box
    if isfinite(PF.pf) && all(isfinite([R.Va.y; R.Ia.y]))
    [fig, ax] = scopeAxes(12.5, tDiv, true);
    ax.Position = [0.11 0.33 0.80 0.58];
    drawVIabc(ax, R, col);
    addLegend(ax, 6);
    dpf4 = fix(PF.dpf*1e4)/1e4;
    text(ax, 0.5, -0.16, { ...
        sprintf('PF = %.4f (%s)', PF.pf, PF.type), ...
        sprintf('cos\\phi_1 = %.4f (%s),  \\phi_1 = %.4f\\circ', ...
            dpf4, PF.type, rad2deg(PF.phi1))}, 'Units','normalized', ...
        'HorizontalAlignment','center', 'VerticalAlignment','top', ...
        'BackgroundColor','w', 'Margin',6, 'EdgeColor',[0.2 0.2 0.2], 'LineWidth',1, ...
        'FontName','Times New Roman', 'FontSize',15);
    exportFig(fig, [base 'VIabc'], c.closeFigs);
    end

    % 2) DC-link voltage, DC current and dq currents
    groups = {{'Vdc'}, {'Idc'}, {'Id','Iq'}};
    tags   = {{'V_{dc}'}, {'I_{dc}'}, {'i_d','i_q'}};
    ylab   = {'V_{dc} (V)', 'I_{dc} (A)', 'i_{dq} (A)'};
    unit   = {'V', 'A', 'A'};
    file   = {'Vdc', 'Idc', 'Idq'};
    for k = 1:numel(groups)
        [fig, ax] = scopeAxes(6.5, tDiv, false);
        drawGroup(fig, ax, R, groups{k}, tags{k}, ylab{k}, unit{k}, col, [0.45 0.65], 0.15);
        exportFig(fig, [base file{k}], c.closeFigs);
    end
    end

    % 3) Harmonic spectrum of i_abc
    if isfinite(H.Ia.thd)
    [fig, ax] = spectrumAxes(6.5);
    hs = 1:min(c.hShow, numel(H.Ia.h));
    P  = [H.Ia.pct(hs), H.Ib.pct(hs), H.Ic.pct(hs)];
    thd = [H.Ia.thd, H.Ib.thd, H.Ic.thd];       % shown as a small table
    drawSpectrum(fig, ax, hs', P, [col.Ia; col.Ib; col.Ic], {'i_a','i_b','i_c'}, ...
        {'Magnitude', '(% of fundamental)'}, ...
        sprintf('Harmonic order (f_1 = %g Hz)', c.f0), 1:2:hs(end), thd, ...
        @(x, v) sprintf('%.2f(%s)', v, ordinal(x)), c.nMark, c.specY);
    exportFig(fig, [base 'Iabc_FFT'], c.closeFigs);
    end

    % 4) Spectrum of V_dc (bars every fBarDc Hz)
    fb = (0:c.fBarDc:c.fShowDc)';
    Pb = zeros(size(fb));
    Pb(1) = H.Vdc.pct(1);
    for j = 2:numel(fb)
        sel = H.Vdc.f >= fb(j) - c.fBarDc/2 & H.Vdc.f < fb(j) + c.fBarDc/2;
        if j == 2, sel = sel | (H.Vdc.f > 0 & H.Vdc.f < fb(j)); end
        Pb(j) = sqrt(sum(H.Vdc.pct(sel).^2));
    end
    H.Vdc.fBar = fb;  H.Vdc.pctBar = Pb;
    [fig, ax] = spectrumAxes(6.5);
    txt = {sprintf('THD: %.3f%%', H.Vdc.thd), sprintf('V_{dc} (0 Hz): %.1f V', H.Vdc.dc)};
    drawSpectrum(fig, ax, fb, Pb, col.Vdc, {}, ...
        {'Magnitude', '(% of V_{dc})'}, 'Frequency (Hz)', 0:2*c.fBarDc:c.fShowDc, txt, ...
        @(x, v) sprintf('%.2f(%g Hz)', v, x), c.nMark, c.specY, 2*c.f0);
    mark2f0(fig, ax, 2*c.f0, Pb(fb == 2*c.f0), H.Vdc.dc);
    exportFig(fig, [base 'Vdc_FFT'], c.closeFigs);
end

function transientFigures(W, ev, col, xl, tDiv, base, c, split, part)
    % v/i_abc, V_dc, I_dc and i_dq over a window around the step, in the
    % layout of extract_PI_NormalOperation.m (10 x 8 divisions, ms/div).
    % Nothing is written over the traces: the marker lines are explained in
    % the legend above the axes and the values sit in a box below them.
    % split = true: v_abc and i_abc on two panels (long windows, many cycles)

    % 1) Three-phase voltages and currents (when the window holds them)
    if ~strcmp(part, 'dc') && ~isempty(W.Ia.t) && ~isempty(W.Va.t)
    if split
        fig = newFig(15);
        posV = [0.11 0.67 0.80 0.26];  posI = [0.11 0.27 0.80 0.29];
        axV = scopeAx(fig, posV, xl, tDiv, false, 'none');
        drawAbc(axV, W, col, 'V');
        eventLines(axV, ev, false);
        legendAbove(axV, 3, posV);
        ax  = scopeAx(fig, posI, xl, tDiv, false, 'div');
        drawAbc(ax, W, col, 'I');
        eventLines(ax, ev, true);
        legendAbove(ax, 3, posI);
    else
        fig = newFig(13);
        ax  = scopeAx(fig, [0.11 0.33 0.80 0.55], xl, tDiv, true, 'div');
        drawVIabc(ax, W, col);
        eventLines(ax, ev, true);
        addLegend(ax, 5);
    end
    belowBox(ax, ev.txtVI, 0.75, 12);
    exportFig(fig, [base 'VIabc'], c.closeFigs);
    end
    if strcmp(part, 'ac'), return, end

    % 2) DC-link voltage with reference, settling band and peak
    [fig, ax] = transAxes(xl, tDiv);
    drawGroup(fig, ax, W, {'Vdc'}, {'V_{dc}'}, 'V_{dc} (V)', 'V', col, [], 0.03);
    vdcRef(ax, ev, c);
    eventLines(ax, ev, true);
    addLegend(ax, 3);
    belowBox(ax, ev.txtVdc, 0.75, 11);
    exportFig(fig, [base 'Vdc'], c.closeFigs);

    % 3) DC current with the levels before and after
    [fig, ax] = transAxes(xl, tDiv);
    drawGroup(fig, ax, W, {'Idc'}, {'I_{dc}'}, 'I_{dc} (A)', 'A', col, [], 0.03);
    levelLines(ax, [ev.IdcPre ev.IdcPost], 'I_{dc} before / after');
    eventLines(ax, ev, true);
    addLegend(ax, 3);
    belowBox(ax, ev.txtIdc, 0.75, 11);
    exportFig(fig, [base 'Idc'], c.closeFigs);

    % 4) dq currents with the i_d levels before and after
    [fig, ax] = transAxes(xl, tDiv);
    drawGroup(fig, ax, W, {'Id','Iq'}, {'i_d','i_q'}, 'i_{dq} (A)', 'A', col, [], 0.03);
    levelLines(ax, [ev.IdPre ev.IdFin], 'i_d before / after');
    eventLines(ax, ev, true);
    addLegend(ax, 3);
    belowBox(ax, ev.txtIdq, 0.75, 11);
    exportFig(fig, [base 'Idq'], c.closeFigs);
end

function overviewFigure(W, ev, col, xl, tDiv, file, c)
    % Stacked overview of the whole transient on one time axis
    if isempty(W.Ia.t), warning('%s skipped: no i_abc in the window.', file); return, end
    fig = newFig(22);
    pos = {[0.11 0.68 0.80 0.24], [0.11 0.47 0.80 0.17], ...
           [0.11 0.27 0.80 0.17], [0.11 0.07 0.80 0.17]};
    lbl = {'(a)', '(b)', '(c)', '(d)'};
    ax = gobjects(4, 1);
    ax(1) = scopeAx(fig, pos{1}, xl, tDiv, false, 'none');
    drawAbc(ax(1), W, col, 'I');
    eventLines(ax(1), ev, true);
    addLegend(ax(1), 3);
    grp  = {{'Vdc'}, {'Idc'}, {'Id','Iq'}};
    tags = {{'V_{dc}'}, {'I_{dc}'}, {'i_d','i_q'}};
    ylab = {'V_{dc} (V)', 'I_{dc} (A)', 'i_{dq} (A)'};
    unit = {'V', 'A', 'A'};
    for k = 1:3
        mode = 'none';  if k == 3, mode = 'div'; end
        ax(k+1) = scopeAx(fig, pos{k+1}, xl, tDiv, false, mode);
        xf = [];  if k == 3, xf = [0.24 0.40]; end
        drawGroup(fig, ax(k+1), W, grp{k}, tags{k}, ylab{k}, unit{k}, col, xf, 0.03);
        if k == 1, vdcRef(ax(k+1), ev, c); end
        eventLines(ax(k+1), ev, false);
    end
    for k = 1:4                                  % panel letters right of the axes
        text(ax(k), 1.012, 0.5, lbl{k}, 'Units','normalized', ...
            'HorizontalAlignment','left', 'VerticalAlignment','middle', ...
            'FontName','Times New Roman', 'FontSize',11, 'FontWeight','bold');
    end
    exportFig(fig, file, c.closeFigs);
end

function stepVIFigure(Raw, ev, col, c, cyc, tFilt, Hpre, Hpost, file)
    % i_abc over both steady windows, v_abc at least from the window start to one cycle after the step
    % cyc(1) < 0: the capture starts -cyc(1) cycles after the step (no step line)
    if sum(cyc) < 1
        warning('%s skipped: v_abc, i_abc hold less than one cycle after the step.', file);  return
    end
    % Grid voltages and currents, cycle by cycle, around the load step:
    % cyc(1) cycles before and cyc(2) cycles after it, time from the start
    % of the window (no negative times), the step marked by a red line.
    %  (a) v_abc
    %  (b) i_abc with the amplitude of the current vector
    %      |i| = sqrt(2/3 (i_a^2 + i_b^2 + i_c^2)) (= peak of balanced
    %      sinusoidal currents) and the amplitudes before / after the step
    %  (c) RMS of each phase current over every grid cycle, one bar group
    %      under each cycle of (a) and (b) (the PF has its own figure)
    % Thin light traces: logged signals; bold: tFilt centred moving average.
    Tms = 1e3/c.f0;
    nC  = sum(cyc);
    ta  = ev.ts - cyc(1)/c.f0;                 % window start (s)
    win = [0, nC*Tms];                         % ms from the window start
    xs  = cyc(1)*Tms;                          % load step (ms)
    dtq = 1e-2;  pad = tFilt*1e3;
    tq  = (win(1) - pad : dtq : win(2) + pad)';
    in  = tq >= win(1) - 1e-9 & tq <= win(2) + 1e-9;
    nf  = max(1, round(tFilt*1e3/dtq));
    F = struct();  Rw = struct();
    for q = {'Va','Vb','Vc','Ia','Ib','Ic'}
        n = q{1};  r = Raw.(n);
        i = r.t >= ta + tq(1)/1e3 & r.t <= ta + tq(end)/1e3;
        t = (r.t(i) - ta)*1e3;  y = r.y(i);
        F.(n) = movmean(interp1(t, y, tq), nf);   % NaN where the record ends
        w = t >= win(1) & t <= win(2);
        Rw.(n).t = t(w);  Rw.(n).y = y(w);
    end
    env   = sqrt(2/3*(F.Ia.^2 + F.Ib.^2 + F.Ic.^2));
    Ipre  = ampOf(Raw, ev.ts - c.N/c.f0, ev.ts);
    Ipost = ampOf(Raw, ev.tAcPost(1), ev.tAcPost(2));   % last recorded cycles if late
    postName = 'I_{pk} after';
    if ev.acPostLate, postName = 'I_{pk} end'; end
    hasStep = xs >= 0;                         % step inside the window
    late = isfield(ev, 'acLateStart') && ev.acLateStart;
    preName = 'I_{pk} before';
    if late && ~isfinite(Ipre)                 % no i_abc before the step: logged i_d
        Ipre = mean(Raw.Id.y(Raw.Id.t > ev.ts - c.N/c.f0 & Raw.Id.t <= ev.ts));
        preName = 'I_{pk} (log)';
    end
    grey  = [0.30 0.30 0.30];

    fs  = c.stepFont;                          % ticks, axis labels, legends, box
    fig = newFig(22);
    pos = {[0.12 0.785 0.80 0.15], [0.12 0.455 0.80 0.235], [0.12 0.225 0.80 0.15]};

    % (a) grid voltages
    ax = stepAx(fig, pos{1}, win, Tms, false, fs(1));
    d  = niceDiv(peakOf(Rw, {'Va','Vb','Vc'}) / 3.5);
    setScale(ax, 0, d, 'v_{abc} (V)');
    ax.YLabel.FontSize = fs(2);
    for p = 'abc'
        n = ['V' p];
        plotLight(ax, Rw.(n), col.(n));
        plot(ax, tq(in), F.(n)(in), '-', 'Color',col.(n), 'LineWidth',2.2, ...
            'DisplayName',['v_' p]);
    end
    if hasStep, stepLine(ax, xs, true); else, capLine(ax, -xs, true); end
    legendAbove(ax, 4, pos{1}, fs(3));

    % (b) grid currents and their amplitude
    ax = stepAx(fig, pos{2}, win, Tms, false, fs(1));
    d  = niceDiv(max([peakOf(Rw, {'Ia','Ib','Ic'}), max(env(in)), Ipre, Ipost]) / 3.5);
    setScale(ax, 0, d, 'i_{abc} (A)');
    ax.YLabel.FontSize = fs(2);
    for p = 'abc'
        plotLight(ax, Rw.(['I' p]), col.(['I' p]));
    end
    for p = 'abc'
        n = ['I' p];
        plot(ax, tq(in), F.(n)(in), '-', 'Color',col.(n), 'LineWidth',1.3, ...
            'DisplayName',['i_' p]);
    end
    ampName = '\pm|i|  (amplitude)';
    plot(ax, tq(in), env(in), '-', 'Color',[0.1 0.1 0.1], 'LineWidth',1.8, ...
        'DisplayName',ampName);
    plot(ax, tq(in), -env(in), '-', 'Color',[0.1 0.1 0.1], 'LineWidth',1.8, ...
        'HandleVisibility','off');
    if isfinite(Ipre)
    plot(ax, win, Ipre*[1 1], '--', 'Color',grey, 'LineWidth',1, ...
        'DisplayName',sprintf('%s = %.3g A', preName, Ipre));
    end
    plot(ax, win, Ipost*[1 1], ':', 'Color',grey, 'LineWidth',1.4, ...
        'DisplayName',sprintf('%s = %.3g A', postName, Ipost));
    plot(ax, win, -Ipre*[1 1], '--', 'Color',grey, 'LineWidth',1, 'HandleVisibility','off');
    plot(ax, win, -Ipost*[1 1], ':', 'Color',grey, 'LineWidth',1.4, 'HandleVisibility','off');
    if hasStep, stepLine(ax, xs, false); else, capLine(ax, -xs, false); end
    legendAbove(ax, 3, pos{2}, fs(3));

    % (c) RMS current of every grid cycle
    nB = floor(nC + 1e-9);                       % whole cycles (bars)
    Ir = zeros(nB, 3);
    xc = ((1:nB)' - 0.5)*Tms;                    % centre of each cycle (ms)
    for k = 1:nB
        a = ta + (k-1)/c.f0;
        Ir(k,:) = cycleStats(Raw, a, a + 1/c.f0);
    end
    ax = stepAx(fig, pos{3}, win, Tms, true, fs(1));
    top = max([Ir(:); Ipre/sqrt(2); Ipost/sqrt(2)]);
    d = niceDiv(top/3.6);
    hb = bar(ax, xc, Ir, 0.8, 'grouped', 'EdgeColor','none');
    for j = 1:3
        p = 'abc';  p = p(j);
        hb(j).FaceColor = col.(['I' p]);
        hb(j).DisplayName = sprintf('I_{%s,rms}', p);
    end
    plot(ax, win, Ipre/sqrt(2)*[1 1], '--', 'Color',grey, 'LineWidth',1, 'HandleVisibility','off');
    plot(ax, win, Ipost/sqrt(2)*[1 1], ':', 'Color',grey, 'LineWidth',1.4, 'HandleVisibility','off');
    set(ax, 'YLim',[0 4*d], 'YTick',0:d:4*d, 'YColor',[0 0 0]);
    ylabel(ax, 'I_{rms} (A)', 'FontSize',fs(2));
    if hasStep, stepLine(ax, xs, false); else, capLine(ax, -xs, false); end
    if hasStep
        xl = sprintf('Time (ms),  load step at %g ms,  one bar group per grid cycle', xs);
    else
        xl = sprintf('Time (ms) from the start of the i_{abc} capture,  %.3g ms after the load step', -xs);
    end
    xlabel(ax, xl, 'FontSize',fs(2));
    legendAbove(ax, 3, pos{3}, fs(3));

    noteLog = {};
    if late
        noteLog = {'I_{pk} before the step: i_d of the controller log'};
    end
    belowBox(ax, { ...
        strrep(sprintf('%s:  I_{pk} %.3g A \\rightarrow %.3g A (%+.1f %%)', ev.type, Ipre, Ipost, ...
            100*(Ipost - Ipre)/Ipre), 'NaN', '--'), ...
        thdLine(Hpre, Hpost, ev, c), ...
        sprintf('Thin: logged signals,  bold: %g ms moving average', tFilt*1e3), noteLog{:}}, 1.7, fs(4));
    exportFig(fig, file, c.closeFigs);
end

function ax = stepAx(fig, pos, win, Tms, labels, fs)
    % Axes of the step figure: one vertical division per grid cycle
    ax = axes(fig, 'Units','normalized', 'Position',pos);
    ax.Toolbar.Visible = 'off';
    hold(ax, 'on');
    xt = win(1):Tms:win(2) + 1e-9;
    set(ax, 'XLim',win, 'XTick',xt, 'XTickLabel',[], ...
        'Box','on', 'XGrid','on', 'YGrid','on', 'GridColor',[0.15 0.15 0.15], ...
        'GridAlpha',0.25, 'LineWidth',0.6, 'TickLength',[0.008 0.008], ...
        'FontName','Times New Roman', 'FontSize',fs, 'Layer','top');
    if labels
        lb = arrayfun(@(v) sprintf('%g', round(v, 6)), xt, 'UniformOutput', false);
        if numel(xt) > 13, lb(2:2:end) = {''}; end   % many cycles: every other label
        set(ax, 'XTickLabel', lb, 'XTickLabelRotation', 0);
    end
end

function plotLight(ax, s, colour)
    % Logged signal as a thin, light trace (solid colour: EPS-safe)
    step = max(1, floor(numel(s.y)/10000));
    k = 1:step:numel(s.y);
    plot(ax, s.t(k), s.y(k), '-', 'Color',0.4*colour + 0.6, 'LineWidth',0.5, ...
        'HandleVisibility','off');
end

function s = thdLine(Hpre, Hpost, ev, c)
    % THD of i_abc for the box: only the values that were recorded
    th = @(H) [H.Ia.thd, H.Ib.thd, H.Ic.thd];
    f  = @(v) sprintf('%.2f/%.2f/%.2f %%', v);
    pre = th(Hpre);  post = th(Hpost);
    when = sprintf('%d cycles after settling', c.N);
    if ev.acPostLate, when = sprintf('last %d recorded cycles', c.N); end
    if all(isfinite(pre)) && all(isfinite(post))
        s = sprintf('THD i_a/i_b/i_c (%d cycles):  %s \\rightarrow %s', c.N, f(pre), f(post));
    elseif all(isfinite(post))
        s = sprintf('THD i_a/i_b/i_c after the step (%s):  %s', when, f(post));
    elseif all(isfinite(pre))
        s = sprintf('THD i_a/i_b/i_c before the step (%d cycles):  %s', c.N, f(pre));
    else
        s = 'THD i_a/i_b/i_c: no 5 recorded cycles before or after the step';
    end
end

function capLine(ax, dt, inLegend)
    % Left edge of a window that starts after the load step: start of the
    % capture, dt ms after the step (dashed red, not the step itself)
    vis = 'off';  if inLegend, vis = 'on'; end
    plot(ax, [0 0], ax.YLim, '--', 'Color',[0.85 0 0], 'LineWidth',2.4, 'Clipping','off', ...
        'DisplayName',sprintf('Capture start (%.3g ms after the load step)', dt), 'HandleVisibility',vis);
end

function stepLine(ax, x, inLegend)
    vis = 'off';  if inLegend, vis = 'on'; end
    plot(ax, [x x], ax.YLim, '-', 'Color',[0.85 0 0], 'LineWidth',1.6, ...
        'DisplayName','Load step', 'HandleVisibility',vis);
end

function A = ampOf(Raw, a, b)
    % Mean amplitude of the current vector, sqrt(2/3 sum i_k^2), over (a, b]
    i = Raw.Ia.t > a & Raw.Ia.t <= b;
    t = Raw.Ia.t(i);
    s = Raw.Ia.y(i).^2 + interp1(Raw.Ib.t, Raw.Ib.y, t).^2 + interp1(Raw.Ic.t, Raw.Ic.y, t).^2;
    A = mean(sqrt(2/3*s));
end

function Irms = cycleStats(Raw, a, b)
    % RMS of each phase current over one grid cycle (a, b]
    tu = linspace(a, b, 2001)';  tu = tu(2:end);
    Irms = zeros(1, 3);
    for k = 1:3
        p = 'abc';  p = p(k);
        Irms(k) = sqrt(mean(interp1(Raw.(['I' p]).t, Raw.(['I' p]).y, tu).^2));
    end
end

function fig = newFig(height)
    fig = figure('Units','centimeters', 'Position',[2 2 16 height], 'Color','w');
end

function [fig, ax] = scopeAxes(height, tDiv, twoScales)
    % Oscilloscope-style axes of the steady-state figures (time in ms/div)
    fig = newFig(height);
    ax  = scopeAx(fig, [0.11 0.17 0.80 0.75], [0 10*tDiv], tDiv, twoScales, 'div');
end

function [fig, ax] = transAxes(xl, tDiv)
    % Single-scale axes of the transient figures: legend above, values below
    fig = newFig(9.5);
    ax  = scopeAx(fig, [0.11 0.34 0.80 0.56], xl, tDiv, false, 'div');
end

function ax = scopeAx(fig, pos, xl, tDiv, twoScales, xMode)
    % 10 time divisions. xMode: 'div' (ms/div, as in normal operation) or
    % 'none' (stacked panels without a time label)
    ax = axes(fig, 'Units','normalized', 'Position',pos);
    ax.Toolbar.Visible = 'off';
    if twoScales, yyaxis(ax, 'left'); end
    hold(ax, 'on');
    xt = xl(1) + (0:10)*tDiv;
    set(ax, 'XLim',xl, 'XTick',xt, 'XTickLabel',[], ...
        'Box','on', 'XGrid','on', 'YGrid','on', 'GridColor',[0.15 0.15 0.15], ...
        'GridAlpha',0.25, 'LineWidth',0.6, 'TickLength',[0.008 0.008], ...
        'FontName','Times New Roman', 'FontSize',10, 'Layer','top');
    switch xMode
        case 'div'
            xlabel(ax, sprintf('Time (%g ms/div)', tDiv), 'FontSize',11);
    end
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
end

function drawAbc(ax, R, col, q)
    % Three-phase voltages (q = 'V') or currents (q = 'I') on one scale
    n = {[q 'a'], [q 'b'], [q 'c']};
    d = niceDiv(peakOf(R, n) / 3.5);
    if q == 'V'
        setScale(ax, 0, d, 'v_{abc} (V)');  u = 'V';  w = 2.2;
    else
        setScale(ax, 0, d, 'i_{abc} (A)');  u = 'A';  w = 1.0;
    end
    for k = 1:3
        plotTrace(ax, R.(n{k}), col.(n{k}), '-', [lower(q) '_' n{k}(2)], w);
    end
    divLabel(ax, d, u, 'left');
end

function drawGroup(fig, ax, R, g, tags, ylab, unit, col, xFrac, minFrac)
    % minFrac: smallest screen height (8 div) as a fraction of the signal level,
    % 0.15 keeps steady-state ripple from being magnified
    lo = min(cellfun(@(n) min(R.(n).y), g));
    hi = max(cellfun(@(n) max(R.(n).y), g));
    d  = niceDiv(max(hi - lo, minFrac*max(abs([lo hi]))) / 5);
    c0 = round((hi + lo)/2 / d) * d;
    setScale(ax, c0, d, ylab);
    for j = 1:numel(g)
        plotTrace(ax, R.(g{j}), col.(g{j}), '-', tags{j}, 1.3);
    end
    divLabel(ax, d, unit, 'left');
    xl = ax.XLim;
    for j = 1:numel(g)*~isempty(xFrac)
        xt = xl(1) + xFrac(min(j, end))*diff(xl);
        yt = interp1(R.(g{j}).t, R.(g{j}).y, xt);
        if isnan(yt), continue, end
        others = cellfun(@(n) interp1(R.(n).t, R.(n).y, xt), g([1:j-1 j+1:end]));
        up = isempty(others) || yt >= max(others);
        pointTo(fig, ax, xt, yt, up, tags{j}, col.(g{j}));
    end
end

function vdcRef(ax, ev, c)
    % Pre-step V_dc (= reference) and the settling band; peak marked
    xl = ax.XLim;
    plot(ax, xl, ev.Vref*[1 1], '--', 'Color',[0.25 0.25 0.25], 'LineWidth',0.7, ...
        'DisplayName','V_{dc} before the step');
    for s = [-1 1]
        plot(ax, xl, ev.Vref*(1 + s*ev.bandV)*[1 1], ':', 'Color',[0.35 0.35 0.35], ...
            'LineWidth',0.8, 'DisplayName',sprintf('\\pm%g %% band', ev.bandV*100), ...
            'HandleVisibility',onOff(s < 0));
    end
    tp = ev.tVpkMs;
    if tp >= xl(1) && tp <= xl(2)
        plot(ax, tp, ev.Vref + ev.dVpk, 'o', 'Color',[0.85 0 0], 'MarkerSize',5, ...
            'LineWidth',1, 'DisplayName','Peak deviation');
    end
end

function levelLines(ax, v, name)
    % Steady-state levels before and after the step (one legend entry)
    for k = 1:numel(v)
        plot(ax, ax.XLim, v(k)*[1 1], '--', 'Color',[0.3 0.3 0.3], 'LineWidth',0.6, ...
            'DisplayName',name, 'HandleVisibility',onOff(k == 1));
    end
end

function eventLines(ax, ev, inLegend)
    % Load step (solid red), settled (dashed red), limits of the N-cycle
    % windows before / after (dotted grey). inLegend: list them in the legend.
    red = [0.85 0 0];
    yl = ax.YLim;  xl = ax.XLim;
    inX = @(x) x >= xl(1) && x <= xl(2);
    if inX(ev.tStepMs)
    plot(ax, ev.tStepMs*[1 1], yl, '-', 'Color',red, 'LineWidth',1.3, ...
        'DisplayName','Load step', 'HandleVisibility',onOff(inLegend));
    end
    if inX(ev.tSettleMs)
        plot(ax, ev.tSettleMs*[1 1], yl, '--', 'Color',red, 'LineWidth',0.9, ...
            'DisplayName',settledName(ev), ...
            'HandleVisibility',onOff(inLegend));
    end
    first = true;
    for x = [ev.tPreMs ev.tPostEndMs]
        if inX(x)
            plot(ax, [x x], yl, ':', 'Color',[0.25 0.25 0.25], 'LineWidth',0.9, ...
                'DisplayName',sprintf('%d-cycle windows', ev.N), ...
                'HandleVisibility',onOff(inLegend && first));
            first = false;
        end
    end
    ax.YLim = yl;
end

function s = settledName(ev)
    if ev.settled
        s = sprintf('Settled (t_s = %.0f ms)', ev.tSettleMs - ev.tStepMs);
    else
        s = sprintf('Not settled: last %d cycles', ev.N);
    end
end

function s = onOff(tf)
    if tf, s = 'on'; else, s = 'off'; end
end

function lg = addLegend(ax, nCol, fs)
    % Legend above the axes (as in extract_PI_NormalOperation.m), never on
    % the traces; entries in reading order (row by row)
    if nargin < 3, fs = 10; end
    lg = legend(ax, 'Location','northoutside', 'NumColumns',nCol, 'Box','off', ...
        'FontSize',fs, 'AutoUpdate','off', 'Orientation','horizontal');
end

function legendAbove(ax, nCol, pos, fs)
    % Legend just above axes that keep the position pos (stacked panels)
    if nargin < 4, fs = 10; end
    lg = addLegend(ax, nCol, fs);
    drawnow;
    lg.Location = 'none';
    ax.Position = pos;
    lg.Position(1:2) = [pos(1) + (pos(3) - lg.Position(3))/2, pos(2) + pos(4) + 0.003];
end

function belowBox(ax, txt, offCm, fs)
    % Values box offCm below the axes, under the time-axis label (style of
    % the PF box), so it never covers traces, labels or the legend
    drawnow;                                     % final axes size (after the legend)
    fig = ancestor(ax, 'figure');
    hCm = ax.Position(4) * fig.Position(4);      % axes height (cm)
    h = text(ax, 0.5, -offCm/hCm, txt, 'Units','normalized', ...
        'HorizontalAlignment','center', 'VerticalAlignment','top', ...
        'BackgroundColor','w', 'Margin',4, 'EdgeColor',[0.2 0.2 0.2], 'LineWidth',1, ...
        'FontName','Times New Roman', 'FontSize',fs);
    % A box with more lines than the figure has room for: the figure grows
    % at the bottom (all axes keep their size and move up), nothing is clipped
    drawnow;
    bot = (ax.Position(2) + h.Extent(2)*ax.Position(4))*fig.Position(4) - 0.15;   % cm
    if bot < 0
        A = [findall(fig, 'Type','axes'); findall(fig, 'Type','legend')];  u = get(A, 'Units');
        set(A, 'Units','centimeters');
        fig.Position(4) = fig.Position(4) - bot;
        for a = A', a.Position(2) = a.Position(2) - bot; end
        set(A, {'Units'}, cellstr(u));
    end
end

function exportFig(fig, base, closeIt)
    % Vector export of one figure as PDF (pdfLaTeX) and EPS (latex/journals)
    exportgraphics(fig, [base '.pdf'], 'ContentType','vector');
    exportgraphics(fig, [base '.eps'], 'ContentType','vector');
    if closeIt, close(fig); end
end

function [fig, ax] = spectrumAxes(height)
    fig = newFig(height);
    ax  = axes(fig, 'Units','normalized', 'Position',[0.11 0.19 0.80 0.75]);
end

function drawSpectrum(fig, ax, x, P, colours, names, ylab, xlab, xt, txt, fmt, nMark, yTop, skip)
    % Bar spectrum in the style of Figure 2.6. P is numel(x) x nSeries (in %).
    hold(ax, 'on');
    x  = x(:);
    dx = x(2) - x(1);
    nS = size(P,2);
    w  = min(0.6, 0.8/nS)*dx;
    dense = numel(x) > 60;
    b  = gobjects(nS, 1);
    for j = 1:nS
        if dense
            b(j) = bar(ax, x, P(:,j), 1, 'FaceColor',colours(j,:), ...
                'EdgeColor',colours(j,:), 'LineWidth',1.8);
        else
            b(j) = bar(ax, x + (j - (nS+1)/2)*w, P(:,j), w/dx, ...
                'FaceColor',colours(j,:), 'EdgeColor','none');
        end
        if j <= numel(names), b(j).DisplayName = names{j}; end
    end
    harm = max(P, [], 2);
    harm(1) = 0;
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
    if nS > 1
        lg = legend(b, 'NumColumns',nS, 'Box','off', 'FontSize',10, 'Location','north');
        drawnow;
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
        if ly - yt < 0.12*yTop, ly = yt; end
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

function setScale(ax, c0, d, label)
    % 8 vertical divisions around c0, value printed every second division
    t  = c0 + (-4:4)*d;
    lb = arrayfun(@(v) sprintf('%g', round(v, 10)), t, 'UniformOutput', false);
    lb(2:2:end) = {''};
    set(ax, 'YLim',t([1 end]), 'YTick',t, 'YTickLabel',lb, 'YColor',[0 0 0]);
    ylabel(ax, label, 'FontSize',11);
end

function plotTrace(ax, s, colour, style, name, width)
    step = max(1, floor(numel(s.y)/10000));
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
