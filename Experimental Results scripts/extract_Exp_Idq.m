% Experimental d-q currents (i_d, i_q) at steady state -> one thesis figure,
% in the style of PI_Idq from extract_PI_NormalOperation.m (oscilloscope
% look, 10 time divisions, 8 vertical divisions, same colours, vector
% PDF + EPS). Dialogs ask for the data folder (a test folder, or a controller
% folder such as Results\PI, then NormalOperation is used), the prefix of the
% output files and the output folder. matlab.mat is found automatically.
%
% Data layout (as in IdIqFinal.m): the .mat file holds the Simulink output
% "out", and somewhere on it (e.g. out.ID) a scope struct with
%   .time               packet time stamps, one per row (s)
%   .signals(1).values  i_d, N x M single: N packets of M samples each
%   .signals(2).values  i_q, same size
% Rows are consecutive packets, so each matrix is unwrapped row by row into
% one continuous record. The sample time inside a packet is taken from the
% packet spacing: Ts = dt_packet / M (e.g. 0.06 s / 600 = 100 us).
%
% Cleaning, in this order:
%   1) Hampel filter: isolated spikes of a few samples (communication
%      glitches) are replaced by the local median.
%   2) Zero-phase 2nd-order Butterworth low-pass (filtfilt, no time shift),
%      cut-off Fc: keeps the 50/300 Hz ripple of the currents and removes
%      the sampling noise (mostly above 1 kHz). Only the filtered traces
%      are plotted.
%
% Window: the last N grid cycles of the record (steady state), time counted
% from the window start. Output <tag>_Idq.pdf/.eps in the output folder.

clear; close all;

%% Settings
tag     = 'Exp_PI';      % prefix of the exported files
idx     = [1 2];         % signals(idx(1)) = i_d, signals(idx(2)) = i_q
TsSet   = 100e-6;        % sample time (s), used only if the log has no time vector
f0      = 50;            % grid frequency (Hz)
N       = 5;             % number of cycles shown
Fc      = 500;           % low-pass cut-off (Hz)
hampK   = 10;            % Hampel half window (samples)
hampSig = 4;             % Hampel threshold (scaled MAD)

%% Choose the folders and load the file
here = fileparts(fileparts(mfilename('fullpath')));
caseDir = uigetdir(fullfile(here, 'Results'), ...
    'Select the data folder (a test, or a controller folder such as Results\PI)');
if isequal(caseDir, 0), error('No folder selected.'); end
if isfolder(fullfile(caseDir, 'NormalOperation')), caseDir = fullfile(caseDir, 'NormalOperation'); end
matFile = findRec(caseDir, {'IDIQFinalfinal/matlab.mat', 'matlab.mat'});   % chosen log of M2PC_Modified first
tag = inputdlg('Prefix of the output files', 'Output', 1, {tag});
if isempty(tag) || isempty(strtrim(tag{1})), error('No output prefix given.'); end
tag = strtrim(tag{1});
outDir = uigetdir(caseDir, 'Select the output folder');
if isequal(outDir, 0), outDir = caseDir; end
fprintf('Loading %s\n', matFile);
S = findSignals(load(matFile), 'file');
if isempty(S)
    error('No struct with a "signals" field (at least 2 signals) found in %s.', matFile);
end
[Id, t, Ts] = unwrapPackets(S, idx(1), TsSet);
Iq          = unwrapPackets(S, idx(2), TsSet);
if numel(Id) ~= numel(Iq), error('i_d and i_q have different lengths.'); end
if abs(Ts/TsSet - 1) > 0.01
    warning('Sample time from the log (%g s) differs from TsSet (%g s); using the log.', Ts, TsSet);
end
fprintf('%d packets x %d samples, Ts = %g s, record %.3f s\n', ...
    size(S.signals(idx(1)).values, 1), size(S.signals(idx(1)).values, 2), Ts, t(end) - t(1));
if t(end) - t(1) < N/f0, error('The record is shorter than %d cycles.', N); end

%% Clean
[Id, nd] = despike(Id, hampK, hampSig);
[Iq, nq] = despike(Iq, hampK, hampSig);
fprintf('Hampel: %d i_d and %d i_q samples replaced (%.3f %% / %.3f %%)\n', ...
    nd, nq, 100*nd/numel(Id), 100*nq/numel(Iq));
