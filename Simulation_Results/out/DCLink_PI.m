function Pref = DCLink_PI(Vdc)
%#codegen
% DC-link voltage controller: gives the active-power reference P* [W] for M2PC_PQ.
% Call it every 1 ms. Equation numbers refer to M2PC_PQ_Derivation.pdf.
%   Vdc  : DC-link voltage [V]
%   Pref : active-power reference [W], held between two calls

VDC_REF = 300;          % DC-link reference [V]
KP      = 4.147;        % eq. (12) [W/V]
KI      = 269.3;        % [W/(V s)]
Tv      = 1e-3;         % sampling period of this function [s]
P_MAX   = 1155;         % 1.5*110 V*7 A, eq. (13) [W]

persistent xi
if isempty(xi)
    xi = 0;
end

err = VDC_REF - double(Vdc(1));
P   = KP*err + xi;                          % eq. (11)
if abs(P) < P_MAX || P*err < 0              % anti-windup
    xi = xi + KI*Tv*err;
end
Pref = min(max(P, -P_MAX), P_MAX);
end
