% Load-variation test of IOPC_MPC_Lab_AB: detects every load step (load increase =
% overloading, load decrease = underloading) and exports, for each step:
%
%   1) Steady state BEFORE the step: the last N grid cycles before the step,
%      all six figures of extract_SolM2PC_NormalOperation.m
%   2) FULL transient: from N cycles before the step to the end of the
%      N steady-state cycles after the system has settled again
%   3) ZOOM on the step instant (zoomCyc cycles before / after)
%   4) STEP v/i figure: stepCyc(1) grid cycles before and stepCyc(2) cycles
%      after the step, v_abc, i_abc with the current amplitude |i| against
%      its values before and after the step, and the RMS current of every cycle
%   5) Steady state AFTER the step: the first N grid cycles once V_dc and i_d
%      have settled again, harmonic spectra (i_abc and V_dc) only
%   6) EFFICIENCY and POWER FACTOR curves (one-cycle sliding window) for the
%      N cycles before the step, the zoom on the step, the full transient
%      and the N cycles after it
%
% plus a stacked overview figure (i_abc, V_dc, I_dc, i_dq), a LaTeX table and
% a .mat file. Colours, fonts and the oscilloscope layout are those of
% extract_SolM2PC_NormalOperation.m, so all thesis figures share one style.
%
% Every step, load decrease or load increase, is treated with the same
% criteria: same detector, same settling bands, same window lengths before
% and after the step (also for the V_dc spectrum), same figures and table.
%
% Requires these signals to be logged in the model (exact names):
%   Vdc Idc Id Iq Va Vb Vc Ia Ib Ic
% and "Limit data points to last" unticked for all of them.
%
% Output (folder outDir), each figure as .pdf and .eps (vector). With
% nameMode = 'type' (default) a load decrease is written as SolM2PC_LS1_* and a
% load increase as SolM2PC_LS2_* (the names used in the thesis; a second step of
% the same kind gets SolM2PC_LS1b_*, SolM2PC_LS1c_*, ...). With nameMode = 'order'
% the steps are numbered SolM2PC_LS1_*, SolM2PC_LS2_*, ... in time order.
%   SolM2PC_LSk_Pre_*      VIabc, Vdc, Idc, Idq, Iabc_FFT, Vdc_FFT, Eff, PF (before)
%   SolM2PC_LSk_Full_*     VIabc, Vdc, Idc, Idq, Eff, PF           (whole transient)
%   SolM2PC_LSk_Zoom_*     VIabc, Vdc, Idc, Idq, Eff, PF           (around the step)
%   SolM2PC_LSk_Step_VIabc v_abc, i_abc + |i|, per-cycle I_rms and PF (stepCyc)
%   SolM2PC_LSk_Post_*     Iabc_FFT, Vdc_FFT, Eff, PF               (after settling)
%   SolM2PC_LSk_Overview   i_abc, V_dc, I_dc, i_dq stacked (whole transient)
%   SolM2PC_LSk_Table.tex  before/after values and transient indices (booktabs)
%   SolM2PC_LoadVariation.mat  all results
%
% Load-step detection: a load step is a jump of the load conductance
% G = I_dc/V_dc. Its one-cycle (20 ms) trailing mean removes the
% 50 Hz-multiple ripple and, unlike I_dc alone, does not move when V_dc
% swings during the transient, so the recovery of V_dc after one step is
% never taken for a new step. A relative change of G within one grid cycle
% larger than stepMin marks a step: G up = load increase (overloading),
% G down = load decrease (underloading). The step instant is found by
% extrapolating the rise of that mean back to its start (exact for an ideal
% step). Any number of steps of either kind is found in one run; set
% tStepUser to give the step times by hand instead.
%
% Settling: V_dc is settled when its one-cycle (centred) mean stays within
% +/- bandVdc of the pre-step value for settleCyc cycles (the outer PI voltage
% loop has integral action, so V_dc returns to its reference). i_d is
% settled when its one-cycle mean stays within +/- bandId * |delta i_d| of
% its new value. Both bands have a floor (bandFloor): a band narrower than the
% residual ripple of the one-cycle mean could never be met, so it is widened
% to the next 1-2-5 multiple of its nominal value, and the band actually
% used is shown on the figures and in the table. The "after" window starts
% when both have settled. The
% search stops at the next load step: a step that has not settled by then
% is reported with a NaN settling time and a warning, and its "after"
% window is the last N cycles before the next step.
%
% Efficiency and power factor curves: every point is computed over the last
% grid cycle (one-cycle trailing window, like a power analyser):
%   P    = mean(v_a i_a + v_b i_b + v_c i_c)          grid active power
%   S    = sum_k V_rms,k I_rms,k                      apparent power
%   PF   = P/S,  cos(phi_1) from the 50 Hz components of v and i
%   eta  = (P_dc + dW/dt)/P                           overall efficiency
%          P_dc = mean(V_dc I_dc) is the load power and W = W_C + W_L the
%          energy stored in the DC-link capacitor, W_C = C_dc V_dc^2/2, and
%          in the boost inductors, W_L = L_b (i_a^2 + i_b^2 + i_c^2)/2.
%          Energy balance: P = P_dc + dW/dt + P_loss, so eta = 1 - P_loss/P
%          stays below 100 %. In steady state dW/dt = 0 and eta = P_dc/P.
%          (P_dc/P alone is not an efficiency during a transient: after a
%          load increase the capacitor releases energy and P_dc/P > 100 %.)
% In the first cycle after the step the window holds currents of two
% amplitudes, so the PF there also reflects that non-stationarity.
%
% Time axes: every figure starts at the beginning of its window (t = 0, no
% negative times). The transient figures show a short interval before the
% step (preDiv divisions), mark the step with a red line and end with the
% data, so no empty area is left on the right.

