"""Closed-loop frequency responses of the AFE controllers (Chapter 2).

Generates the data files plotted by CurrentControllerBodePlot.tex and
VdcControllerBodePlot.tex. Only the Python standard library is used.

System parameters: Table "Load and Active Front-End Rectifier parameters".
Controller design: Sections on the series PI dq-current controllers and the
series PI DC-link voltage controller (pole cancellation).

Run from this folder:  python bode_data.py
"""
import cmath
import math
import os

HERE = os.path.dirname(os.path.abspath(__file__))

# --- System parameters (Table 2.2) -----------------------------------------
V_grid = 110.0      # grid phase-voltage amplitude [V]
V_dc   = 300.0      # DC-link voltage [V]
R      = 0.34       # boost inductor resistance [Ohm]
L      = 0.0095     # boost inductor inductance [H]
C      = 220e-6     # DC-link capacitance [F]
R_l    = 140.0      # nominal load resistance [Ohm]

# --- Current controllers (series PI, pole cancellation) --------------------
f_ci  = 100.0
w_ci  = 2 * math.pi * f_ci
kp_i  = L * w_ci          # [Ohm]
ki_i  = R / L             # series-PI zero [rad/s]

# --- DC-link voltage controller (series PI, pole cancellation) -------------
f_cv  = 10.0
w_cv  = 2 * math.pi * f_cv
V_sd  = V_grid                       # amplitude-invariant Park transform
P     = V_dc ** 2 / R_l
I_d   = 2 * P / (3 * V_sd)
kp_v  = 2 * w_cv * C * V_dc / (3 * V_sd)
ki_v  = 2 / (R_l * C)


def logspace(f0, f1, n):
    a, b = math.log10(f0), math.log10(f1)
    return [10 ** (a + (b - a) * k / (n - 1)) for k in range(n)]


def unwrap_deg(phases):
    out, offset, prev = [], 0.0, None
    for p in phases:
        if prev is not None:
            d = p + offset - prev
            if d > 180:
                offset -= 360
            elif d < -180:
                offset += 360
        val = p + offset
        out.append(val)
        prev = val
    return out


def write(name, freqs, responses, header):
    mags = [[20 * math.log10(abs(T)) for T in resp] for resp in responses]
    phs = [unwrap_deg([math.degrees(cmath.phase(T)) for T in resp]) for resp in responses]
    path = os.path.join(HERE, name)
    with open(path, "w") as fh:
        fh.write(header + "\n")
        for k, f in enumerate(freqs):
            row = [f"{f:.6e}"]
            for m, p in zip(mags, phs):
                row += [f"{m[k]:.6f}", f"{p[k]:.6f}"]
            fh.write(" ".join(row) + "\n")
    print("wrote", path)


def current_loop(s, axis):
    plant = 1 / (L * s + R)                 # G_i(s), identical on both axes
    ctrl = kp_i * (s + ki_i) / s            # series PI
    Lo = ctrl * plant
    return Lo / (1 + Lo)


def voltage_loop_design(s):
    K_v = 3 * V_sd * R_l / (4 * V_dc)
    tau_v = R_l * C / 2
    Lo = kp_v * (s + ki_v) / s * K_v / (tau_v * s + 1)
    return Lo / (1 + Lo)


def voltage_loop_full(s):
    G_full = 1.5 * (V_sd - 2 * R * I_d - s * L * I_d) / (s * C * V_dc + 2 * V_dc / R_l)
    G_inner = w_ci / (s + w_ci)
    Lo = kp_v * (s + ki_v) / s * G_inner * G_full
    return Lo / (1 + Lo)


if __name__ == "__main__":
    f = logspace(1e0, 1e4, 600)
    s = [2j * math.pi * x for x in f]
    write("current_cl.dat", f,
          [[current_loop(x, "d") for x in s], [current_loop(x, "q") for x in s]],
          "f magd phd magq phq")

    f = logspace(1e-1, 1e3, 600)
    s = [2j * math.pi * x for x in f]
    write("vdc_cl.dat", f,
          [[voltage_loop_design(x) for x in s], [voltage_loop_full(x) for x in s]],
          "f magdes phdes magfull phfull")

    print(f"kp_i={kp_i:.4f} Ohm, ki_i={ki_i:.4f} rad/s, kp_v={kp_v:.5f} A/V, ki_v={ki_v:.4f} 1/s")
