# Data

The analysis expects one file, `data/kenya_inflation.csv`, with two columns:

| column      | description                                             |
|-------------|---------------------------------------------------------|
| `date`      | first day of the month, e.g. `2010-01-01`               |
| `inflation` | Kenya headline 12-month inflation rate, per cent        |

Example of the format (these rows only illustrate the layout, not real values):

```
date,inflation
2010-01-01,0.00
2010-02-01,0.00
```

## Where the data comes from

- **Central Bank of Kenya, Inflation Rates page:** https://www.centralbank.go.ke/inflation-rates/
  (a table of year, month, annual average inflation and 12-month inflation, compiled from KNBS data)
- **Kenya National Bureau of Statistics (KNBS):** monthly "Consumer Price Indices and Inflation Rates"
  releases at https://repository.knbs.or.ke, useful for checking individual months.

Copy the 12-month inflation column into the CSV, oldest month first. Use the same
source for every month and check a handful of values against the KNBS releases.

## Notes

- The sample should start no earlier than 2010. KNBS revised the CPI basket and base
  period in 2019/2020, so earlier data sits on an older basket.
- There must be no missing months. The script stops with an error if any are absent.
- Record the date you downloaded the data in the main README.
