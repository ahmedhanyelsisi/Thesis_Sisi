% Extract the last 5 steady-state cycles from MPC_Lab_AB and export figures.
% Requires these signals to be logged in the model (exact names):
%   Vdc Idc Id Iq Va Vb Vc Ia Ib Ic

mdl = 'IOPC_MPC_Lab_AB';
load_system(mdl);

names = {'Vdc','Idc','Id','Iq','Va','Vb','Vc','Ia','Ib','Ic'};
f0 = 50;                 % grid frequency (Hz)
N  = 5;                  % number of cycles
t1 = 0.2;                  % end of window (s), equal to the stop time
t0 = t1 - N/f0;          % start of window (s)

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
    i  = ts.Time > t0 & ts.Time <= t1;
    d  = squeeze(ts.Data);
    if ts.Time(1) > t0 + 1e-3
        error(['%s starts at %.4f s, after the window start. ' ...
            'Untick "Limit data points to last" for this signal.'], n, ts.Time(1));
    end
    R.(n).t = (ts.Time(i) - t0)*1e3;     % ms
    R.(n).y = double(d(i));
end
save('MPC_SteadyState.mat', 'R', 'f0', 'N', 't0', 't1');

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
vDiv = niceDiv(peakOf(R, {'Va','Vb','Vc'}) / 3.5);
iDiv = niceDiv(peakOf(R, {'Ia','Ib','Ic'}) / 3.5);
[fig, ax] = scopeAxes(9, tDiv, true);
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
exportgraphics(fig, 'MPC_VIabc.pdf', 'ContentType','vector');

% 2) DC-link voltage, DC current and dq currents
groups = {{'Vdc'}, {'Idc'}, {'Id','Iq'}};
tags   = {{'V_{dc}'}, {'I_{dc}'}, {'i_d','i_q'}};
ylab   = {'V_{dc} (V)', 'I_{dc} (A)', 'i_{dq} (A)'};
unit   = {'V', 'A', 'A'};
file   = {'MPC_Vdc', 'MPC_Idc', 'MPC_Idq'};
for k = 1:numel(groups)
    g  = groups{k};
    lo = min(cellfun(@(n) min(R.(n).y), g));
    hi = max(cellfun(@(n) max(R.(n).y), g));
    d  = niceDiv(max(hi - lo, 0.15*max(abs([lo hi]))) / 5);
    c0 = round((hi + lo)/2 / d) * d;         % centre of the screen
    [fig, ax] = scopeAxes(6.5, tDiv, false);
    setScale(ax, c0, d, ylab{k});
    for j = 1:numel(g)
        plotTrace(ax, R.(g{j}), col.(g{j}), '-', tags{k}{j}, 1.3);
    end
    divLabel(ax, d, unit{k}, 'left');
    for j = 1:numel(g)                       % arrow labels, as in the reference
        xt = (0.45 + 0.2*(j-1)) * 10*tDiv;
        yt = interp1(R.(g{j}).t, R.(g{j}).y, xt);
        others = cellfun(@(n) interp1(R.(n).t, R.(n).y, xt), g([1:j-1 j+1:end]));
        up = isempty(others) || yt >= max(others);
        pointTo(fig, ax, xt, yt, up, tags{k}{j}, col.(g{j}));
    end
    exportgraphics(fig, [file{k} '.pdf'], 'ContentType','vector');
end

%% Local functions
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
