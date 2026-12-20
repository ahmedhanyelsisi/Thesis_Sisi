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
% Efficiency: P = mean(v_a i_a + v_b i_b + v_c i_c) is the active power taken
% from the grid (at the measured grid voltages), P_dc = mean(V_dc I_dc) the
% power delivered to the load, eta = P_dc/P. It includes the losses of the
% boost inductors and of the converter.

mdl = 'IOPC_MPC_Lab_AB';
load_system(mdl);

% Parameter-variation test: the boost inductance in the model (controller and
% plant) is compared with its nominal value and the case goes into every file
% name: SolM2PC_* (nominal), SolM2PC_PV1_* (-50 %), SolM2PC_PV2_* (+50 %)
Lnom = 9.5e-3;           % nominal boost inductance (H), Table 2.2
pre  = variationPrefix(mdl, Lnom);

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
    tw = t0;
    if strcmp(n, 'Vdc'), tw = min(t0, t1 - Tdc); end   % V_dc needs the longer window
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

save([pre 'SteadyState.mat'], 'R', 'Rdc', 'H', 'PF', 'EFF', 'E', 'f0', 'N', 't0', 't1', 'Tdc');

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
save([pre 'SteadyState.mat'], 'H', '-append');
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

%% Local functions
function pre = variationPrefix(mdl, Lnom)
    % File-name prefix from every copy of the boost inductance in the model
    ctl = [mdl '/SWC_MPCC/Current_Loop/'];
    val = @(blk, par) double(slResolve(get_param(blk, par), blk));
    L = [val([ctl 'Constant5'], 'Value'), ...           % prediction model
         arrayfun(@(p) val([mdl '/Three Phase Rectifier/RL' p], 'Inductance'), 'abc')];
    % MATLAB Function5 has its own copy, written as omega*<L>*i
    chart = find(sfroot, '-isa', 'Stateflow.EMChart', 'Path', [ctl 'MATLAB Function5']);
    code = regexprep(chart.Script, '^\s*%[^\n]*', '', 'lineanchors');      % drop comments
    tok = regexp(code, 'omega\*([\d.]+(?:e-?\d+)?)\*', 'tokens');
    L = [L, cellfun(@(t) str2double(t{1}), tok)];

    r = unique(round(L/Lnom, 3));
    r = r(r ~= 1);                                        % the changed ones
    if isempty(r),           pre = 'SolM2PC_';
    elseif isequal(r, 0.5),  pre = 'SolM2PC_PV1_';
    elseif isequal(r, 1.5),  pre = 'SolM2PC_PV2_';
    else
        error(['Inductance is neither nominal nor changed by -50 %% / +50 %%: ' ...
            '%s mH (nominal %g mH).'], mat2str(L*1e3, 5), Lnom*1e3);
    end
    fprintf('Inductances in the model: %s mH -> files %s*\n', mat2str(L*1e3, 5), pre);
end

function exportFig(fig, base)
    % Vector export of one figure as PDF (pdfLaTeX) and EPS (latex/journals)
    exportgraphics(fig, [base '.pdf'], 'ContentType','vector');
    exportgraphics(fig, [base '.eps'], 'ContentType','vector');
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