%% Settings
mdl    = 'IOPC_MPC_Lab_AB';
names  = {'Vdc','Idc','Id','Iq','Va','Vb','Vc','Ia','Ib','Ic'};
f0     = 50;           % grid frequency (Hz)
N      = 5;            % cycles in the steady-state windows before / after
tStop  = [];           % simulation stop time (s); [] = the Stop Time set in the
                       % model. Must leave at least the settling time +
                       % settleCyc cycles (and N cycles) after the last step
tIgnore   = 0.2;       % start-up interval ignored by the detector (s). Every step
                       % must come at least N cycles after it
tStepUser = [];        % [] = automatic detection, or step times (s), e.g. 5 or [4 6]
stepMin   = 0.05;      % detector threshold: relative change of the one-cycle mean
                       % load conductance I_dc/V_dc within one grid cycle (5 %)
bandVdc   = 0.001;     % V_dc settling band: +/- 0.1 % of the pre-step V_dc
                       % (checked on the one-cycle mean, so the ripple does not count)
bandId    = 0.01;      % i_d settling band: +/- 1 % of the i_d step
bandFloor = 1.5;       % band floor: each band must be at least bandFloor x half the
                       % pk-pk residual ripple of the one-cycle mean before the step;
                       % if not, it is widened along the 1-2-5 series (1 %, 2 %, 5 %, ...)
settleCyc = 10;        % cycles the signals must stay in their band to be "settled"
zoomCyc   = [1 4];     % zoom window: grid cycles before / after the step
preDiv    = 1;         % full transient: divisions (of 10) shown before the step
stepCyc   = [2 10];    % Step_VIabc: grid cycles shown before / after the step
tFilt     = 0.5e-3;    % Step_VIabc: moving-average length of the bold traces (s)
stepFont  = [13 14 13 12]; % Step_VIabc font sizes: ticks, axis labels, legends, box
reuseSim  = true;      % true: reuse outLV from the workspace if the model and
                       % the stop time are unchanged (clear outLV to force a new run)
Cdc       = 220e-6;    % DC-link capacitance of the model (F), Table 2.2
Lb        = 0.0095;    % boost inductance of the model (H), Table 2.2 (stored
                       % energy in the efficiency; [] for Cdc or Lb = term left out)
outDir    = 'SolM2PC_LoadVariation';
prefix    = 'SolM2PC_LS';
nameMode  = 'type';    % 'type' : load decrease -> SolM2PC_LS1_*, load increase -> SolM2PC_LS2_*
                       % 'order': SolM2PC_LS1_*, SolM2PC_LS2_*, ... in time order
typeNo    = struct('decrease',1, 'increase',2);   % numbers used by nameMode 'type'
closeFigs = true;      % close each figure after export (many figures)

% Harmonic analysis settings (as in extract_SolM2PC_NormalOperation.m)
hTHD    = 50;          % i_abc: highest harmonic order in the THD
hShow   = 19;          % i_abc: harmonic orders shown
Tdc     = 0.5;         % V_dc : FFT window (s), the same length before and after
                       %        the step (shortened to the steady data available
                       %        on both sides, at least N cycles)
