# The Cognitive Paradox of Generative AI: presentation and code

Final presentation for Business Research Methods (Keimyung University, December 2026).

- **Presentation:** https://shakhnrt.github.io/brm-presentation/ (arrow keys or click to advance, N for speaker notes)
- **Code** (`code/`):
  - `build_form.gs`: Google Apps Script that builds the four-language survey in Google Forms
  - `analysis.R`: screening, reliability (Cronbach's alpha, Spearman-Brown), Harman's test, mediation in lavaan with 5,000 bootstrap resamples, robustness checks
  - `validity.R`: confirmatory factor analysis, composite reliability, AVE, Fornell-Larcker, HTMT
  - `make_figures.R`: figures for the paper

The survey data are not included. Participants were told their answers would be reported only in aggregate, so the code is shared without the dataset and will not run on its own.
