"""Regenerates the four charts whose numbers did not match the SQL results
(review score analysis, cohort retention matrix, RFM segment distribution,
executive dashboard) from the saved query outputs in outputs/csv/.

    python pipeline/run_all.py --data-dir <olist csvs> --charts     # or
    python generate_charts.py                                       # CSVs already saved

The other three charts (category_analysis, revenue_by_state,
monthly_revenue_trend) matched the data and are left as they were.
No database connection and no hard-coded numbers: every value on a chart
comes from a CSV.
"""
import os
import numpy as np
import pandas as pd
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import matplotlib.dates as mdates
from matplotlib.colors import LinearSegmentedColormap

HERE = os.path.dirname(os.path.abspath(__file__))
CSV = os.path.join(HERE, "outputs", "csv")
OUT = os.path.join(HERE, "outputs")

BG, PANEL, GRID, TEXT, MUTED = "#0f1117", "#181d2b", "#252b3d", "#e6e9f0", "#7a859b"
BLUE, TEAL, PURPLE, AMBER = "#3b82f6", "#14b8a6", "#a78bfa", "#f59e0b"
GREEN, RED, ORANGE, SLATE = "#22c55e", "#f43f5e", "#fb923c", "#475569"
BUCKET_COLORS = [GREEN, TEAL, AMBER, ORANGE, RED, "#be123c"]

plt.rcParams.update({
    "figure.facecolor": BG, "axes.facecolor": PANEL, "savefig.facecolor": BG,
    "text.color": TEXT, "axes.labelcolor": "#a3adc2", "axes.edgecolor": GRID,
    "xtick.color": MUTED, "ytick.color": MUTED, "font.size": 11,
    "axes.titlecolor": TEXT, "axes.titlesize": 13, "grid.color": GRID,
})


def read(name):
    return pd.read_csv(os.path.join(CSV, name + ".csv"))


def style(ax, grid="y"):
    for s in ax.spines.values():
        s.set_color(GRID)
    ax.set_axisbelow(True)
    if grid:
        ax.grid(axis=grid, alpha=0.6, linewidth=0.8)


BUCKET_LABELS = {
    "On Time / Early": "On time\n/ early",
    "Late, same day (under 1 day)": "Late\n<1 day",
    "Late 1-3 days": "Late\n1-3 days",
    "Late 4-7 days": "Late\n4-7 days",
    "Late 8-14 days": "Late\n8-14 days",
    "Late 15+ days": "Late\n15+ days",
}


# ---------------------------------------------------------------- reviews
def review_chart():
    d = read("05_review_score_analysis__q2")
    labels = [BUCKET_LABELS[b] for b in d.delay_bucket]
    cols = BUCKET_COLORS[: len(d)]
    fig, axs = plt.subplots(1, 3, figsize=(17.5, 6.2))
    fig.suptitle("Delivery Delay vs Review Score \u00b7 One review per order",
                 fontsize=15, fontweight="bold", y=0.98)

    ax = axs[0]
    b = ax.bar(labels, d.avg_review_score, color=cols, width=0.68)
    ax.axhline(3, color=MUTED, ls="--", lw=1.2, label="Neutral (3.0\u2605)")
    ax.set_ylim(1.0, 5.0)
    for r, v in zip(b, d.avg_review_score):
        ax.text(r.get_x() + r.get_width() / 2, v + 0.05, f"{v:.2f}\u2605", ha="center", fontweight="bold")
    ax.set_title("Avg rating by delay"); ax.set_ylabel("Average review score")
    ax.legend(facecolor=PANEL, edgecolor=GRID, labelcolor=TEXT, loc="upper right"); style(ax)

    ax = axs[1]
    b = ax.bar(labels, d.low_score_pct, color=cols, width=0.68)
    for r, v in zip(b, d.low_score_pct):
        ax.text(r.get_x() + r.get_width() / 2, v + 1, f"{v:.1f}%", ha="center")
    ax.set_title("Low-score rate by delay (1-2\u2605)"); ax.set_ylabel("% of orders with score \u2264 2")
    ax.set_ylim(0, max(d.low_score_pct) * 1.15); style(ax)

    ax = axs[2]
    y = np.arange(len(d))[::-1]
    ax.barh(y, d.five_star_pct, color=cols, height=0.62)
    for yy, v in zip(y, d.five_star_pct):
        ax.text(v + 0.8, yy, f"{v:.1f}%", va="center", color="#a3adc2", fontsize=10)
    ax.set_yticks(y); ax.set_yticklabels(labels)
    ax.set_xlim(0, max(d.five_star_pct) * 1.2)
    ax.set_title("5-star rate by delay"); ax.set_xlabel("% of orders with a 5\u2605 review"); style(ax, "x")

    n = int(d.order_count.sum())
    fig.text(0.5, 0.01, f"Delivered orders with a review and delivery date, n = {n:,}. "
             "Late = delivered after the estimated date; buckets by calendar-day difference.",
             ha="center", color=MUTED, fontsize=9.5)
    fig.tight_layout(rect=(0, 0.04, 1, 0.95))
    fig.savefig(os.path.join(OUT, "review_score_analysis.png"), dpi=150)
    plt.close(fig)


