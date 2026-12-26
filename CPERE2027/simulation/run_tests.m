function run_tests(keys, steps, smoke)
% Tests of the CPERE 2027 paper on copies of the two Simulink models.
%   keys  : {'smpc','spi'}  working copies of Copy_of_MPC_Lab_AB.slx and Copy_of_PI_Lab.slx, made here from Simulation_Results
%   steps : simulation step(s) in us, e.g. 1 or [1 0.5];  smoke : true for a 20 ms check
% Both models already hold the one-sample delay of the duty cycles; the controller has DELAY = true.
% Run it in an empty folder outside the repository: the .mat files take about 150 MB.
% This script adds the 2 us dead time, the grid, load and power tests, and the logging.
warning off
src = fullfile(fileparts(mfilename('fullpath')),'..','..','Simulation_Results');
F = {'smpc','Copy_of_MPC_Lab_AB'; 'spi','Copy_of_PI_Lab'; 'PID_Lib','PID_Lib'};
for q = 1:3, if ~isfile([F{q,1} '.slx']), copyfile(fullfile(src,[F{q,2} '.slx']),[F{q,1} '.slx']); end, end   % the originals are never changed
for st = steps
  for Lh = [20 30]    % inductance used by the controller [mH]; the filter stays at 20 mH
    for k = 1:numel(keys)
      try, oneCase(keys{k}, st, smoke, Lh); catch err, fprintf('ERR %s L=%d: %s\n', keys{k}, Lh, getReport(err,'extended','hyperlinks','off')); end
      bdclose(keys{k});
    end
  end
end
end

function oneCase(m, us, smoke, Lh)
load_system(m); hs = sprintf('%.10g',us*1e-6); set_param(m,'FixedStep',hs); set_param([m '/powergui'],'SampleTime',hs);
sc = find_system(m,'LookUnderMasks','all','BlockType','Scope');
for k=1:numel(sc), try set_param(sc{k},'Commented','on'); catch, end, end
isM = strcmp(m,'smpc');
if isM, S = [m '/SWC_MPCC']; dP = 600; else, S = [m '/SWC_PI']; dP = 600/(1.5*220*sqrt(2)); end
R = [m '/Three Phase Rectifier'];
set_param([R '/Cdc-Link'],'InitialVoltage','537');
% 2 us turn-on delay on all six gates
  for g = 1:6
    lh = get_param(sprintf('%s/PWM%d',R,g),'LineHandles'); dst = get_param(lh.Outport,'DstPortHandle'); delete_line(lh.Outport);
    D = add_block('simulink/Discrete/Delay',sprintf('%s/DTd%d',R,g),'DelayLength',num2str(round(2/us)),'SampleTime',hs,'InitialCondition','0');
    A = add_block('simulink/Logic and Bit Operations/Logical Operator',sprintf('%s/DTa%d',R,g),'Operator','AND');
    src = get_param(sprintf('%s/PWM%d',R,g),'PortHandles'); pd = get_param(D,'PortHandles'); pa = get_param(A,'PortHandles');
    add_line(R,src.Outport,pd.Inport); add_line(R,src.Outport,pa.Inport(1)); add_line(R,pd.Outport,pa.Inport(2));
    for q = 1:numel(dst), add_line(R,pa.Outport,dst(q)); end
  end
% the one-sample delay must already be in the model
nD = numel(find_system([S '/Current_Loop'],'SearchDepth',1,'RegExp','on','BlockType','^Delay$','DelayLength','^1$','InitialCondition','^0(\.0)?$'));
fprintf('%s: %d one-sample delay blocks on the duty cycles\n', m, nD); assert(nD==3,'duty-cycle delay missing');
if isM
  ch = find(sfroot,'-isa','Stateflow.EMChart','Path',[S '/Current_Loop/MATLAB Function']);
  assert(~isempty(regexp(ch.Script,'DELAY\s*=\s*true','once')),'DELAY must be true');
end
if Lh ~= 20
% controller inductance estimate
if isM
  ch = find(sfroot,'-isa','Stateflow.EMChart','Path',[S '/Current_Loop/MATLAB Function']);
  s = regexprep(ch.Script,'L\s*=\s*20e-3',sprintf('L       = %de-3',Lh)); assert(~strcmp(s,ch.Script),'L not found'); ch.Script = s;
