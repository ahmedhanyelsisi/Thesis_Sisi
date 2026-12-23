# Figures of Chapter 6

`<C>` is `PI`, `M2PC` or `SolM2PC` (the proposed IOPC-M2PC, data in `Results/M2PC_Modified`).

| Script | Data folder | Files used by the chapter |
|---|---|---|
| photo, labels in `../Setup_Labelled_TikZ.tex` | `IMG_9274.DNG` | `Setup_Photo.jpg` |
| `extract_Exp_NormalOperation.m`, `extract_Exp_Idq.m` | `NormalOperation` | `Exp_<C>_SteadyState_*` |
| `extract_Exp_UnbalanceOperation.m` | `UnbalanceA` | `<C>_PhaseA_*` |
| `extract_Exp_UnbalanceOperation.m` | `UnbalanceBC` | `PI_PhaseBC_*`, `M2PC_UnbalanceBC_*`, `SolM2PC_UnbalanceBC_*` |
| `extract_Exp_LoadVariation.m` | `LoadStep280`/`LoadStep300` (LS1), `LoadStep122_5` (LS2) | `Exp_<C>_LS1_*`, `Exp_<C>_LS2_*` |
| `extract_Exp_NormalOperation.m`, `extract_Exp_Idq.m` | `ParameterUncertainty50down` (PV1), `50up` (PV2) | `Exp_<C>_PV1_*`, `Exp_<C>_PV2_*` |
| `extract_Exp_ExecutionTime.m` | `ExecutionTime*` | `Exp_<C>_ExecutionTime_ExecutionTime_Analysis` |

Not used on purpose: `Exp_SolM2PC_LS1_Full_Vdc`, `_Full_Idc`, `_Full_Idq` and `_Post_Vdc_FFT`. Their source files in
`Results/M2PC_Modified/LoadStep300` are copies of the M2PC ones, so they do not show the proposed controller.

The numbers of the tables and the text are in `../Exp_Values.tex`.