# ---------------------------------------------------------------- cohort
def cohort_chart():
    m = read("02_cohort_retention__q2")
    pooled = read("02_cohort_retention__q3")
    rep = read("02_cohort_retention__q4").iloc[0]
    p1 = pooled[pooled.period_number == 1].iloc[0]
    cols = [f"M{i}_%" for i in range(7)]
    data = m[cols].to_numpy(dtype=float)
    labels = pd.to_datetime(m.cohort_month).dt.strftime("%Y-%m")

    cmap = LinearSegmentedColormap.from_list("ds", [PANEL, "#1e3a8a", BLUE, "#93c5fd"])
    fig, ax = plt.subplots(figsize=(14.5, 9))
    # colour scale tuned so M1+ cells (under 1%) are visible; Month 0 is always 100
    shade = np.where(np.arange(7) == 0, 100.0, np.nan)
    disp = np.where(np.isnan(data), np.nan, np.where(np.arange(7)[None, :] == 0, 1.0, np.clip(data / 1.0, 0, 1) * 0.8))
    ax.imshow(np.ma.masked_invalid(disp), cmap=cmap, vmin=0, vmax=1, aspect="auto")
    for i in range(data.shape[0]):
        for j in range(7):
            v = data[i, j]
            if np.isnan(v):
                ax.text(j, i, "\u2013", ha="center", va="center", color=GRID)
            else:
                ax.text(j, i, f"{v:.1f}%" if j == 0 else f"{v:.2f}%", ha="center", va="center",
                        color=BG if j == 0 else "white", fontweight="bold", fontsize=10)
    ax.set_xticks(range(7)); ax.set_xticklabels([f"Month {i}" for i in range(7)])
    ax.set_yticks(range(len(labels))); ax.set_yticklabels(labels)
    ax.set_xticks(np.arange(-.5, 7), minor=True); ax.set_yticks(np.arange(-.5, len(labels)), minor=True)
    ax.grid(which="minor", color=BG, linewidth=2); ax.tick_params(which="minor", length=0)
    ax.set_xlabel("Months after first purchase"); ax.set_ylabel("First-purchase month (cohort)")
    ax.set_title("Cohort Retention Matrix \u00b7 % of customers who ordered again in each later month",
                 fontsize=14, fontweight="bold", pad=14)
    note = (f"Key insight\n\nMonth-1 retention (pooled):\n{p1.pooled_retention_pct:.2f}%\n"
            f"({int(p1.retained_customers):,} of {int(p1.eligible_customers):,};\n"
            f"95% CI {p1.ci95_low_pct:.2f}-{p1.ci95_high_pct:.2f}%)\n\n"
            f"{rep.repeat_so_far_pct:.1f}% of customers have placed\nmore than one order so far\n"
            "(a lower bound: later cohorts\nhave had less time).\n\n"
            "Customers are counted by\ncustomer_unique_id. \u2013 = no\nfollow-up data yet.")
    fig.text(0.805, 0.5, note, va="center", fontsize=10.5, color="#c9d1e3",
             bbox=dict(boxstyle="round,pad=0.8", fc=PANEL, ec=BLUE, lw=1.3))
    fig.subplots_adjust(left=0.08, right=0.78, top=0.93, bottom=0.08)
    fig.savefig(os.path.join(OUT, "cohort_retention_matrix.png"), dpi=150)
    plt.close(fig)


# ---------------------------------------------------------------- RFM
SEG_COLOR = {
    "Champions": GREEN, "Loyal Customers": "#4ade80", "Cannot Lose Them": "#be123c", "At Risk": RED,
    "Recent Customers": BLUE, "Promising": "#60a5fa", "Need Attention": AMBER,
    "About to Sleep": ORANGE, "Lost (one-time)": "#64748b",
}