Id = lowpass0(Id, Fc, 1/Ts);
Iq = lowpass0(Iq, Fc, 1/Ts);

%% Steady-state window: last N cycles
t1 = t(end);  t0 = t1 - N/f0;
k  = t > t0 & t <= t1;
R.Id.t = (t(k) - t0)*1e3;  R.Id.y = Id(k);       % ms
R.Iq.t = R.Id.t;           R.Iq.y = Iq(k);
for n = {'Id', 'Iq'}
    fprintf('%s: mean %.4f A, ripple %.4f A pk-pk (t = %.3f..%.3f s)\n', n{1}, ...
        mean(R.(n{1}).y), max(R.(n{1}).y) - min(R.(n{1}).y), t0, t1);
end

%% Figure (as PI_Idq)
col.Id = [0.49 0.18 0.56];  col.Iq = [0.20 0.62 0.20];
tDiv = N/f0*1e3/10;                          % ms per division
[fig, ax] = scopeAxes(6.5, tDiv);
drawGroup(fig, ax, R, {'Id','Iq'}, {'i_d','i_q'}, 'i_{dq} (A)', 'A', col, tDiv);
exportFig(fig, fullfile(outDir, [tag '_Idq']));
fprintf('Saved %s.pdf / .eps\n', fullfile(outDir, [tag '_Idq']));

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

function S = findSignals(v, path)
    % First struct (depth first) with a "signals" field of >= 2 elements,
    % searched through structs and Simulink.SimulationOutput objects
    S = [];
    if isstruct(v) && isscalar(v) && isfield(v, 'signals') && numel(v.signals) >= 2
        S = v;  fprintf('Using %s.signals\n', path);  return
    end
    if isstruct(v) && isscalar(v), names = fieldnames(v);
    elseif isa(v, 'Simulink.SimulationOutput'), names = v.who;
    else, return
    end
    for k = 1:numel(names)
        try
            S = findSignals(v.(names{k}), [path '.' names{k}]);
        catch
            S = [];
        end
        if ~isempty(S), return, end
    end
end

function [y, t, Ts] = unwrapPackets(S, k, TsSet)
    % N x M packet matrix -> one column, row after row
    v = S.signals(k).values;
    if isempty(v) || ~isnumeric(v) || ~ismatrix(v)
        error('signals(%d).values is not a non-empty 2-D numeric array.', k);
    end
    y = double(reshape(v.', [], 1));
    if isfield(S, 'time') && numel(S.time) == size(v, 1) && size(v, 1) > 1
        Ts = median(diff(S.time))/size(v, 2);
        t0 = S.time(1);
    else
        Ts = TsSet;  t0 = 0;
    end
    t = t0 + (0:numel(y)-1)'*Ts;
end

function [y, n] = despike(y, k, nSig)
    [y, out] = hampel(y, k, nSig);
    n = nnz(out);
end

function y = lowpass0(y, fc, Fs)
    % Zero-phase 2nd-order Butterworth (filtfilt: 4th order magnitude, no delay)
    if fc >= Fs/2
        warning('Cut-off %g Hz is not below Nyquist (%g Hz): no filtering.', fc, Fs/2);
        return
    end
    [b, a] = butter(2, fc/(Fs/2));
    y = filtfilt(b, a, y);
end

% ---- helpers below are the same as in extract_PI_NormalOperation.m ----

function exportFig(fig, base)
    exportgraphics(fig, [base '.pdf'], 'ContentType','vector');
    exportgraphics(fig, [base '.eps'], 'ContentType','vector');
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

function d = niceDiv(x)
    % Round up to a 1-2-5 oscilloscope step
    if x <= 0, d = 1; return, end
    e = 10^floor(log10(x));
    steps = [1 2 5 10];
    d = steps(find(steps >= x/e*(1 - 1e-9), 1)) * e;
end

function [fig, ax] = scopeAxes(height, tDiv)
    fig = figure('Units','centimeters', 'Position',[2 2 16 height], 'Color','w');
    ax = axes(fig, 'Units','normalized', 'Position',[0.11 0.17 0.80 0.75]);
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
