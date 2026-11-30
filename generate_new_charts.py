"""Regenerate the distance and delivery chart from the saved Phase 07 CSV."""

from pathlib import Path

from generate_charts import AMBER, TEAL, TEXT, plt, read, style


def main():
    data = read("07_deeper_metrics__q5")
    labels = data["distance_bucket_km"]
    fig, (days, late) = plt.subplots(1, 2, figsize=(12, 4.5), layout="constrained")
    fig.suptitle("Delivery Time and Lateness by Distance", fontsize=15, fontweight="bold")

    for ax, column, label, color, suffix in (
        (days, "avg_delivery_days", "Average delivery time (days)", TEAL, ""),
        (late, "late_delivery_pct", "Delivered after estimate (%)", AMBER, "%"),
    ):
        values = data[column]
        bars = ax.bar(labels, values, color=color, width=0.65)
        ax.bar_label(bars, labels=[f"{value:.2f}{suffix}" for value in values],
                     padding=4, color=TEXT)
        ax.set_ylim(0, values.max() * 1.17)
        ax.set_xlabel("First seller to customer (km)")
        ax.set_ylabel(label)
        style(ax)

    output = Path(__file__).resolve().parent / "outputs" / "distance_vs_delivery.png"
    fig.savefig(output, dpi=160)
    plt.close(fig)


if __name__ == "__main__":
    main()