fTHDdc  = hTHD*f0;     % V_dc : highest frequency in the THD (Hz)
fShowDc = 1000;        % V_dc : frequency range shown (Hz)
fBarDc  = 50;          % V_dc : width of one bar (Hz), root-sum-square of the bins
nMark   = 2;           % dominant components marked with arrows
specY   = [];          % y-limit of the spectra in %, [] = automatic

c = struct('f0',f0, 'N',N, 'hTHD',hTHD, 'hShow',hShow, 'fTHDdc',fTHDdc, ...
    'fShowDc',fShowDc, 'fBarDc',fBarDc, 'nMark',nMark, 'specY',specY, ...
    'bandVdc',bandVdc, 'bandId',bandId, 'closeFigs',closeFigs, 'stepFont',stepFont, ...
    'Cdc',Cdc, 'Lb',Lb);
Tg = 1/f0;

%% Simulation
load_system(mdl);
if isempty(tStop)
    tStop = str2double(get_param(mdl, 'StopTime'));   % stop time of the model
end
% A stored simulation is reused only if the model has not been saved or
% edited since, and the stop time is the same
simKey = sprintf('%s | %s | %g', mdl, get_param(mdl, 'LastModifiedDate'), tStop);
if reuseSim && exist('outLV', 'var') && exist('outLVkey', 'var') && ...
        strcmp(outLVkey, simKey) && strcmp(get_param(mdl, 'Dirty'), 'off')
    fprintf('Reusing outLV from the workspace (clear outLV to simulate again).\n');
else
    fprintf('Simulating %s up to %g s ...\n', mdl, tStop);
    outLV = sim(mdl, 'StopTime', num2str(tStop), 'ReturnWorkspaceOutputs', 'on');
    outLVkey = simKey;
end

logged = outLV.logsout.getElementNames;
count  = cellfun(@(n) sum(strcmp(logged, n)), names);
if any(count ~= 1)
    error('Check logging. Missing: [%s]  Duplicated: [%s]', ...
        strjoin(names(count == 0), ' '), strjoin(names(count > 1), ' '));
end

% Raw signals (only from just before tIgnore on, to save memory)
Raw = struct();  tBeg = -inf;  tEnd = inf;
for k = 1:numel(names)
    n  = names{k};
    ts = outLV.logsout.get(n).Values;
    t  = ts.Time(:);
    d  = double(squeeze(ts.Data));  d = d(:);
    [t, iu] = unique(t, 'last');  d = d(iu);
    if t(1) > tIgnore + 1e-3
        error(['%s starts at %.4f s, after tIgnore (%.4f s). ' ...
            'Untick "Limit data points to last" for this signal.'], n, t(1), tIgnore);
    end
    keep = t >= tIgnore - 2*Tg;
    Raw.(n).t = t(keep);  Raw.(n).y = d(keep);
    tBeg = max(tBeg, Raw.(n).t(1));  tEnd = min(tEnd, Raw.(n).t(end));
end
clear ts t d iu keep

%% Load-step detection
Ng  = 2000;                                    % grid points per cycle (10 us)
dtu = Tg/Ng;
tg  = (ceil(tBeg/dtu)*dtu : dtu : tEnd)';
U   = struct();
for n = {'Vdc','Idc','Id','Iq'}
    U.(n{1}) = interp1(Raw.(n{1}).t, Raw.(n{1}).y, tg);
end
% One-cycle trailing mean of the load conductance G = I_dc/V_dc and its
% relative change over one grid cycle
Gtr = movmean(U.Idc, [Ng-1 0]) ./ movmean(U.Vdc, [Ng-1 0]);
rel = nan(size(tg));
rel(Ng+1:end) = (Gtr(Ng+1:end) - Gtr(1:end-Ng)) ./ abs(Gtr(1:end-Ng));
relAll = rel;                                 % kept for the error message
rel(tg < tIgnore + Tg) = NaN;
nT  = numel(tg);

