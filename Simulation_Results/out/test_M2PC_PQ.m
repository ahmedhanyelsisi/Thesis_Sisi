% Self-check of M2PC_PQ.m (100 us) with DCLink_PI.m (1 ms) on an averaged AFE model: balanced and unbalanced grid,
% with and without a one-sample delay. Sinusoidal = 0: P constant and Q zero.
% Sinusoidal = 1: currents sinusoidal and balanced, mean Q zero.
% Works on temporary copies, M2PC_PQ.m itself is not changed.
% First check: at random operating points the sector with the lowest J must give the
% dead-beat voltage of the target (P* + P)/2, Q/2, limited to the hexagon.
here = fileparts(mfilename('fullpath'));
src  = fileread(fullfile(here, 'M2PC_PQ.m'));
addpath(here); tmp = tempname; mkdir(tmp); addpath(tmp);
clean = onCleanup(@() rmpath(tmp));
checkSector();
grids = [110 110 110; 110 90 130; 70 110 110];
for delay = 0:1
    name = sprintf('ctl_%d', delay);
    t = strrep(src, 'M2PC_PQ(Vabc', [name '(Vabc']);
    if delay, t = strrep(t, 'DELAY   = false;', 'DELAY   = true;'); end
    f = fopen(fullfile(tmp, [name '.m']), 'w'); fwrite(f, t); fclose(f); rehash
    for sinus = 0:1
    for g = 1:3
        clear(name), clear DCLink_PI
        f = str2func(name);
        [Q0, P2, Q2, thd, neg, V] = runAFE(@(e, i, v, p) f(e, i, v, p, sinus), delay, grids(g, :).');
        fprintf(['Sinusoidal %d, delay %d, grid %3d/%3d/%3d V: mean Q %5.2f var, P(100 Hz) %4.1f W, ' ...
            'Q(100 Hz) %4.1f var, THD %5.2f %%, I-/I+ %4.2f %%, Vdc %6.2f V\n'], sinus, delay, grids(g, :), Q0, P2, Q2, thd, neg, V);
        % 20 W (3 % of P) per predicted Ts: rotating e is exact only for the positive sequence,
        % and half of the error is corrected in each Ts
        lim = 20*(1 + delay);
        assert(abs(Q0) < 5 && abs(V - 300) < 0.5, 'Mean Q or Vdc is wrong')
        assert(sinus == 1 || (P2 < lim && Q2 < lim), 'P or Q is not constant')
        assert((sinus == 0 && g > 1) || (thd < 1 && neg < 1.5), 'Current is distorted or unbalanced')
    end
    end
end
disp('All checks passed')

function [Q0, P2, Q2, thd, neg, Vm] = runAFE(ctl, delay, A)
Ts = 1e-4; ns = 20; h = Ts/ns; N = 3000; w = 100*pi;
T  = [2/3 -1/3 -1/3; 0 1/sqrt(3) -1/sqrt(3)]; Ti = [1 0; -1/2 sqrt(3)/2; -1/2 -sqrt(3)/2];
grid3 = @(t) A.*cos(w*t + [0; -2*pi/3; 2*pi/3]);
i = [0; 0]; V = 190; old = [0; 0]; S = zeros(5, N); p = 0;
for k = 1:N
    t = (k-1)*Ts;
    S(:, k) = [i; T*grid3(t); V];
    if mod(k, 10) == 1, p = DCLink_PI(V); end
    [va, vb] = ctl(grid3(t), Ti*i, V, p);
    if delay, u = old; old = [va; vb]; else, u = [va; vb]; end
    s = u/V;
    for j = 1:ns
        i = i + h/9.5e-3*(T*grid3(t + (j-0.5)*h) - 0.34*i - s*V);
        V = V + h/220e-6*(1.5*(s.'*i) - V/140);
    end
end
S = S(:, end-999:end); x = (0:999)*Ts;
P = 1.5*sum(S(1:2, :).*S(3:4, :)); Q = 1.5*(S(4, :).*S(1, :) - S(3, :).*S(2, :));
amp = @(y) 2*abs(mean(y.*exp(-2j*w*x)));
F = abs(fft((Ti*S(1:2, :)).'));
G = abs(fft(S(1, :) + 1j*S(2, :))); neg = 100*G(996)/G(6);
Q0 = mean(Q); P2 = amp(P); Q2 = amp(Q); Vm = mean(S(5, :));
thd = 100*max(sqrt(sum(F(11:5:201, :).^2))./F(6, :));
end

function checkSector()
rng(1); w = 100*pi; Ts = 1e-4; L = 9.5e-3; R = 0.34; a = exp(2j*pi/3); err = 0; nOver = 0;
for n = 1:20000
    V = 100 + 300*rand; p = -900 + 1800*rand;
    e = (60 + 100*rand)*exp(2j*pi*rand); i = 7*rand*exp(2j*pi*rand);
    abc = @(x) real(x*[1; a'; a]);
    [va, vb] = M2PC_PQ(abc(e), abc(i), V, p, 0);
    pm = 10.5*abs(e); yt = (min(max(p, -pm), pm) + 1.5*e*conj(i))/2;
    e1 = e*exp(1j*w*Ts); i0 = (1 - R*Ts/L)*i + Ts/L*(e + e1)/2;
    u = L/Ts*(i0 - conj(yt/(1.5*e1)));
    d = abs(u)*sqrt(3)/V*cos(mod(angle(u), pi/3) - pi/6);      % d1 + d2
    nOver = nOver + (d > 1);
    err = max(err, abs(va + 1j*vb - u/max(d, 1)));
end
fprintf('Sector check: 20000 points, %d in over-modulation, largest voltage error %.1e V\n', nOver, err);
assert(err < 1e-6, 'J did not select the sector of the dead-beat voltage')
end