def rfm_chart():
    s = read("03_rfm_segmentation__q2")
    s = s.sort_values("pct_of_customers")
    fig, axs = plt.subplots(1, 2, figsize=(15, 7.4))
    fig.suptitle("RFM Customer Segmentation \u00b7 Value vs Volume Distribution", fontsize=15, fontweight="bold", y=0.985)
    ax = axs[0]
    cols = [SEG_COLOR[x] for x in s.rfm_segment]
    ax.barh(s.rfm_segment, s.pct_of_customers, color=cols, height=0.65)
    for y, v in enumerate(s.pct_of_customers):
        ax.text(v + 0.3, y, f"{v:.1f}%", va="center", color="#a3adc2", fontsize=10)
    ax.set_xlim(0, s.pct_of_customers.max() * 1.18)
    ax.set_title("Customer distribution by segment"); ax.set_xlabel("% of customers"); style(ax, "x")

    ax = axs[1]
    for _, r in s.iterrows():
        ax.scatter(r.pct_of_customers, r.pct_of_revenue, s=max(r.avg_monetary_value, 30) * 3.2,
                   color=SEG_COLOR[r.rfm_segment], alpha=0.9, edgecolor="white", linewidth=0.6, zorder=3, label=r.rfm_segment)
    mx = max(s.pct_of_customers.max(), s.pct_of_revenue.max()) * 1.1
    ax.plot([0, mx], [0, mx], ls="--", color=MUTED, lw=1, label="Equal contribution")
    ax.set_xlim(-0.5, mx); ax.set_ylim(-0.5, mx)
    ax.set_title("Revenue share vs customer share\n(bubble = avg spend per customer)")
    ax.set_xlabel("% of customers"); ax.set_ylabel("% of revenue")
    ax.legend(facecolor=PANEL, edgecolor=GRID, labelcolor=TEXT, loc="center left", bbox_to_anchor=(0.3, 0.55), fontsize=8, markerscale=0.35, labelspacing=0.8); style(ax, "both")

    n = int(s.customer_count.sum())
    fig.text(0.5, 0.012, f"{n:,} customers (customer_unique_id). Frequency band: 1, 2, 3+ orders; recency and spend in quintiles. "
             "Segment rules are defined in sql/03_rfm_segmentation.sql.", ha="center", color=MUTED, fontsize=9.5)
    fig.tight_layout(rect=(0, 0.03, 1, 0.95))
    fig.savefig(os.path.join(OUT, "rfm_segment_distribution.png"), dpi=150)
    plt.close(fig)