tSteps = [];  dirs = [];
if isempty(tStepUser)
    k0 = find(tg >= tIgnore + N*Tg, 1);        % N steady cycles needed before a step
    while ~isempty(k0) && k0 <= nT
        k = find(abs(rel(k0:end)) > stepMin, 1);
        if isempty(k), break, end
        k  = k0 - 1 + k;
        [~, j] = max(abs(rel(k:min(k + Ng, nT))));
        kp = k + j - 1;                        % largest change within one cycle
        g0 = Gtr(k - Ng);                      % trailing mean before the step
        dev = (Gtr(k - Ng:kp) - g0) / (Gtr(kp) - g0);   % 0 -> 1 across the step
        t10 = tg(k - Ng - 1 + find(dev >= 0.1, 1));
        t50 = tg(k - Ng - 1 + find(dev >= 0.5, 1));
        tSteps(end+1) = max(t10 - 0.25*(t50 - t10), tg(k - Ng)); %#ok<SAGROW>
        dirs(end+1)   = sign(Gtr(kp) - g0);                      %#ok<SAGROW>
        % Dead time: until the one-cycle change has died out, plus one cycle
        q = find(abs(rel(kp:end)) <= stepMin, 1);
        if isempty(q), break, end
        k0 = kp + q - 1 + Ng;
    end
else
    for s = sort(tStepUser(:))'
        ka = find(tg <= s, 1, 'last');         % trailing cycle ending at the step
        kb = find(tg >= s + 1.5*Tg, 1);        % a full cycle after the step
        if isempty(ka) || isempty(kb)
            error('tStepUser = %.4f s is outside the logged data.', s);
        end
        tSteps(end+1) = s;                     %#ok<SAGROW>
        dirs(end+1)   = sign(Gtr(kb) - Gtr(ka));   %#ok<SAGROW>
    end
end
if isempty(tSteps)
    kEarly = find(abs(relAll) > stepMin & tg >= tg(1) + Tg & tg < tIgnore + N*Tg, 1, 'last');
    if ~isempty(kEarly)
        error(['No load step found after %.3f s, but the load changes at about ' ...
            '%.3f s, inside the start-up interval or less than %d cycles after it. ' ...
            'Make tIgnore smaller (now %.3f s) or move the load step later.'], ...
            tIgnore + N*Tg, tg(kEarly) - Tg, N, tIgnore);
    end
    error(['No load step found between %.3f s and the end of the data (%.3f s) ' ...
        '(threshold: %g %% change of the one-cycle mean of I_dc/V_dc). Check the ' ...
        'load step time and the stop time, or set tStepUser.'], ...
        tIgnore + N*Tg, tEnd, 100*stepMin);
end
fprintf('%d load step(s) detected at t = %s s\n', numel(tSteps), ...
    strjoin(arrayfun(@(x) sprintf('%.4f', x), tSteps, 'UniformOutput', false), ', '));

%% Settling and transient indices of every step (same criteria for all)
Vce  = movmean(U.Vdc, Ng);                     % centred one-cycle means
Idce = movmean(U.Id, Ng);
Iqce = movmean(U.Iq, Ng);
holdN = round(settleCyc*Ng);
rawMean = @(n, a, b) mean(Raw.(n).y(Raw.(n).t > a & Raw.(n).t <= b));

EV = struct([]);
tSteady = tIgnore;                             % steady data start before the next step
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
    ev.IdFin = mean(Idce(kSv:min(kSv + holdN, kEnd)));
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

    if isempty(EV), EV = ev; else, EV(e) = ev; end
    tSteady = ev.tPost(1);
end
clear U Gtr rel Vce Idce Iqce tg out r seg