else
  LC = find_system([S '/Current_Loop'],'LookUnderMasks','all','BlockType','Constant','Value','single(20e-3)'); assert(numel(LC)==1,'L constant');
  set_param(LC{1},'Value',sprintf('single(%de-3)',Lh));
  kp = sprintf('single(%.10g)',2*pi*100*Lh*1e-3);
  set_param([S '/Current_Loop/PI_DGridCurrent/Constant2'],'Value',kp); set_param([S '/Current_Loop/PI_QGridCurrent/Constant8'],'Value',kp);
  fprintf('spi: decoupling L = %d mH, current Kp = %s\n', Lh, kp);
end
end
% hold the voltage-loop output and add a step (power-step test only); counted in current-loop calls
C = [S '/Current_Loop'];
if isM, ip = [C '/MPCC_f32DGridCurrentReference']; else, ip = [C '/PI_f32DGridCurrentReference']; end
lh = get_param(ip,'LineHandles'); dst = get_param(lh.Outport,'DstPortHandle'); delete_line(lh.Outport);
B = @(lib,n,varargin) add_block(lib,[C '/' n],varargin{:});
B('simulink/Discrete/Unit Delay','CntZ','SampleTime','-1');
B('simulink/Sources/Constant','One','Value','1'); B('simulink/Math Operations/Sum','Cnt','Inputs','++');
for q = {'Hold','Up','Down'}
  B('simulink/Sources/Constant',['N' q{1}],'Value','1e9');
  B('simulink/Logic and Bit Operations/Relational Operator',['C' q{1}],'Operator','>=');
end
B('simulink/Signal Routing/Switch','HoldSw','Criteria','u2 ~= 0'); B('simulink/Discrete/Unit Delay','HoldZ','SampleTime','-1');
B('simulink/Sources/Constant','Zero','Value','single(0)'); B('simulink/Sources/Constant','DP','Value',sprintf('single(%.10g)',dP));
B('simulink/Signal Routing/Switch','SwUp','Criteria','u2 ~= 0'); B('simulink/Signal Routing/Switch','SwDn','Criteria','u2 ~= 0');
B('simulink/Math Operations/Sum','AddStep','Inputs','++-','OutDataTypeStr','single','InputSameDT','off');
h = @(n) get_param([C '/' n],'PortHandles'); L = @(a,b,k) add_line(C,h(a).Outport(1),h(b).Inport(k));
L('CntZ','Cnt',1); L('One','Cnt',2); L('Cnt','CntZ',1);
for q = {'Hold','Up','Down'}, L('Cnt',['C' q{1}],1); L(['N' q{1}],['C' q{1}],2); end
ph = get_param(ip,'PortHandles');
L('HoldZ','HoldSw',1); L('CHold','HoldSw',2); add_line(C,ph.Outport,h('HoldSw').Inport(3)); L('HoldSw','HoldZ',1);
L('DP','SwUp',1); L('CUp','SwUp',2); L('Zero','SwUp',3); L('DP','SwDn',1); L('CDown','SwDn',2); L('Zero','SwDn',3);
L('HoldSw','AddStep',1); L('SwUp','AddStep',2); L('SwDn','AddStep',3);
sm = h('AddStep'); for q = 1:numel(dst), add_line(C,sm.Outport,dst(q)); end
for q = {'Vabc','Iabc','VDC'}
  add_block('simulink/Signal Routing/From',[m '/F_' q{1}],'GotoTag',q{1});
  add_block('simulink/Sinks/To Workspace',[m '/W_' q{1}],'VariableName',['w' q{1}],'SaveFormat','Array','Decimation',num2str(round(2/us)));
  add_line(m,['F_' q{1} '/1'],['W_' q{1} '/1']);
