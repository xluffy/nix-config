---
name: data-charts
description: Rules to make and review data charts and dashboards (SVG, D3, Chart.js, matplotlib, Plotly, Vega). Covers how to pick a chart for the data, metrics, colors, titles, labels, hover tooltips, zoom, and views. Use when the user asks to create, change, or review a chart, a dashboard chart, or a data report.
title: "Data Chart Rules"
date: 2026-12-16
tags:
  - data-charts
  - dashboard
  - data-visualization
  - style-guide
---

# Data Chart Rules

Make charts that show one point that a reader gets at a glance.
User instructions come first. If the user asks for something that breaks a rule, do it, and tell the user the consequence in one line.

## 1. Before You Make a Chart

Write one line before you write code:

```text
Takeaway: <claim that the data supports> | Compare: <trend, rank, change, part-to-whole, distribution> | Data: <time points, categories, series>
```

1. Write the takeaway first. If you cannot write it, make a table, not a chart.
2. Compute every number in the takeaway from the data. Do not guess.
3. Use the standard comparison: the same day and month of last year, calendar months, or quarters.
4. Compare periods with the same number of days. Remove 29/02 when you compare a leap year with other years.
5. Do not treat a missing day as 0. Leave a gap in the line.
6. Mark an incomplete newest period as provisional. Do not add it to a total.

## 2. Pick the Chart

| Takeaway | Data | Use | Do not use |
| --- | --- | --- | --- |
| Trend over time | 1 - 4 series | Line chart, labels at the line ends | Bars for each day, stacked area |
| Trend over time | 5 or more series | 1 - 3 colored lines on gray lines, or small charts with one shared y-axis | Many colors and a legend |
| Compare a few period totals | 8 or fewer periods | Columns from zero | Lines between categories |
| Rank items | 2 - 30 items | Horizontal bars, sorted by value | Pie, unsorted bars |
| Change between 2 points | Many items | Dumbbell chart, or a bar of the difference | Grouped bars with many pairs |
| Part of a whole | 2 - 3 parts | One stacked bar or one pie | Pie with more than 5 slices |
| Part of a whole | 6 or more parts | Sorted bars with % labels | Pie, many pies side by side |
| Shape of each year | 2 - 4 years | Index line (value / average of that year) | Two y-axes |
| Running total | 1 - 4 series | Cumulative line, only for "passed X" claims | Cumulative line for "slowed down" claims |
| 1 - 2 key numbers | Few values | Big number with its context | A chart with 2 bars |
| Exact values | Many items | Sorted table, numbers aligned right | A chart that the reader must decode |

Rules for every chart:

- Start bars and filled areas at zero.
- Give lines a y-range that fits the data. For counts, zero is good.
- Use one y-axis only. For two units, make two charts on one shared x-axis.
- Do not use 3D, radar charts, or rainbow colors.
- Draw a line only when the x-axis is ordered (dates, months).

## 3. Metrics

| Metric | Use for | Rule |
| --- | --- | --- |
| Total | Size of a period | Compare totals only for periods with the same number of days. |
| Per day | Periods with different lengths | Use it to compare February with March. |
| Growth % | Change against the same period last year | Show both levels in the tooltip or label. |
| 7-day average | Daily data with noise | Name the average in the subtitle. |
| Running total | "Passed 100k" claims | Do not use it to show a slowdown. |
| Index | Shape of each series | Name the base in the subtitle ("1.0 = average 01/01 - 10/12"). |
| Difference of two rates | Rate change | Write "percentage points", not "%". |

Number format:

- Round to the precision that the claim needs: 37%, not 37.12%.
- Shorten large numbers on axes: 2.5k, 1.2M.
- Use the same decimals on one axis.
- Write dates as dd/mm. Show the year once, in the subtitle.

## 4. Color

Give each item one color on all charts of the page.

| Role | Line or mark | Text | Use |
| --- | --- | --- | --- |
| Focus | `#D55E00` vermillion | `#C15500` | The item that the title is about, for example the newest year |
| Comparison | `#0072B2` blue | `#0072B2` | The item that the focus is compared with |
| Context | `#BDBDBD` gray | `#767676` | All other items |
| Title | | `#333333` | Chart titles |
| Axis and labels | | `#595959` | Ticks, annotations |
| Subtitle and source | | `#767676` | Subtitle, source, notes |
| Gridline | `#E6E6E6` | | Value axis only |
| Axis line | `#8C8C8C` | | Bottom axis only |