%% Analysis and figures for every step
if ~exist(outDir, 'dir'), mkdir(outDir); end
col = colours();
cyc = @(T) max(N, floor(T*f0 + 1e-6))/f0;     % whole cycles, at least N
RES = struct([]);
nKind = struct('decrease',0, 'increase',0);
for e = 1:numel(EV)
    ev = EV(e);
    nKind.(ev.kind) = nKind.(ev.kind) + 1;
    switch nameMode
        case 'type'                            % SolM2PC_LS1 = decrease, SolM2PC_LS2 = increase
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
    [Hpre,  PFpre,  Mpre]  = steadyAnalysis(Rpre,  RdcPre,  c);
    [Hpost, PFpost, Mpost] = steadyAnalysis(Rpost, RdcPost, c);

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

    % Efficiency and PF curves over the whole transient (also for the table)
    Ef = powerCurves(Raw, taF, tbF, taF, c);
    tr = Ef.t >= evF.tStepMs & Ef.t <= evF.tStepMs + max(ev.tSettleMs, 1e3*Tg);
    ev.pfMin   = min(Ef.pf(tr));                 % step -> settled (>= 1 cycle)
    ev.dpfMin  = min(Ef.dpf(tr));
    ev.etaRange = [min(Ef.eta(tr)), max(Ef.eta(tr))];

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
    ev.txtEff = { ...
        sprintf('\\eta (before \\rightarrow after):  %.2f %% \\rightarrow %.2f %%', Mpre.eta, Mpost.eta), ...
        sprintf('Step to settled:  \\eta = %.2f ... %.2f %%', ev.etaRange), ...
        'One-cycle (20 ms) trailing window,  W = W_C + W_L (stored energy)'};
    ev.txtPF = { ...
        sprintf('PF: %.4f \\rightarrow %.4f,    cos\\phi_1: %.4f \\rightarrow %.4f', ...
            PFpre.pf, PFpost.pf, fix(PFpre.dpf*1e4)/1e4, fix(PFpost.dpf*1e4)/1e4), ...
        sprintf('Step to settled:  min PF = %.4f,   min cos\\phi_1 = %.4f', ev.pfMin, ev.dpfMin), ...
        'One-cycle (20 ms) trailing window'};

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
    fprintf('           eta %.2f .. %.2f %%, min PF = %.4f, min cos(phi1) = %.5f\n', ...
        ev.etaRange, ev.pfMin, ev.dpfMin);
    fprintf('           windows: before %.4f-%.4f s, after %.4f-%.4f s, V_dc FFT %.3f s\n', ...
        ev.ts - N*Tg, ev.ts, ev.tPost, TdcW);

    % Steady-state figures: all before the step, spectra only after it
    Hpre  = steadyFigures(Rpre,  Hpre,  PFpre,  col, c, [base 'Pre_'], false);
    Hpost = steadyFigures(Rpost, Hpost, PFpost, col, c, [base 'Post_'], true);

    % Efficiency and PF: N cycles before, N cycles after (steady state)
    tDivS = N*Tg*1e3/10;
    E = powerCurves(Raw, ev.ts - N*Tg, ev.ts, ev.ts - N*Tg, c);
    powerFigures(E, [], [0 10*tDivS], tDivS, [base 'Pre_'], c, false, ...
        steadyPowText(Mpre, PFpre, N));
    E = powerCurves(Raw, ev.tPost(1), ev.tPost(2), ev.tPost(1), c);
    powerFigures(E, [], [0 10*tDivS], tDivS, [base 'Post_'], c, false, ...
        steadyPowText(Mpost, PFpost, N));

    % Full transient and zoom (time from the window start, step = red line)
    evF = shiftEv(ev, taF);  evZ = shiftEv(ev, taZ);   % with all texts now
    xlF = [0, 10*tDivF];
    Wf = cutWin(Raw, names, taF, tbF, taF);
    transientFigures(Wf, evF, col, xlF, tDivF, [base 'Full_'], c, true);
    overviewFigure(Wf, evF, col, xlF, tDivF, [base 'Overview'], c);
    powerFigures(Ef, evF, xlF, tDivF, [base 'Full_'], c, true, ...
        struct('eff',{ev.txtEff}, 'pf',{ev.txtPF}));

    xlZ = [0, 10*tDivZ];
    Wz = cutWin(Raw, names, taZ, tbZ, taZ);
    transientFigures(Wz, evZ, col, xlZ, tDivZ, [base 'Zoom_'], c, false);
    Ez = powerCurves(Raw, taZ, tbZ, taZ, c);
    powerFigures(Ez, evZ, xlZ, tDivZ, [base 'Zoom_'], c, true, ...
        struct('eff',{ev.txtEff}, 'pf',{ev.txtPF}));

    stepVIFigure(Raw, ev, col, c, stepCyc, tFilt, Hpre, Hpost, [base 'Step_VIabc']);

    writeTable([base 'Table.tex'], ev, Hpre, Hpost, PFpre, PFpost, Mpre, Mpost, c);

    res = struct('ev',ev, 'Rpre',Rpre, 'RdcPre',RdcPre, 'Rpost',Rpost, ...
        'RdcPost',RdcPost, 'Hpre',Hpre, 'Hpost',Hpost, 'PFpre',PFpre, ...
        'PFpost',PFpost, 'Mpre',Mpre, 'Mpost',Mpost, 'Wfull',Wf, 'Wzoom',Wz, ...
        'Efull',Ef, 'Ezoom',Ez);
    if isempty(RES), RES = res; else, RES(e) = res; end
end
EV = [RES.ev];                                 % events with all fields
save(fullfile(outDir, 'SolM2PC_LoadVariation.mat'), 'EV', 'RES', 'c', 'zoomCyc', ...
    'settleCyc', 'stepMin', 'tIgnore');
