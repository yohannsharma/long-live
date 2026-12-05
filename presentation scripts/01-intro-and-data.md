# 1. Intro and data: Yohann (slides 1–4, about 2.5 min)

---

## Slide 1: Title

**Slide:** "Predicting Life Expectancy Using World Development Indicators". CptS 475 final project, Team Long Live Humanity: Michael Ramsay, Josh Burk, Yohann Sharma.

**Say:**

> Hi, we're Team Long Live Humanity: I'm Yohann, and I'm here with Josh and Michael. Our project asks how well we can predict a country's life expectancy from a handful of economic, education, health and population numbers, and which of those numbers actually matter.

**Notes:**
- Aiden Boyer started the project with us and dropped the class. His early EDA work (#1, #2, PR #38) is in the repo. Only mention him if it comes up, e.g. in the contributions slide.

---

## Slide 2: The question

**Slide:** The research question, then the four indicators with an icon or label for each: GDP per capita (economic), secondary school enrollment (education), under-5 mortality (health), population (demographic).

**Say:**

> Our research question is: how accurately can we predict life expectancy across countries using World Bank development indicators, and which indicators are the most important?
>
> We picked one indicator from each area. GDP per capita for the economy. Secondary school enrollment for education. Under-5 mortality, meaning how many kids per thousand die before age five, for health. And population size for demographics.
>
> We also wanted to know whether fancier models are actually worth it compared to a simple straight-line regression.

**Notes:**
- WDI codes, if anyone asks: life expectancy SP.DYN.LE00.IN, GDP per capita NY.GDP.PCAP.KD (constant US dollars), secondary enrollment SE.SEC.ENRR (gross), under-5 mortality SH.DYN.MORT, population SP.POP.TOTL.
- **Gross enrollment** can be above 100%, because it counts every student enrolled, including older students repeating grades, and divides by the official school-age population.

---

## Slide 3: The data

**Slide:** A funnel. World Bank WDI, every country, 2000–2019 → remove aggregates ("World", "Euro area") → drop countries missing more than 30% of any indicator → fill short gaps → **127 countries, 2,409 country-years**.

**Say:**

> Our data is the World Bank's World Development Indicators, from 2000 to 2019, downloaded straight into R.
>
> Real-world data has holes, so cleaning took some decisions. We removed regional totals like "World" so only real countries were left. We dropped any country missing more than 30 percent of an indicator, and we filled in gaps of three years or less within a country.
>
> That leaves 127 countries and about 2,400 country-years. The big loss was education: of the 89 countries we dropped, 77 went because their secondary enrollment data was too patchy. That includes the United States, which we come back to later as a case study.

**Notes:**
- Counts: `countries_dropped.csv` lists 89 countries dropped from the main dataset; 77 of them for secondary enrollment. Main dataset: 127 countries, 2,409 rows (1,828 train / 581 test).
- **Why keep secondary enrollment** if it costs so many countries? Primary enrollment correlates only 0.11 with life expectancy, because almost every country is near 100%. Secondary enrollment correlates 0.81. With primary, education would look unimportant because of the measure, not the relationship. (README, "Decision 2026-10-28".)
- **Robustness datasets** that bring countries back: `prim` (primary enrollment, 155 countries), `noedu` (no education indicator, 189), `gap7` (fill gaps up to 7 years, 147, includes the US). These are #29.
- **US:** secondary enrollment missing in 12 of 20 years. It has 8 complete years (2005, 2013–2019), used in the case studies.
- **Outliers:** unusual values are flagged (`outliers_flagged.csv`) but kept. Most are real events: Haiti 2010 earthquake, Myanmar 2008 cyclone.

---

## Slide 4: What the data looks like

**Slide:** `output/figures/scatter_predictors.png` (life expectancy against each predictor).

**Say:**

> Here's life expectancy against each predictor. Two things jump out.
>
> First, child mortality, GDP and education are all strongly tied to life expectancy. Child mortality is the tightest, with a correlation of minus 0.91.
>
> Second, none of these are straight lines. Look at child mortality: life expectancy drops fast at first, then levels off. GDP flattens out at the top: going from 20 to 40 thousand dollars per person barely moves life expectancy.
>
> Those curves are going to matter. A straight-line model will miss them, and that's exactly what we saw.
>
> One more thing: the three strong predictors move together. Richer countries have more kids in school and fewer child deaths. That makes it hard to say which one is doing the work, and it comes back when we get to feature importance.

**Notes:**
- Correlations with life expectancy (`correlation_matrix.csv`): under-5 mortality −0.91, log GDP per capita 0.83, secondary enrollment 0.81, log population −0.14, year 0.23.
- The three strong predictors correlate 0.76–0.84 with each other.
- GDP: each doubling of income goes with about 3.4 more years. Mean life expectancy 79.1 at $20–40K vs. 80.7 above $40K.
- Points well below the curve: southern and eastern Africa (South Africa, Eswatini, Namibia), where HIV/AIDS lowers life expectancy more than child mortality shows. These become our worst misses later.
- Trend: life expectancy rose in every income group from 2000 to 2019; low-income countries gained the most (+10.6 years). The test years average higher than the training years, which matters later.
