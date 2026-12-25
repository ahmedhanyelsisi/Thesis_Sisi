% Self-check of M2PC_PQ.m on an averaged AFE model: balanced and unbalanced grid,
% with and without a one-sample delay. Sinusoidal = 0: P constant and Q zero.
% Sinusoidal = 1: currents sinusoidal and balanced, mean Q zero.
% Works on temporary copies, M2PC_PQ.m itself is not changed.
here = fileparts(mfilename('fullpath'));
src  = fileread(fullfile(here, 'M2PC_PQ.m'));
tmp  = tempname; mkdir(tmp); addpath(tmp);
clean = onCleanup(@() rmpath(tmp));
grids = [110 110 110; 110 90 130; 70 110 110];
for delay = 0:1
    name = sprintf('ctl_%d', delay);
    t = strrep(src, 'M2PC_PQ(Vabc', [name '(Vabc']);
    if delay, t = strrep(t, 'DELAY   = false;', 'DELAY   = true;'); end
    f = fopen(fullfile(tmp, [name '.m']), 'w'); fwrite(f, t); fclose(f); rehash
    for sinus = 0:1
    for g = 1:3
        clear(name)
        f = str2func(name);
        [Q0, P2, Q2, thd, neg, V] = runAFE(@(e, i, v) f(e, i, v, sinus), delay, grids(g, :).');
        fprintf(['Sinusoidal %d, delay %d, grid %3d/%3d/%3d V: mean Q %5.2f var, P(100 Hz) %4.1f W, ' ...
            'Q(100 Hz) %4.1f var, THD %5.2f %%, I-/I+ %4.2f %%, Vdc %6.2f V\n'], sinus, delay, grids(g, :), Q0, P2, Q2, thd, neg, V);
        % 10 W (1.5 % of P) per predicted Ts: rotating e is exact only for the positive sequence
        lim = 10*(1 + delay);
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
i = [0; 0]; V = 190; old = [0; 0]; S = zeros(5, N);
for k = 1:N
    t = (k-1)*Ts;
    S(:, k) = [i; T*grid3(t); V];
    [va, vb] = ctl(grid3(t), Ti*i, V);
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