fprintf('\nFigures, tables and SolM2PC_LoadVariation.mat written to %s\n', outDir);

%% Local functions: detection and analysis
function k = firstSettled(o, h)
    % First index k with o(k:k+h) all false (signal inside its band)
    o = o(:);  n = numel(o);
    if n <= h, k = []; return, end
    cs = cumsum([0; double(o)]);
    kk = (1:n-h)';
    k  = find(cs(kk + h + 1) - cs(kk) == 0, 1);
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
    % Same harmonic and power-factor analysis as extract_SolM2PC_NormalOperation.m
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
    fprintf(fid, '%% Generated by extract_SolM2PC_LoadVariation.m (needs \\usepackage{booktabs})\n');
    fprintf(fid, '%% Load step at t = %.4f s: %s\n', ev.ts, ev.type);
    if ~ev.settled
        fprintf(fid, '%% NOT SETTLED before %.4f s: "after" = last %d cycles before it\n', ...
            ev.tLim, c.N);
    end
    fprintf(fid, '\\begin{tabular}{l c r r}\n\\toprule\n');
    fprintf(fid, ['\\textbf{Parameter} & \\textbf{Symbol} & \\textbf{Before the Step} & ' ...
        '\\textbf{After the Step} \\\\\n\\midrule\n']);
    row = @(name, sym, fmt, a, b) fprintf(fid, ['%s & %s & ' fmt ' & ' fmt ' \\\\\n'], ...
        name, sym, a, b);
    row('Output Power (W)',                    '$P_{dc}$',     '%.1f', Mpre.Pdc, Mpost.Pdc);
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
    one('Maximum Deviation (V)', '$V_{dc}$', ...
        sprintf('$%+.2f$ ($%+.2f$~\\%%)', ev.dVpk, ev.dVpkPct));
    one('Time of Maximum Deviation (ms)', '$V_{dc}$', sprintf('%.1f', ev.tVpk*1e3));
    one(sprintf('Settling Time, $\\pm%g$~\\%% (ms)', ev.bandV*100), '$V_{dc}$', ...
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

function E = powerCurves(Raw, ta, tb, tref, c)
    % Efficiency and power factor on [ta, tb] (s), every point computed over
    % the last grid cycle (trailing window). Time E.t in ms from tref.
    Tg = 1/c.f0;  Ng = 2000;
    tb = min([tb, Raw.Vdc.t(end), Raw.Idc.t(end), Raw.Ia.t(end), Raw.Va.t(end)]);
    tu = (ta - Tg : Tg/Ng : tb)';
    gi = @(n) interp1(Raw.(n).t, Raw.(n).y, tu, 'linear', 'extrap');
    mm = @(x) movmean(x, [Ng-1 0]);
    e1 = exp(-1j*2*pi*c.f0*tu);
    P = 0;  S = 0;  z = 0;
    for p = 'abc'
        v = gi(['V' p]);  i = gi(['I' p]);
        P = P + mm(v.*i);
        S = S + sqrt(mm(v.^2).*mm(i.^2));
        z = z + exp(1j*angle(mm(v.*e1)./mm(i.*e1)));   % phi_1 of each phase
    end
    vdc = gi('Vdc');
    Pdc = mm(vdc.*gi('Idc'));
    % Energy stored in the DC-link capacitor and in the boost inductors. Its
    % mean rate over the window is (W(t) - W(t - Tg))/Tg, so that
    % P = P_dc + dW/dt + P_loss holds for the one-cycle means. The signals
    % are smoothed over 1 ms so the switching ripple at the window ends
    % does not count.
    sm = @(x) movmean(x, round(Ng/20));
    W  = zeros(size(tu));
    if ~isempty(c.Cdc), W = W + 0.5*c.Cdc*sm(vdc).^2; end
    if ~isempty(c.Lb)
        W = W + 0.5*c.Lb*(sm(gi('Ia')).^2 + sm(gi('Ib')).^2 + sm(gi('Ic')).^2);
    end
    Pw = [nan(Ng,1); (W(Ng+1:end) - W(1:end-Ng))/Tg];
    k = tu >= ta - 1e-12;                       % full trailing cycle available
    E.t   = (tu(k) - tref)*1e3;
    E.P   = P(k);   E.S = S(k);  E.Pdc = Pdc(k);  E.Pw = Pw(k);
    E.pf  = P(k)./S(k);
    E.dpf = cos(angle(z(k)));
    E.eta = 100*(Pdc(k) + Pw(k))./P(k);         % overall efficiency
end

function powerFigures(E, ev, xl, tDiv, base, c, transient, T)
    % Efficiency (base + 'Eff') and power factor (base + 'PF'), each as its
    % own figure with a values box below it. transient = true: time from the
    % load step, eta_conv and the event lines are drawn.
    show = E.t >= xl(1) & E.t <= xl(2);
    sig  = @(y) struct('t',E.t(show), 'y',y(show));
    fs   = [12 13 12 13];                      % ticks, axis labels, legend, box
    off  = 1.25;                               % box below the time-axis label (cm)

    % Overall efficiency
    [fig, ax, pos] = powerAxes(xl, tDiv, fs);
    fitScale(ax, E.eta(show), 1, [], '\eta (%)');
    ax.YLabel.FontSize = fs(2);
    lbl = '\eta = P_{dc} / P';
    if transient, lbl = '\eta = (P_{dc} + dW/dt) / P'; end
    plotTrace(ax, sig(E.eta), [0.00 0.30 0.60], '-', lbl, 1.5);
    divLabel(ax, ax.YTick(2) - ax.YTick(1), '%', 'left');
    if transient, eventLines(ax, ev, true); end
    legendAbove(ax, 2 + ~transient, pos, fs(3));
    belowBox(ax, T.eff, off, fs(4));
    exportFig(fig, [base 'Eff'], c.closeFigs);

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
    % Same palette as extract_SolM2PC_NormalOperation.m
    col.Va = [0.80 0.58 0.00];  col.Ia = [0.00 0.60 0.70];
    col.Vb = [0.00 0.22 0.60];  col.Ib = [0.93 0.40 0.00];
    col.Vc = [0.72 0.05 0.05];  col.Ic = [0.10 0.55 0.15];
    col.Vdc = [0.00 0.30 0.60];  col.Idc = [0.64 0.08 0.18];
    col.Id  = [0.49 0.18 0.56];  col.Iq  = [0.20 0.62 0.20];
end

function H = steadyFigures(R, H, PF, col, c, base, fftOnly)
    % The six figures of extract_SolM2PC_NormalOperation.m for one N-cycle window
    % (fftOnly = true: only the two harmonic spectra)
    tDiv = c.N/c.f0*1e3/10;
    if ~fftOnly

    % 1) Three-phase voltages and currents with the power factor box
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
    [fig, ax] = spectrumAxes(6.5);
    hs = 1:min(c.hShow, numel(H.Ia.h));
    P  = [H.Ia.pct(hs), H.Ib.pct(hs), H.Ic.pct(hs)];
    thd = [H.Ia.thd, H.Ib.thd, H.Ic.thd];       % shown as a small table
    drawSpectrum(fig, ax, hs', P, [col.Ia; col.Ib; col.Ic], {'i_a','i_b','i_c'}, ...
        {'Magnitude', '(% of fundamental)'}, ...
        sprintf('Harmonic order (f_1 = %g Hz)', c.f0), 1:2:hs(end), thd, ...
        @(x, v) sprintf('%.2f(%s)', v, ordinal(x)), c.nMark, c.specY);
    exportFig(fig, [base 'Iabc_FFT'], c.closeFigs);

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
        @(x, v) sprintf('%.2f(%g Hz)', v, x), c.nMark, c.specY);
    exportFig(fig, [base 'Vdc_FFT'], c.closeFigs);
