function run_tests(keys, steps, smoke, only)
% Tests of the dq version of the CPERE 2027 paper on copies of the two Simulink models.
% The alpha-beta controller in the copy is replaced by M2PC_PQ_dq.m from this folder.
%   keys  : {'smpc','spi'}  working copies of Copy_of_MPC_Lab_AB.slx and Copy_of_PI_Lab.slx, made here from Simulation_Results
%   steps : simulation step(s) in us, e.g. 1 or [1 0.5];  smoke : true for a 20 ms check
%   only  : optional, names of the tests to run, e.g. {'pstep','L10'}
% Both models already hold the one-sample delay of the duty cycles; the controller has DELAY = true.
% Run it in an empty folder outside the repository: the .mat files take about 150 MB.
% This script adds the 2 us dead time, the grid, load and power tests, and the logging.
warning off
if nargin < 4, only = {}; end
src = fullfile(fileparts(mfilename('fullpath')),'..','..','Simulation_Results');
F = {'smpc','Copy_of_MPC_Lab_AB'; 'spi','Copy_of_PI_Lab'; 'PID_Lib','PID_Lib'};
for q = 1:3, if any(strcmp(F{q,1},[keys {'PID_Lib'}])) && ~isfile([F{q,1} '.slx']), copyfile(fullfile(src,[F{q,2} '.slx']),[F{q,1} '.slx']); end, end   % the originals are never changed
for st = steps
  for Lh = [20 30 10]    % inductance used by the controller [mH]; the filter stays at 20 mH
    if Lh ~= 20 && ~isempty(only) && ~any(strcmp(only,sprintf('L%d',Lh))), continue, end
    if Lh == 20 && ~isempty(only) && all(startsWith(only,'L')), continue, end
    for k = 1:numel(keys)
      try, oneCase(keys{k}, st, smoke, Lh, only); catch err, fprintf('ERR %s L=%d: %s\n', keys{k}, Lh, getReport(err,'extended','hyperlinks','off')); end
      bdclose(keys{k});
    end
  end
end
end

function oneCase(m, us, smoke, Lh, only)
load_system(m); hs = sprintf('%.10g',us*1e-6); set_param(m,'FixedStep',hs); set_param([m '/powergui'],'SampleTime',hs);
sc = find_system(m,'LookUnderMasks','all','BlockType','Scope');
for k=1:numel(sc), try set_param(sc{k},'Commented','on'); catch, end, end
isM = strcmp(m,'smpc');
if isM, S = [m '/SWC_MPCC']; else, S = [m '/SWC_PI']; end
R = [m '/Three Phase Rectifier'];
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
  ch.Script = fileread(fullfile(fileparts(mfilename('fullpath')),'M2PC_PQ_dq.m'));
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
% power-step test: inside the current loop, a switch replaces the voltage-loop output by a given P*
C = [S '/Current_Loop'];
if isM, ip = [C '/MPCC_f32DGridCurrentReference']; else, ip = [C '/PI_f32DGridCurrentReference']; end
FW = @(p,v) add_block('simulink/Sources/From Workspace',p,'VariableName',v,'SampleTime',hs,'Interpolate','off','OutputAfterFinalValue','Holding final value','ZeroCross','off');
lh = get_param(ip,'LineHandles'); dst = get_param(lh.Outport,'DstPortHandle'); delete_line(lh.Outport);
add_block('simulink/Signal Routing/Switch',[C '/PsetSw'],'Criteria','u2 ~= 0'); w = get_param([C '/PsetSw'],'PortHandles');
for q = {'Pset','Pon'}
  FW([S '/' q{1} 'D'],q{1}); add_block('simulink/Signal Attributes/Data Type Conversion',[S '/' q{1} 'S'],'OutDataTypeStr','single'); add_line(S,[q{1} 'D/1'],[q{1} 'S/1']);
  add_block('simulink/Sources/In1',[C '/' q{1} 'In']); add_line(S,[q{1} 'S/1'],sprintf('Current_Loop/%s',get_param([C '/' q{1} 'In'],'Port')));