1. Use one accent on gray when one item is the story. Use a second accent only for the comparison.
2. Use 4 hues at most. Put the other items in gray, or merge them into "Other".
3. Do not use color as the only way to tell items apart. Add a direct label.
4. Use the text color, not the line color, for text. Text needs a contrast of 4.5:1 on white.
5. Use a light-to-dark ramp for ordered values. Use a diverging ramp (red - white - blue) only around a real midpoint, such as 0.
6. Use red and green only on signed text (+12%, -8%). Do not use red and green as the only difference between two lines.

## 5. Title, Subtitle, and Source

| Part | Content | Example |
| --- | --- | --- |
| Title | The claim in one sentence, computed from the data | 2026 orders are 37% above 2025 on the same 349 days |
| Subtitle | Measure, units, scope, dates, view, data cutoff | Orders per day, all stores, 01/01 - 31/12. Data through 15/12/2026. |
| Source | Dataset and notes | Source: order_summary table. Missing days stay blank. |

1. Write the claim, not the topic. "Orders per day" is a topic. "2026 orders are 37% above 2025" is a claim.
2. Make the claim the most visible part of the chart. Give the claimed series the accent color and the thickest line.
3. Do not use words that the data does not prove: "soared", "collapsed", "because of".
4. Keep the title to one sentence. Put definitions in the subtitle.
5. Put the units in the subtitle or on every tick.
6. Do not put developer notes on the chart ("TODO", "check this").
7. Give each chart alt text (`aria-label`): the chart type, the dates, and the claim.

## 6. Labels and Layout

1. Label lines at their end, in the text color of the line. Do not use a legend box.
2. Move labels apart when they are close. Add a thin leader line to the mark.
3. Annotate only what the story needs: 1 - 3 callouts (a peak, an event, a provisional point).
4. With 12 or fewer bars, put value labels on the bars and remove the value axis. Do not show both.
5. Make all text 12 px or larger at the size on screen. Keep all text horizontal.
6. Keep the plot area between 3.5:1 and 1:2 (width : height).
7. Show light gridlines on the value axis only. Remove borders, backgrounds, and boxes.
8. When the chart is too crowded, remove labels, series, or ticks first. Make text smaller last.
9. Give small charts side by side one shared y-axis.

## 7. Hover (Tooltip)

1. Center the tooltip above the highest point under the pointer. If there is no space, show it below the lowest point.
2. Show a vertical guide line and a dot on each line at the same x value.
3. Show one row for each visible series. Put the largest value at the top. Put series with no data at the bottom, with "-".
4. Use the same number format as the chart.
5. Show the change against the comparison items, for example "2026 vs 2025 +35%". Compute it from the values that the chart shows.
6. Show the event or holiday name of that date.
7. Mark a provisional value with "*" or the word "provisional".
8. Show the same x value on all linked charts at the same time.
9. Hide the tooltip when the pointer leaves the chart.
10. Do not put information only in the tooltip. The chart must show the claim without hover.

## 8. Zoom and Period

1. Give fixed period buttons, not free zoom: for example Full year, Last 90 days, Q1, Q2, Q3, Q4.
2. Show the selected period in the subtitle and in the title prefix ("Q4: ...").
3. Compute the title claim again for the selected period.
4. Fit the y-axis to the selected period again. Start counts at zero.
5. Show more date ticks for a short period: the 1st, 8th, 15th, and 22nd of each month.
6. Show event names on the chart only for a short period. For a long period, show them in the tooltip.
7. Compute peak labels for the selected period only.
8. Keep the other choices (series, view) when the period changes.

## 9. Views

| View | Use | Rule |
| --- | --- | --- |
| Daily | Single days and peaks | Default view. Keep the provisional point apart. |
| 7-day average | Trend without noise | Name it in the subtitle. Label the top peak only. |
| Running total | Which series is ahead in total | Hide peak labels. Say in the subtitle that a running total hides slowdowns. |

## 10. Keyboard and Access

1. Make each chart focusable (`tabindex="0"`).
2. Left and Right arrows move one step. Shift + arrow moves 7 steps.
3. Home and End go to the first and the last point of the period.
4. Esc hides the tooltip.
5. Show the state of toggle buttons with `aria-pressed`.

## 11. Checklist

Do each check before you deliver. Fix each "no".

1. Does the title state a claim that the data proves?
2. Did code compute every number in the title, labels, and tooltip?
3. Do the compared periods have the same days?
4. Is the provisional point kept apart from the totals?
5. Is the story series the accent color and the thickest line?
6. Are there 4 hues or fewer?
7. Does each line have a direct label?
8. Is all text 12 px or larger on screen?
9. Is there a subtitle with units and dates, and a source line?
10. Does the chart show its point without hover?
11. Do period and view changes update the title, the subtitle, and the y-axis?
12. Did you render the chart and look at the image? If you could not, tell the user.

In the reply, give the takeaway, the checks that failed or that you skipped, and any rule that you broke on request.
