% Extract the last 5 steady-state cycles from PI_Lab and export figures.
% Requires these signals to be logged in the model (exact names):
%   Vdc Idc Id Iq Va Vb Vc Ia Ib Ic
%
% Figures exported:
%   PI_VIabc.pdf      three-phase voltages and currents
%   PI_Vdc.pdf        DC-link voltage
%   PI_Idc.pdf        DC current
%   PI_Idq.pdf        dq currents
%   PI_Iabc_FFT.pdf   harmonic spectrum and THD of i_abc (fundamental = 50 Hz)
%   PI_Vdc_FFT.pdf    spectrum and THD of V_dc       (fundamental = DC, 0 Hz)

mdl = 'PI_Lab';
load_system(mdl);

names = {'Vdc','Idc','Id','Iq','Va','Vb','Vc','Ia','Ib','Ic'};
f0 = 50;                 % grid frequency (Hz)
N  = 5;                  % number of cycles
t1 = 5;                  % end of window (s), equal to the stop time
t0 = t1 - N/f0;          % start of window (s)

% Harmonic analysis settings
% i_abc : fundamental f0 = 50 Hz, harmonics at h*50 Hz, FFT window N/f0
% V_dc  : fundamental is DC (0 Hz). The FFT window is Tdc = 1 s, so the
%         frequency resolution is 1/Tdc = 1 Hz and every component of the
%         ripple is read at its own frequency (not forced onto 50 Hz).
hTHD   = 50;             % i_abc: highest harmonic order in the THD (50*50 Hz)
hShow  = 19;             % i_abc: harmonic orders shown (1..hShow)
Tdc    = 1;              % V_dc : FFT window (s) -> resolution 1/Tdc Hz
fTHDdc = hTHD*f0;        % V_dc : highest frequency in the THD (Hz), same band as i_abc
fShowDc = 1000;          % V_dc : frequency range shown (0..fShowDc Hz)
fBarDc  = 50;            % V_dc : width of one bar (Hz). Each bar at k*fBarDc is the
                         %        root-sum-square of all 1 Hz bins within +/- fBarDc/2
                         %        (the first bar also holds 1..fBarDc/2 Hz), so no
                         %        ripple is lost; the bar at 0 Hz is the DC value.
nMark  = 2;              % number of dominant components marked with arrows
specY  = [];             % y-limit of the spectra in %, [] = automatic
                         % (set e.g. 30 to match Figure 2.6 exactly)

out = sim(mdl, 'StopTime', num2str(t1), 'ReturnWorkspaceOutputs', 'on');

% Each name must be logged exactly once
logged = out.logsout.getElementNames;
count  = cellfun(@(n) sum(strcmp(logged, n)), names);
if any(count ~= 1)
    error('Check logging. Missing: [%s]  Duplicated: [%s]', ...
        strjoin(names(count == 0), ' '), strjoin(names(count > 1), ' '));
end

R = struct();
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

save('PI_SteadyState.mat', 'R', 'Rdc', 'H', 'PF', 'f0', 'N', 't0', 't1', 'Tdc');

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
exportgraphics(fig, 'PI_VIabc.pdf', 'ContentType','vector');

% 2) DC-link voltage, DC current and dq currents
groups = {{'Vdc'}, {'Idc'}, {'Id','Iq'}};
tags   = {{'V_{dc}'}, {'I_{dc}'}, {'i_d','i_q'}};
ylab   = {'V_{dc} (V)', 'I_{dc} (A)', 'i_{dq} (A)'};
unit   = {'V', 'A', 'A'};
file   = {'PI_Vdc', 'PI_Idc', 'PI_Idq'};
for k = 1:numel(groups)
    [fig, ax] = scopeAxes(6.5, tDiv, false);
    drawGroup(fig, ax, R, groups{k}, tags{k}, ylab{k}, unit{k}, col, tDiv);
    exportgraphics(fig, [file{k} '.pdf'], 'ContentType','vector');
end

% 3) Harmonic spectrum of i_abc (style of Figure 2.6), fundamental = 50 Hz
[fig, ax] = spectrumAxes(6.5);
hs = 1:min(hShow, numel(H.Ia.h));
P  = [H.Ia.pct(hs), H.Ib.pct(hs), H.Ic.pct(hs)];
txt = sprintf('THD (a/b/c): %.2f / %.2f / %.2f %%', H.Ia.thd, H.Ib.thd, H.Ic.thd);
drawSpectrum(fig, ax, hs', P, [col.Ia; col.Ib; col.Ic], {'i_a','i_b','i_c'}, ...
    {'Magnitude', '(% of fundamental)'}, ...
    sprintf('Harmonic order (f_1 = %g Hz)', f0), 1:2:hs(end), txt, ...
    @(x, v) sprintf('%.2f(%s)', v, ordinal(x)), nMark, specY);
exportgraphics(fig, 'PI_Iabc_FFT.pdf', 'ContentType','vector');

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
save('PI_SteadyState.mat', 'H', '-append');
[fig, ax] = spectrumAxes(6.5);
txt = {sprintf('THD: %.3f%%', H.Vdc.thd), sprintf('V_{dc} (0 Hz): %.1f V', H.Vdc.dc)};
drawSpectrum(fig, ax, fb, Pb, col.Vdc, {}, ...
    {'Magnitude', '(% of V_{dc})'}, 'Frequency (Hz)', 0:2*fBarDc:fShowDc, txt, ...
    @(x, v) sprintf('%.2f(%g Hz)', v, x), nMark, specY);
exportgraphics(fig, 'PI_Vdc_FFT.pdf', 'ContentType','vector');

%% Local functions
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
    text(ax, 0.985, 0.94, txt, 'Units','normalized', 'HorizontalAlignment','right', ...
        'VerticalAlignment','top', 'BackgroundColor','w', 'Margin',2, ...
        'FontName','Times New Roman', 'FontSize',12);

    % Red arrows with "value(order or frequency)" on the dominant peaks
    % (local maxima only, so the neighbouring bins of one peak are skipped)
    pk = harm > 0 & harm >= [0; harm(1:end-1)] & harm >= [harm(2:end); 0];
    k  = find(pk);
    [~, o] = sort(harm(k), 'descend');
    for hk = k(o(1:min(nMark, numel(o))))'
        lbl = fmt(x(hk), harm(hk));
        yt  = min(harm(hk), yTop);
        ly  = min(yt + 0.35*yTop, 0.80*yTop);
        if ly - yt < 0.12*yTop, ly = yt; end     % no room above: label only
        arrowDown(fig, ax, x(hk), ly, yt, lbl);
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
    text(ax, x, 0.035, sprintf('[%g %s/div]', d, unit), 'Units','normalized', ...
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