# ---------------------------------------------------------------- dashboard
def dashboard():
    k = read("06_dashboard_kpis__q1").iloc[0]
    mon = read("01_revenue_analysis__q1")
    mon["order_month"] = pd.to_datetime(mon.order_month)
    mon = mon[(mon.order_month >= "2017-01-01") & (mon.order_month <= "2018-08-01")]
    cat = read("01_revenue_analysis__q2").head(5).iloc[::-1]
    seg = read("03_rfm_segmentation__q2").set_index("rfm_segment")
    rev = read("05_review_score_analysis__q2")

    fig = plt.figure(figsize=(14, 8.6))
    gs = fig.add_gridspec(3, 4, height_ratios=[0.8, 1.5, 1.5], hspace=0.55, wspace=0.45,
                          left=0.05, right=0.97, top=0.88, bottom=0.07)
    fig.suptitle("Olist E-Commerce \u00b7 Executive Analytics Dashboard", fontsize=17, fontweight="bold", y=0.965)
    fig.text(0.5, 0.915, "Brazilian marketplace \u00b7 2016\u20132018 \u00b7 8-table PostgreSQL analysis", ha="center", color=MUTED)

    cards = [
        (f"R${k.gmv_excl_cancellations/1e6:.1f}M", "Total GMV", "Price + freight, excl. cancellations", BLUE),
        (f"{int(k.orders_all_statuses):,}", "Orders", "All statuses", TEAL),
        (f"{int(k.unique_customers):,}", "Unique Customers", f"customer_unique_id, {int(k.customer_states)} states", PURPLE),
        (f"{int(k.active_sellers):,}", "Active Sellers", f"With sales, of {int(k.sellers_listed):,} listed", AMBER),
    ]
    for i, (big, name, sub, c) in enumerate(cards):
        ax = fig.add_subplot(gs[0, i]); ax.set_facecolor(PANEL); ax.set_xticks([]); ax.set_yticks([])
        for s in ("top", "right", "left"): ax.spines[s].set_visible(False)
        ax.spines["bottom"].set_color(c); ax.spines["bottom"].set_linewidth(2.5)
        ax.text(0.5, 0.62, big, ha="center", va="center", fontsize=24, fontweight="bold", color=c, transform=ax.transAxes)
        ax.text(0.5, 0.28, name, ha="center", va="center", fontsize=11, fontweight="bold", transform=ax.transAxes)
        ax.text(0.5, 0.08, sub, ha="center", va="center", fontsize=7.5, color=MUTED, transform=ax.transAxes)

    ax = fig.add_subplot(gs[1, :2])
    ax.plot(mon.order_month, mon.gmv, color=BLUE, lw=2.4)
    ax.fill_between(mon.order_month, mon.gmv, color=BLUE, alpha=0.18)
    pk = mon.loc[mon.gmv.idxmax()]
    ax.scatter([pk.order_month], [pk.gmv], color=AMBER, s=55, zorder=4)
    ax.annotate(f"{pk.order_month:%b %Y} peak\nR${pk.gmv/1e6:.2f}M", (pk.order_month, pk.gmv), xytext=(10, -26),
                textcoords="offset points", color=AMBER, fontsize=8.5)
    ax.yaxis.set_major_formatter(lambda v, _: f"R${v/1e6:.2f}M")
    ax.set_title("Monthly GMV trend"); style(ax)
    ax.xaxis.set_major_locator(mdates.MonthLocator(bymonth=[1,4,7,10])); ax.xaxis.set_major_formatter(mdates.DateFormatter("%b %y")); ax.tick_params(axis="x", labelsize=8)

    ax = fig.add_subplot(gs[1, 2:])
    ax.barh(cat.category, cat.total_revenue / 1e6, color=[BLUE, TEAL, PURPLE, AMBER, GREEN][::-1][: len(cat)], height=0.62)
    ax.xaxis.set_major_formatter(lambda v, _: f"R${v:.1f}M")
    ax.set_title("Top 5 categories by revenue (price, excl. freight)"); style(ax, "x")
    ax.tick_params(axis="y", labelsize=8)

    ax = fig.add_subplot(gs[2, :2])
    repeat = seg.loc[["Champions", "Loyal Customers", "Cannot Lose Them", "At Risk"], "customer_count"].sum()
    groups = [
        ("Repeat buyers (2+ orders)", repeat, GREEN),
        ("One order, recency 5", seg.loc["Recent Customers", "customer_count"], BLUE),
        ("One order, recency 4", seg.loc["Promising", "customer_count"], "#60a5fa"),
        ("One order, recency 3", seg.loc["Need Attention", "customer_count"], AMBER),
        ("One order, recency 1-2", seg.loc[["About to Sleep", "Lost (one-time)"], "customer_count"].sum(), SLATE),
    ]
    vals = [g[1] for g in groups]
    w, _ = ax.pie(vals, colors=[g[2] for g in groups], startangle=90, counterclock=False,
                  wedgeprops=dict(edgecolor=BG, linewidth=1.5), radius=0.95)
    tot = sum(vals)
    ax.legend(w, [f"{g[0].splitlines()[0]}{' ' + g[0].splitlines()[1] if len(g[0].splitlines())>1 else ''}: {g[1]/tot*100:.1f}%" for g in groups],
              loc="center left", bbox_to_anchor=(0.95, 0.5), frameon=False, fontsize=7.5, labelcolor="#a3adc2")
    ax.set_title("Customers by purchase history"); ax.set_facecolor(BG)

    ax = fig.add_subplot(gs[2, 2:])
    xs = range(len(rev))
    ax.plot(xs, rev.avg_review_score, color=RED, lw=2.4, marker="o", ms=8)
    ax.fill_between(xs, rev.avg_review_score, 1.0, color=RED, alpha=0.15)
    ax.axhline(3, color=MUTED, ls="--", lw=1)
    for x, v in zip(xs, rev.avg_review_score):
        ax.text(x, v + 0.14, f"{v:.2f}\u2605", ha="center", fontsize=8.5, fontweight="bold")
    ax.set_xticks(list(xs)); ax.set_xticklabels([BUCKET_LABELS[b].replace("\n", " ") for b in rev.delay_bucket], rotation=18, fontsize=7.5)
    ax.set_ylim(1.0, 5.0); ax.set_ylabel("Avg review score"); ax.set_title("Delivery delay \u2192 review score"); style(ax)
    fig.savefig(os.path.join(OUT, "executive_dashboard.png"), dpi=150)
    plt.close(fig)


if __name__ == "__main__":
    review_chart(); print("saved review_score_analysis.png")
    cohort_chart(); print("saved cohort_retention_matrix.png")
    rfm_chart(); print("saved rfm_segment_distribution.png")
    dashboard(); print("saved executive_dashboard.png")
