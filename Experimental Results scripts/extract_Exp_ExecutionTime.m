function M = extract_Exp_ExecutionTime(csvWhole, csvLoop)
% Execution time of the control program on the TMS320F28379D (CPU1), measured on
% a GPIO pin that is high while the code runs (GW Instek CSV files).
%   extract_Exp_ExecutionTime                      dialogs ask for the data folder (a
%       controller folder such as Results\PI, with ExecutionTime* (whole program)
%       and ExecutionTime*CurrentLoop inside), the prefix and the output folder
%   extract_Exp_ExecutionTime(csvWhole, csvLoop)   no dialogs
% Output: <prefix>_ExecutionTime_Analysis (PDF, EPS) in the output folder (without
% dialogs: Exp_<controller>_..., next to the first CSV):
%   (a) whole program   t_exec / T_s = CPU1 load
%   (b) current loop    t_exec / T_s = its share of CPU1
%   (c) breakdown of one control period
%   (d) task schedule
%
% Tasks, in order of priority:
%   1 ADC acquisition   every 100 us, triggered at the centre (peak) of the SVM carrier
%   2 PLL               every 100 us
%   3 current loop      every 100 us
%   4 DC-link voltage   every 1 ms
% Without a voltage-loop run the current loop is therefore the last part of the
% program, and ADC + PLL = whole program - current loop (a difference between two
% records, not a direct measurement).
%
% Method: edges are the crossings of 50 % of the pulse height, interpolated
% between the two samples around the crossing (as the scope's +Width).
%   t_exec = t2 - t1. T_s is the ePWM period; the spacing of the pulses checks it.
% The marked pulse is the one at the scope trigger; the statistics use every
% complete pulse of the record. Figure time starts 0.1 T_s before the pulse.

TsSet = 100e-6;          % control period (s), up-down ePWM: 2 x 5000 / 100 MHz
nVdc  = 10;              % the voltage loop runs every nVdc control periods
fCPU  = 200e6;           % CPU1 clock (Hz), cpuClockRateMHz of the deployed model

if nargin < 2
    here = fileparts(fileparts(mfilename('fullpath')));
    root = uigetdir(fullfile(here, 'Results'), ...
        'Select the data folder (a controller folder such as Results\PI)');
    if isequal(root, 0), error('No folder selected.'); end
    d = dir(fullfile(root, 'ExecutionTime*', 'ALL*.CSV'));
    isLoop = contains({d.folder}, 'CurrentLoop');
    if nnz(isLoop) ~= 1 || nnz(~isLoop) ~= 1
        error(['%s must hold one ExecutionTime* and one ExecutionTime*CurrentLoop ' ...
            'folder, each with one ALL*.CSV.'], root);
    end
    csvWhole = fullfile(d(~isLoop).folder, d(~isLoop).name);
    csvLoop  = fullfile(d(isLoop).folder,  d(isLoop).name);
    [~, ctrl] = fileparts(root);
    prefix = inputdlg('Prefix of the output files', 'Output', 1, {['Exp_' ctrl]});
    if isempty(prefix) || isempty(strtrim(prefix{1})), error('No output prefix given.'); end
    outDir = uigetdir(root, 'Select the output folder');
    if isequal(outDir, 0), outDir = root; end
end

M    = measurePulse(csvWhole, TsSet);
M(2) = measurePulse(csvLoop, TsSet);
if M(2).tExec >= M(1).tExec
    error('The current loop takes longer than the whole program: are the two files swapped?');
elseif ~strcmp(M(1).ctrl, M(2).ctrl)
    error('The files belong to different controllers: %s and %s.', M(1).ctrl, M(2).ctrl);
end
if nargin < 2
    M(1).base = fullfile(outDir, [strtrim(prefix{1}) '_ExecutionTime_Analysis']);
end
analysisFigure(M(1), M(2), nVdc, fCPU);
end

%% ------------------------------------------------------------ measurement
function m = measurePulse(file, TsSet)
    L  = readlines(file);
    nh = find(startsWith(L, "Waveform Data"), 1);
    if isempty(nh), error('%s is not a GW Instek waveform CSV.', file); end
    X = readmatrix(file, 'FileType','text', 'NumHeaderLines',nh);
    m.t = X(:,1);
    % the scope stores the samples with the channel position added
    m.v = X(:,2) - sscanf(L(find(startsWith(L, "Vertical Position"), 1)), 'Vertical Position,%f');
    m.dt = median(diff(m.t));

    % Logic state: the 0.5 us median removes switching-noise spikes, not edges
    mid  = (min(movmedian(m.v, 101)) + max(movmedian(m.v, 101)))/2;
    h    = round(0.25e-6/m.dt);                     % ends padded: keeps an edge at the last sample
    high = movmedian([repmat(m.v(1), h, 1); m.v; repmat(m.v(end), h, 1)], 2*h + 1) > mid;
    high = high(h+1:end-h);
    m.lo = median(m.v(~high));  m.hi = median(m.v(high));  m.th = (m.lo + m.hi)/2;
    at   = @(k) m.t(k) + m.dt*min(max((m.th - m.v(k))./(m.v(k+1) - m.v(k)), 0), 1);
    rise = at(find(diff(high) == 1));
    fall = at(find(diff(high) == -1));
    per  = diff(rise);                              % period; falling edges when the
    if isempty(per), per = diff(fall); end          % record holds a single rise
    fall = fall(fall > min([rise; inf]));           % drop a pulse cut by the record start
    n = numel(fall);
    if n == 0 || m.hi - m.lo < 1
        error('%s holds no complete pulse.', file);
    end
    m.w = fall - rise(1:n);                         % every complete pulse
    m.Ts = TsSet;
    if isempty(per)
        warning('%s: no full period in the record, T_s not checked.', file);
    elseif abs(mean(per) - TsSet) > m.dt
        m.Ts = mean(per);
        warning('Measured period %.2f us differs from TsSet, measured value used.', m.Ts*1e6);
    end
    [~, k]  = min(abs(rise(1:n)));                  % pulse at the trigger (t = 0)
    m.tExec = m.w(k);
    m.load  = 100*m.tExec/m.Ts;
    if m.load >= 100, error('Pulse longer than the period: check %s.', file); end
    m.t0 = max(rise(k) - 0.1*m.Ts, m.t(1));         % origin of the figure
    m.t1 = rise(k) - m.t0;  m.t2 = fall(k) - m.t0;

    [dirT, ~] = fileparts(fileparts(file));         % <controller>\<test folder>\file.csv
    [~, m.ctrl] = fileparts(dirT);
    m.base = fullfile(fileparts(file), sprintf('Exp_%s_ExecutionTime_Analysis', m.ctrl));
    fprintf(['%s\n  t_exec = %.2f us, T_s = %g us (measured %.2f us), t_exec/T_s = %.2f %%, resolution +-%.0f ns\n' ...
        '  %d complete pulse(s): mean %.2f, min %.2f, max %.2f us\n'], file, m.tExec*1e6, ...
        m.Ts*1e6, mean(per)*1e6, m.load, m.dt*1e9, n, mean(m.w)*1e6, min(m.w)*1e6, max(m.w)*1e6);
end

%% ---------------------------------------------------------------- figures
function analysisFigure(m, c, nVdc, fCPU)
    C = colours();  us = 1e6;
    W = 15;  H = 21.6;                              % cm, W = text width of the thesis
    fig = figure('Units','centimeters', 'Position',[2 1 W H], 'Color','w');
    Ts = m.Ts*us;  tw = m.tExec*us;  tl = c.tExec*us;

    % (a) whole program: ADC + PLL first, current loop last
    ax = pulsePanel(fig, [1.9 16.6 12.8 3.7], W, H, m, {'CPU1 load', sprintf('%.2f %%', m.load)}, ...
        [tw - tl, tl], [C.adcLight; C.loopLight], {{'ADC', '+ PLL'}, {'Current', 'loop'}}, C);
    set(ax, 'XTickLabel',[]);
    panelTitle(ax, W, 1.0, '(a)  Whole program');

    % (b) current loop alone, same time scale
    ax = pulsePanel(fig, [1.9 11.8 12.8 3.1], W, H, c, {'Share of CPU1', sprintf('%.2f %%', c.load)}, ...
        tl, C.loopLight, {{'Current', 'loop'}}, C);
    xlabel(ax, 'Time (\mus)');
    panelTitle(ax, W, 1.0, '(b)  Current loop only');

    % (c) breakdown of one control period, in order of execution
    ax = panel(fig, [0.15 7.9 14.7 1.0], W, H);
    d  = [tw - tl, tl, Ts - tw];  x = cumsum([0 d]);
    nm = {'ADC + PLL', 'Current loop', 'Free'};  col = [C.adc; C.loop; C.freeLight];
    for j = 1:3
        patch(ax, x([j j+1 j+1 j]), [0 0 1 1], col(j,:), 'EdgeColor','w', 'LineWidth',2);
        ink = [1 1 1]*(col(j,:)*[0.30; 0.59; 0.11] < 0.6);    % white on dark, black on light
        xm  = mean(x(j:j+1));
        label(ax, xm, 0.5,   sprintf('\\bf%.2f %%', 100*d(j)/Ts), 'center', 14, ink);
        label(ax, xm, 1.35,  nm{j}, 'center', 14, C.ink);
        label(ax, xm, -0.38, sprintf('%.2f \\mus', d(j)), 'center', 14, C.ink);
    end
    set(ax, 'XLim',[0 Ts], 'YLim',[0 1], 'Visible','off');
    panelTitle(ax, W, 1.0, sprintf('(c)  Breakdown of one control period (T_s = %.5g \\mus)', Ts));

    % (d) schedule: measured durations, except the voltage loop (order and rate only)
    ax = panel(fig, [4.0 3.1 10.7 3.0], W, H);
    T  = Ts/1e3;  n = nVdc;                         % ms
    plot(ax, (0:0.5:n)*T, 3.15 + 0.7*mod(1:2*n+1, 2), '-', 'Color',C.ink, 'LineWidth',1);
    plot(ax, (0:n)*T, repmat(3.85, 1, n+1), 'o', 'MarkerSize',5, ...
        'MarkerFaceColor',C.cursor, 'MarkerEdgeColor',C.cursor, 'Clipping','off');
    bar1 = @(a, w, y, col) patch(ax, a + [0 w w 0], y + [0.15 0.15 0.85 0.85], col, 'EdgeColor','none');
    for k = 0:n-1
        bar1(k*T, (tw - tl)/1e3, 2, C.adc);
        bar1(k*T + (tw - tl)/1e3, tl/1e3, 1, C.loop);
    end
    xv = (n-1)*T + tw/1e3;                          % after the current loop of the last period
    plot(ax, xv, 0.5, 'd', 'MarkerSize',10, 'MarkerFaceColor',C.vdc, 'MarkerEdgeColor',C.vdc);
    label(ax, xv - 0.03*n*T, 0.5, sprintf('every %g ms, duration not measured', n*T), 'right', 13, C.ink);
    set(ax, 'XLim',[0 n*T], 'YLim',[0 4], 'XTick',(0:2:n)*T, 'YTick',0.5:3.5, 'YGrid','off', ...
        'YTickLabel',{'4  Voltage loop', '3  Current loop', '1  ADC,  2  PLL', 'SVM carrier'});
    for y = 1:3, plot(ax, [0 n*T], [y y], '-', 'Color',[0.85 0.85 0.85], 'LineWidth',0.6); end
    xlabel(ax, 'Time (ms)');
    panelTitle(ax, W, 0.5, '(d)  Task priority and schedule');
    label(ax, n*T, 4 + 0.5*4/3.0, '\bullet ADC trigger', 'right', 14, C.cursor);

    % values box
    nP = numel(m.w);
    valuesBox(fig, { ...
        sprintf('Whole program (n = %d periods): mean %.2f, max %.2f \\mus (\\pm%.2f \\mus)', ...
            nP, mean(m.w)*us, max(m.w)*us, m.dt*us), ...
        sprintf('CPU1 at %.0f MHz: %.0f of %.0f cycles, current loop %.0f', ...
            fCPU/1e6, m.tExec*fCPU, m.Ts*fCPU, c.tExec*fCPU)}, H);
    exportFig(fig, m.base);
end

function ax = pulsePanel(fig, pos, W, H, m, kpi, dur, cols, names, C)
    % GPIO pulse with start/end cursors, t_exec and T_s. dur, cols, names: the
    % parts of the pulse in order of execution (us)
    us = 1e6;
    t  = (m.t - m.t0)*us;  t1 = m.t1*us;  t2 = m.t2*us;  Ts = m.Ts*us;
    xEnd = 1.1*Ts;                                  % up to the start of the next period
    A  = m.hi - m.lo;
    ax = panel(fig, pos, W, H);
    yl = m.lo + A*[-0.74 1.8];
    span = @(a, b, c) patch(ax, [a b b a], yl([1 1 2 2]), c, 'EdgeColor','none');
    span(t2, xEnd, C.freeLight);
    x = t1 + cumsum([0 dur]);
    for j = 1:numel(dur)
        span(x(j), x(j+1), cols(j,:));
        label(ax, mean(x(j:j+1)), m.lo + 0.5*A, names{j}, 'center', 14, C.ink);
    end
    k = t >= 0 & t <= xEnd;
    plot(ax, t(k), m.v(k), '-', 'Color',C.trace, 'LineWidth',1.1);
    set(ax, 'XLim',[0 xEnd], 'YLim',yl, 'XTick',0:20:xEnd, 'YTick',0:2:ceil(m.hi));
    ylabel(ax, 'GPIO (V)');
    for c = [t1 t2], plot(ax, [c c], yl, '--', 'Color',C.cursor, 'LineWidth',1.5); end
    yTop = yl(2) + 0.38*diff(yl)/pos(4);            % 0.38 cm above the axes
    label(ax, t1, yTop, sprintf('Start %.2f \\mus', t1), 'right', 14, C.cursor);
    label(ax, t2, yTop, sprintf('End %.2f \\mus', t2), 'left', 14, C.cursor);

    yE = m.lo + 1.43*A;                             % t_exec, in the wider of the two regions
    dimension(ax, t1, t2, yE, A, C.ink);
    s = sprintf('\\bft_{exec} = %.2f \\mus', m.tExec*us);
    if xEnd - t2 > t2 - t1
        label(ax, t2 + 0.02*xEnd, yE, s, 'left', 19, C.ink);
    else
        label(ax, (t1 + t2)/2, yE, s, 'center', 19, C.ink, 'BackgroundColor',cols(1,:), 'Margin',1);
    end
    if (xEnd - t2)/xEnd*pos(3) > 8                  % room for one line, above the spikes
        label(ax, (t2 + xEnd)/2, m.lo + 0.8*A, ['\bf' kpi{1} ' = ' kpi{2}], 'center', 16, C.ink);
    else
        label(ax, (t2 + xEnd)/2, m.lo + 0.62*A, strcat('\bf', kpi), 'center', 16, C.ink);
    end
    dimension(ax, t1, t1 + Ts, m.lo - 0.38*A, A, C.ink);
    label(ax, t1 + 0.75*Ts, m.lo - 0.38*A, sprintf('T_s = %.5g \\mus', Ts), ...
        'center', 14, C.ink, 'BackgroundColor',C.freeLight, 'Margin',1);
end

%% ---------------------------------------------------------------- helpers
function C = colours()
    C.adc = hex('f2a600');  C.loop = hex('2a78d6');  C.vdc = hex('008a17');
    C.adcLight = hex('fdf0cf');  C.loopLight = hex('d9e7fa');  C.freeLight = hex('f0f0f0');
    C.trace = hex('1b2a41');  C.cursor = [0.80 0.10 0.10];  C.ink = [0.10 0.10 0.10];
end

function c = hex(s), c = sscanf(s, '%2x')'/255; end

function ax = panel(fig, cm, W, H)
    ax = axes(fig, 'Units','normalized', 'Position',cm./[W H W H]);
    hold(ax, 'on');
    set(ax, 'Box','on', 'YGrid','on', 'GridColor',[0.15 0.15 0.15], 'GridAlpha',0.15, ...
        'LineWidth',0.6, 'TickLength',[0.008 0.008], 'Layer','top', ...
        'FontName','Times New Roman', 'FontSize',14);
    ax.XLabel.FontSize = 15;  ax.YLabel.FontSize = 15;  ax.Toolbar.Visible = 'off';
end

function dimension(ax, a, b, y, A, c)
    % Dimension line with solid arrow heads, in data coordinates
    h = 0.012*diff(ax.XLim);  v = 0.045*A;
    plot(ax, [a b], [y y], '-', 'Color',c, 'LineWidth',1);
    patch(ax, a + [0 h h], y + [0 v -v], c, 'EdgeColor','none');
    patch(ax, b - [0 h h], y + [0 v -v], c, 'EdgeColor','none');
end

function label(ax, x, y, s, ha, fs, c, varargin)
    text(ax, x, y, s, 'HorizontalAlignment',ha, 'VerticalAlignment','middle', ...
        'FontName','Times New Roman', 'FontSize',fs, 'Color',c, varargin{:});
end

function panelTitle(ax, W, up, s)
    % Bold title at the left edge of the figure, up cm above the axes
    p = ax.Position;  h = p(4)*ax.Parent.Position(4);
    text(ax, (0.1/W - p(1))/p(3), 1 + up/h, s, 'Units','normalized', 'HorizontalAlignment','left', ...
        'VerticalAlignment','middle', 'FontName','Times New Roman', 'FontSize',15, 'FontWeight','bold');
end

function valuesBox(fig, lines, H)
    annotation(fig, 'textbox', [0.01 0.1/H 0.98 1.45/H], 'String',lines, ...
        'HorizontalAlignment','center', 'VerticalAlignment','middle', 'BackgroundColor','w', ...
        'EdgeColor',[0.2 0.2 0.2], 'LineWidth',1, 'FontName','Times New Roman', 'FontSize',14);
end

function exportFig(fig, base)
    exportgraphics(fig, [base '.pdf'], 'ContentType','vector');
    exportgraphics(fig, [base '.eps'], 'ContentType','vector');
end