end
tests = {'bal',0,1.1; 'u30',30,0.5; 'u76',76,0.5; 'pstep',0,0.36};
if us ~= 1, tests = tests(1:3,:); tests{1,3} = 0.5; end
if Lh ~= 20, tests = {'bal',0,0.5}; end
if smoke, tests = {'u76',76,0.02}; end
for n = 1:size(tests,1)
  [name,dV,T] = tests{n,:};
  set_param([m '/vb'],'Amplitude',sprintf('220*sqrt(2)-%d',dV));
  set_param([m '/vc'],'Amplitude',sprintf('220*sqrt(2)+%d',dV));
  if strcmp(name,'bal'), set_param([R '/Load Change'],'Time','0.5','After','450'); else, set_param([R '/Load Change'],'Time','1e6','After','300'); end
  c = [1e9 1e9 1e9]; if strcmp(name,'pstep'), c = [3301 3351 3501]; end
  set_param([C '/NHold'],'Value',num2str(c(1))); set_param([C '/NUp'],'Value',num2str(c(2))); set_param([C '/NDown'],'Value',num2str(c(3)));
  tic; so = sim(m,'StopTime',num2str(T));
  v = so.get('wVabc'); i = so.get('wIabc'); d = so.get('wVDC');
  tag = sprintf('%s step=%gus L=%d %-5s', m, us, Lh, name);
  if smoke
    fprintf('%s ok: N=%d Vdc %.1f..%.1f Imax %.1f (%.0f s)\n', tag, numel(d), min(d), max(d), max(abs(i(:))), toc); continue
  end
  save(sprintf('r_%s_L%d_%s_%d.mat',m,Lh,name,round(1000*us)),'v','i','d');
  ts = 2e-6; tm = (0:numel(d)-1)'*ts; at = @(a,b) tm>=a-ts/2 & tm<b-ts/2;
  switch name
    case 'pstep'
      p = movmean(sum(v.*i,2),50);
      for e = [1 -1]
        if e>0, t0=0.335; t1=0.35; else, t0=0.35; t1=0.36; end
        p0 = mean(p(at(t0-0.004,t0))); w = p(at(t0,t1)); goal = p0 + e*600;
        r = find(e*(w-p0) >= 570, 1); pf = mean(w(end-1500:end));
        out = find(abs(w-pf) > 30, 1, 'last');
        fprintf('%s step%+d: t95 %.2f ms, last outside 5%% band %.2f ms, peak beyond %.0f W, final step %.0f W\n', tag, e*600, ...
          (min([r Inf])-1)*ts*1e3, max([out 0])*ts*1e3, max(e*(w-pf)), e*(pf-p0));
      end
    otherwise
      if strcmp(name,'bal') && T>1, win = [0.3 0.5; 0.9 1.1]; lab = {'300ohm','450ohm'}; else, win = [0.3 0.5]; lab = {'300ohm'}; end
      for q = 1:size(win,1)
        x = at(win(q,1),win(q,2)); X = fft(i(x,:)); F = abs(X); Nx = sum(x);
        thd = @(hm) 100*max(sqrt(sum(F(21:10:hm*10+1,:).^2,1))./F(11,:));
        a = exp(2j*pi/3); Y = X(11,:); I2 = 100*abs(Y*[1; a^2; a])/abs(Y*[1; a; a^2]);
        pw = sum(v(x,:).*i(x,:),2);
        fprintf('%s %s: THD50k %.2f THD2-50 %.2f I1 %.2f-%.2f A I2 %.2f%% P %.0f W (ripple100Hz %.0f W) Vdc %.1f %.1f..%.1f\n', tag, lab{q}, ...
          thd(1000), thd(50), min(F(11,:))*2/Nx, max(F(11,:))*2/Nx, I2, mean(pw), abs(sum(pw.*exp(-2j*pi*100*tm(x))))*2/Nx, mean(d(x)), min(d(x)), max(d(x)));
      end
      if strcmp(name,'bal') && T>1
        dm = movmean(d,50); x = at(0.5,1.1); w = dm(x); o = find(abs(w-600)>1,1,'last');
        fprintf('%s loadstep: Vdc peak %.2f V (rise %.2f), back within 1 V after %.3f s; start peak current %.1f A, start Vdc peak %.1f\n', tag, max(w), max(w)-600, max([o 0])*ts, max(max(abs(i(at(0,0.3),:)))), max(d(at(0,0.3))));
      end
  end
end
end
