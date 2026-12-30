# Data, verification and limitations

[Experiment directory](Experiments.md) · [Technical report](Technical_Report.pdf) · [MATLAB workflow](MATLAB_Simulink_Guide.pdf)

## Select a record

Start at [Captures.csv](../Audit/Captures.csv). Follow the File field from the repository root. The case and capture labels distinguish historical runs, retries, the separate RC repeat and four RLC timestamp trials. Keep the 100 µs and 50 µs sine tests separate, even where an earlier source used a different test number. The same test with and without timestamp logging is two acquisitions. A new suite run writes into results and never becomes archived evidence automatically.

| Source | Coverage | What can be checked |
| --- | --- | --- |
| [Short captures](../Audit/Captures.csv) | 61 records, including 51 matched MAT/CSV pairs | Model trajectories, execution channel and timestamp differences where logged. The other ten use the available MAT or CSV. |
| [Offline study](../Audit/Offline_Study.csv) | Eight simulations, four systems at two steps | Analytical samples against the Simulink output on the model grid |
| [Power tracking](../Audit/Tracking.csv) | Different modes, cases and time windows | Mean, extrema, integrated averages and RMSE of active and reactive power |
| [Phasors](../Audit/Phasors.csv) | Tests 09–11 | Switching counts, RMS, fundamental components and phase lag |
| [Clock probes](../Audit/Timer_Check.csv) | 3 preliminary readings and sweeps of 24 and 21 | Elapsed time per tick. The baseline and earlier 24-trial CSVs duplicate the first sweep. |
| [Long-run check](../Audit/Long_Run_Check.csv) | 180 one-second blocks in three runs | Pooled means, RMS, maxima and the counts available at both resolutions |
| [Published decimals](../Audit/Original_Table_Check.csv) | 506 selected decimal entries, including repeated values | 502 agree to the printed precision. Three means in 01 and one RMSE in 02 differ at floating-point scale. |

Raw MAT files are version 5 signal structures. The supplied reader supports this particular data layout. It is not a general MAT importer. For extended trials, only [run totals](../Experiments/timing/runs.csv) and [one-second statistics](../Experiments/timing/seconds.csv) were supplied. Their raw time series, host metadata and electrical records are unavailable. Full-run percentiles, maximum cumulative phase error and the 1 ms count cannot be reconstructed from block statistics.

## Definitions

- **Timing** uses microseconds unless the column says otherwise. Compute time refers to the previous step. Remove the initial placeholder only. Use consecutive timestamps in seconds, multiply their differences by one million, and subtract the requested period to form signed interval error J. The absolute 99th percentile uses nearest rank. Drift is timestamp span minus interval count times the target period. Compute margin equals target period minus peak compute time.
- **Electrical variables** are simulated throughout. Pointwise errors compare with known analytical signals or exact held-switch references at saved model times. A 100 ms run at 100 µs has 1,001 points and 1,000 intervals. Comparisons with a shorter run use shared samples. The original RLC offline run spans 10 ms. Its separate Study dataset spans 100 ms.
- **Control** uses eight binary words, with p in W and signed q in var. Tracking windows include the left endpoint and omit the right endpoint. The full window is [0,100) ms. The compensation statistic is 100 × (1 − compensated RMSE / delayed RMSE). The controller and grid are mathematical models. A queued switch command is one nominal step. It does not measure a communication link.
- **Verification** checks primary paired channels within an absolute tolerance of 10⁻⁸ in the units being compared. This measures serialization consistency. Plant residual, prediction cost and power integration checks are separate. Missing values are blank. Rounding can affect negligible sine errors and their peak locations.

## Failures retained in the interpretation

The first startup example was initially unavailable by direct lookup. The later observation is documented in 00 with no invented model or raw capture. Earlier 50 µs attempts encountered a kernel-handle denial, a missing build rule and two invalid timestamp checks. A successful export alone could not establish 20 kHz. The complete Test 02 report describes the outcomes. Machine-specific diagnostics, workstation account details and private correspondence have been left out of the public tree.

No validated real-time performance was found for the 50 µs passive network files. The 20 µs code branch is a capability of the clock probe and does not document a completed benchmark. No physical I/O, external controller or hard real-time qualification was established.

## Verify the published version

Use a fresh Python 3.12 environment. The verification script checks paths and hashes for 215 input files. The validation script uses a temporary copy of numerical inputs and source PDFs. It compares all seven derived tables, regenerates the two README charts and reports mismatches without overwriting the checked-in results.

```sh
python Audit/verify.py
python -m pip install -r requirements.txt
python Audit/validate.py
```

Validation compares derived numeric values with relative tolerance 10⁻⁸ and absolute tolerance 10⁻¹¹, or 10⁻⁹ for the PDF crosswalk. Peak-error time is ignored for signals with error below 10⁻¹². The crosswalk separately checks printed rounding, and flags differences above floating-point scale. PDF parsing targets the layout of the 13 original reports. Inspect those reports if you change the parser.

## Rebuild in a disposable copy

The following procedures replace derived files. Use the same data and keep the original copy for comparison. Document rendering requires Calibri, Calibri Bold and Consolas. The default directory is the Windows Fonts directory. Set DPC_FONTS to a directory with licensed calibri.ttf, calibrib.ttf and consola.ttf files if necessary. The extra historical timing plot script requires Matplotlib and is independent of the two README figures.

```sh
python -m pip install -r requirements-reports.txt
python Audit/recompute.py
python Audit/check_tables.py
python Audit/figures.py
python Audit/reports.py
python Audit/overview.py
```

The Python scripts do not start MATLAB. Rebuilding documents can change file metadata. The integrity list covers the archived inputs, not generated PDFs or Word files. A clean run of the GitHub workflow checks the archived evidence only. A passing workflow cannot certify kernel availability or timing.

## Source boundaries

The primary English edition consolidates the 13 source PDFs and numerical archives from Farhood DPC with the supplied portable suite and timing summaries credited to Alborz Seifaei. Original PDFs under Experiments/docs/reports retain their historical language and branding. English PDFs and editable Word files are indexed separately. Earlier distributions, redundant reports, support correspondence, build products, private inventories and unrelated media are intentionally outside this edition. The full private research archive is kept separately. No independent second operator is inferred from filenames, shared results or repeated trials.


## Public-edition smoke test

In a separate MATLAB R2024b working copy, the Test 01 offline runner created a 1,001-point Samples.csv identical byte for byte to the archived primary offline capture. The session ended during compilation of the native report ZIP. Its Finished.mat marker was absent. The native report archive and remaining offline runs were not verified in that session. No new desktop kernel run was requested or performed. The packaged PDFs, Word documents and Python evidence checks are independent of that interrupted MATLAB report export.