end
add_line(C,'PsetIn/1','PsetSw/1'); add_line(C,'PonIn/1','PsetSw/2'); a = get_param(ip,'PortHandles'); add_line(C,a.Outport,w.Inport(3));
for q = 1:numel(dst), add_line(C,w.Outport,dst(q)); end
% load resistance from the variable Rl
lh = get_param([R '/Load Change'],'LineHandles'); dst = get_param(lh.Outport,'DstPortHandle'); delete_line(lh.Outport);
FW([R '/RlD'],'Rl'); a = get_param([R '/RlD'],'PortHandles'); for q = 1:numel(dst), add_line(R,a.Outport,dst(q)); end
for q = {'Vabc','Iabc','VDC'}
  add_block('simulink/Signal Routing/From',[m '/F_' q{1}],'GotoTag',q{1});
  add_block('simulink/Sinks/To Workspace',[m '/W_' q{1}],'VariableName',['w' q{1}],'SaveFormat','Array','Decimation',num2str(round(2/us)));
  add_line(m,['F_' q{1} '/1'],['W_' q{1} '/1']);
end
tests = {'bal',0,1.1; 'mild',30,0.5; 'severe',76,0.5; 'pstep',0,0.445; 'l200',0,1.1; 'start',0,0.45};   % name, dV [V], length [s]; mild and severe unbalance; bal and l200 have a load step at 0.5 s
if ~isM, tests = tests(1:5,:); end                               % the start from 0 V is shown for the proposed controller only
if us ~= 1, tests = tests(1:3,:); tests{1,3} = 0.5; end
if Lh ~= 20, tests = {'bal',0,0.5}; elseif ~isempty(only), tests = tests(ismember(tests(:,1),only),:); end
if smoke, tests = {'severe',76,0.02}; end
for n = 1:size(tests,1)
  [name,dV,T] = tests{n,:};
  V0 = '537'; if strcmp(name,'start'), V0 = '0'; end             % empty capacitor in the start test only
  set_param([R '/Cdc-Link'],'InitialVoltage',V0);
  set_param([m '/vb'],'Amplitude',sprintf('220*sqrt(2)-%d',dV));
  set_param([m '/vc'],'Amplitude',sprintf('220*sqrt(2)+%d',dV));
  Rl = [0 300]; Pon = [0 0]; Pset = [0 0];
  if strcmp(name,'bal'), Rl = [0 300; 0.5 400]; end
  if strcmp(name,'l200'), Rl = [0 300; 0.5 200]; end
  if strcmp(name,'pstep')            % no load and P* = 0 for 80 ms, so that the integral parts of PI-VOC settle, then 300 ohm and P* = Pn for 15 ms, then no load and P* = 0
    if isM, Pn = 1316; else, Pn = 1208; end                      % output of the voltage loop at 300 ohm in normal operation; both then draw 1220 W
    t0 = 0.33; Pon = [0 0; t0 1]; Pset = [0 0; t0 0; t0+0.08 Pn; t0+0.095 0]; Rl = [0 300; t0 1e6; t0+0.08 300; t0+0.095 1e6];
    if ~isM, Pset(:,2) = Pset(:,2)/(1.5*220*sqrt(2)); end        % PI-VOC uses id*
  end
  x = {Rl, Pon, Pset}; nm = {'Rl','Pon','Pset'};
  for q = 1:3, x{q}(2:end,1) = x{q}(2:end,1) - us*0.5e-6; assignin('base',nm{q},x{q}); end
  tic; so = sim(m,'StopTime',num2str(T));
  v = so.get('wVabc'); i = so.get('wIabc'); d = so.get('wVDC');
  tag = sprintf('%s step=%gus L=%d %-5s', m, us, Lh, name);
  if smoke
    fprintf('%s ok: N=%d Vdc %.1f..%.1f Imax %.1f (%.0f s)\n', tag, numel(d), min(d), max(d), max(abs(i(:))), toc); continue
  end
  save(sprintf('r_%s_L%d_%s_%d.mat',m,Lh,name,round(1000*us)),'v','i','d');
  fprintf('%s done, Vdc %.1f..%.1f, %.0f s\n', tag, min(d(round(end/2):end)), max(d(round(end/2):end)), toc);   % process.py calculates the results
end
end