end

function transientFigures(W, ev, col, xl, tDiv, base, c, split)
    % v/i_abc, V_dc, I_dc and i_dq over a window around the step, in the
    % layout of extract_SolM2PC_NormalOperation.m (10 x 8 divisions, ms/div).
    % Nothing is written over the traces: the marker lines are explained in
    % the legend above the axes and the values sit in a box below them.
    % split = true: v_abc and i_abc on two panels (long windows, many cycles)

    % 1) Three-phase voltages and currents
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
        F.(n) = movmean(interp1(t, y, tq, 'linear', 'extrap'), nf);
        w = t >= win(1) & t <= win(2);
        Rw.(n).t = t(w);  Rw.(n).y = y(w);
    end
    env   = sqrt(2/3*(F.Ia.^2 + F.Ib.^2 + F.Ic.^2));
    Ipre  = ampOf(Raw, ev.ts - c.N/c.f0, ev.ts);
    Ipost = ampOf(Raw, ev.tPost(1), ev.tPost(2));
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
    stepLine(ax, xs, true);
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
    plot(ax, tq(in), env(in), '-', 'Color',[0.1 0.1 0.1], 'LineWidth',1.8, ...
        'DisplayName','\pm|i|  (amplitude)');
    plot(ax, tq(in), -env(in), '-', 'Color',[0.1 0.1 0.1], 'LineWidth',1.8, ...
        'HandleVisibility','off');
    plot(ax, win, Ipre*[1 1], '--', 'Color',grey, 'LineWidth',1, ...
        'DisplayName',sprintf('I_{pk} before = %.3g A', Ipre));
    plot(ax, win, Ipost*[1 1], ':', 'Color',grey, 'LineWidth',1.4, ...
        'DisplayName',sprintf('I_{pk} after = %.3g A', Ipost));
    plot(ax, win, -Ipre*[1 1], '--', 'Color',grey, 'LineWidth',1, 'HandleVisibility','off');
    plot(ax, win, -Ipost*[1 1], ':', 'Color',grey, 'LineWidth',1.4, 'HandleVisibility','off');
    stepLine(ax, xs, false);
    legendAbove(ax, 3, pos{2}, fs(3));

    % (c) RMS current of every grid cycle
    Ir = zeros(nC, 3);
    xc = ((1:nC)' - 0.5)*Tms;                    % centre of each cycle (ms)
    for k = 1:nC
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
    stepLine(ax, xs, false);
    xlabel(ax, sprintf('Time (ms),  load step at %g ms,  one bar group per grid cycle', xs), ...
        'FontSize',fs(2));
    legendAbove(ax, 3, pos{3}, fs(3));

    belowBox(ax, { ...
        sprintf('%s:  I_{pk} %.3g A \\rightarrow %.3g A (%+.1f %%)', ev.type, Ipre, Ipost, ...
            100*(Ipost - Ipre)/Ipre), ...
        sprintf(['Steady state (%d cycles):  THD i_a/i_b/i_c  %.2f/%.2f/%.2f %% ' ...
            '\\rightarrow %.2f/%.2f/%.2f %%'], c.N, ...
            Hpre.Ia.thd, Hpre.Ib.thd, Hpre.Ic.thd, Hpost.Ia.thd, Hpost.Ib.thd, Hpost.Ic.thd), ...
        sprintf('Thin: logged signals,  bold: %g ms moving average', tFilt*1e3)}, 1.7, fs(4));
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
        set(ax, 'XTickLabel', arrayfun(@(v) sprintf('%g', round(v, 6)), xt, ...
            'UniformOutput', false));
    end
end

function plotLight(ax, s, colour)
    % Logged signal as a thin, light trace (solid colour: EPS-safe)
    step = max(1, floor(numel(s.y)/10000));
    k = 1:step:numel(s.y);
    plot(ax, s.t(k), s.y(k), '-', 'Color',0.4*colour + 0.6, 'LineWidth',0.5, ...
        'HandleVisibility','off');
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
    plot(ax, ev.tStepMs*[1 1], yl, '-', 'Color',red, 'LineWidth',1.3, ...
        'DisplayName','Load step', 'HandleVisibility',onOff(inLegend));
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
    % Legend above the axes (as in extract_SolM2PC_NormalOperation.m), never on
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
    text(ax, 0.5, -offCm/hCm, txt, 'Units','normalized', ...
        'HorizontalAlignment','center', 'VerticalAlignment','top', ...
        'BackgroundColor','w', 'Margin',4, 'EdgeColor',[0.2 0.2 0.2], 'LineWidth',1, ...
        'FontName','Times New Roman', 'FontSize',fs);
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

function drawSpectrum(fig, ax, x, P, colours, names, ylab, xlab, xt, txt, fmt, nMark, yTop)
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
    k  = find(pk);
    [~, o] = sort(harm(k), 'descend');
    for hk = k(o(1:min(nMark, numel(o))))'
        lbl = fmt(x(hk), harm(hk));
        yt  = min(harm(hk), yTop);
        ly  = min(yt + 0.35*yTop, 0.80*yTop);
        xr  = (x(hk) - ax.XLim(1))/diff(ax.XLim);    % right part: under the box/table
        if xr > 0.55, ly = min(ly, max(0.50*yTop, yt)); end
        if ly - yt < 0.12*yTop, ly = yt; end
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
