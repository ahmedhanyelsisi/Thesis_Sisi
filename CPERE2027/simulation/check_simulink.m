function check_simulink(work, cases, h)
% Repeats paper cases in Simulink with the power stage of MPC_Lab_AB.slx.
%   work : new folder for the model copy and the results (the original model is not changed)
%   cases: rows [mode dV Tstop], mode as in afe_ctrl.m
%   h    : solver step, 0.2e-6 s in the paper
here = fileparts(mfilename('fullpath')); root = fullfile(here,'..','..','Simulation_Results');
mkdir(work); cd(work); m = 'MPC_Lab_AB';
copyfile(fullfile(root,[m '.slx']),'.'); copyfile(fullfile(root,'PID_Lib.slx'),'.');
load_system(m); cl = [m '/SWC_MPCC/Current_Loop']; warning('off','all');
% controller
delete_line(cl,'Gain3/1','Goto29/1'); delete_line(cl,'Gain4/1','Goto32/1');
add_block('simulink/User-Defined Functions/MATLAB Function',[cl '/DCP']);
cfg = get_param([cl '/DCP'],'MATLABFunctionConfiguration');
cfg.FunctionScript = strrep(fileread(fullfile(here,'afe_ctrl.m')),char(13),'');
in = {'GridVoltage','GridCurrent'};
for g = 1:2
  add_block('simulink/Signal Routing/Mux',sprintf('%s/tM%d',cl,g),'Inputs','3');
  for p = 1:3
    b = sprintf('tF%d%d',g,p); add_block('simulink/Signal Routing/From',[cl '/' b],'GotoTag',['MPCC_f32' in{g} char(64+p)]);
    add_line(cl,[b '/1'],sprintf('tM%d/%d',g,p));
  end
  add_line(cl,sprintf('tM%d/1',g),sprintf('DCP/%d',g));
end
add_block('simulink/Signal Routing/From',[cl '/tFv'],'GotoTag','MPCC_f32DCLinkVoltage'); add_line(cl,'tFv/1','DCP/3');
add_block('simulink/Sources/Constant',[cl '/tMode'],'Value','0'); add_line(cl,'tMode/1','DCP/4');
add_line(cl,'DCP/1','Goto29/1'); add_line(cl,'DCP/2','Goto32/1');
% 2 us dead time: each gate turns on 2 us late
f = {'From30','From31','From37','From38','From39','From40'}; r = [m '/Three Phase Rectifier'];
for q = 1:6
  delete_line(m,[f{q} '/1'],sprintf('Three Phase Rectifier/%d',q)); d = sprintf('tD%d',q); a = sprintf('tA%d',q);
  add_block('simulink/Discrete/Delay',[m '/' d],'DelayLength',num2str(round(2e-6/h)),'SampleTime',num2str(h),'InitialCondition','0');
  add_block('simulink/Logic and Bit Operations/Logical Operator',[m '/' a],'Operator','AND');
  add_line(m,[f{q} '/1'],[d '/1']); add_line(m,[f{q} '/1'],[a '/1']); add_line(m,[d '/1'],[a '/2']); add_line(m,[a '/1'],sprintf('Three Phase Rectifier/%d',q));
end
% circuit of Table I
for q = 'abc', set_param([r '/RL' q],'Resistance','1','Inductance','20e-3'); end
set_param([r '/Cdc-Link'],'Capacitance','1200e-6','InitialVoltage','600'); set_param([r '/Load Change'],'Before','300','After','300');
set_param([m '/powergui'],'SampleTime',num2str(h)); set_param(m,'FixedStep',num2str(h));
t = {'Iabc','VDC'}; v = {'iabc','vdc'};
for n = 1:2
  add_block('simulink/Signal Routing/From',[m '/tF' v{n}],'GotoTag',t{n});
  add_block('simulink/Sinks/To Workspace',[m '/tW' v{n}],'VariableName',v{n},'SaveFormat','Array','Decimation',num2str(round(1e-6/h)),'MaxDataPoints','inf');
  add_line(m,['tF' v{n} '/1'],['tW' v{n} '/1']);
end
b = find_system(m,'LookUnderMasks','all','BlockType','Scope'); for p = 1:numel(b), try set_param(b{p},'Commented','on'); catch, end, end
for c = 1:size(cases,1)
  x = cases(c,:); out = sprintf('x%d_%d.mat',x(1),x(2)); if exist(fullfile(pwd,out),'file'), continue, end
  tic; set_param([cl '/tMode'],'Value',num2str(x(1)));
  A = 310.27 + [0 -x(2) x(2)]; s = {'va','vb','vc'}; for p = 1:3, set_param([m '/' s{p}],'Amplitude',num2str(A(p),8)); end
  o = sim(m,'StopTime',num2str(x(3)),'ReturnWorkspaceOutputs','on');
  iabc = double(o.iabc); vdc = double(o.vdc); save(out,'iabc','vdc','x'); fprintf('case %s: %.0f s\n',mat2str(x),toc);
end
close_system(m,0);
end
