"""Pandas analytics processing and Matplotlib chart generation service."""

import base64
from io import BytesIO
from typing import Any

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
import pandas as pd

from app.core.exceptions import DataExportImportError
from app.core.interfaces import AbstractAnalyticsProcessor
from app.schemas.analytics import AnalyticsSummaryResponse, ChartType

# RodandoAndo dark visual palette
BG_COLOR = "#0B0D0D"
SURFACE_COLOR = "#141818"
ACCENT_RED = "#D62E00"
TEXT_LIGHT = "#F4F6F6"
TEXT_MUTED = "#B0B4B4"
GRID_COLOR = "#2A2E2E"


def prepare_expenses_dataframe(records: list[dict[str, Any]]) -> pd.DataFrame:
    """Normalize expense/service records into a typed Pandas DataFrame."""
    try:
        if not records:
            frame = pd.DataFrame(
                columns=["fecha", "categoria", "monto", "kilometraje", "id_vehiculo", "region_id"]
            )
        else:
            frame = pd.DataFrame(records).copy()
            frame["fecha"] = pd.to_datetime(frame["fecha"], errors="coerce")
            frame["monto"] = pd.to_numeric(frame["monto"], errors="coerce").fillna(0.0)
            frame["kilometraje"] = pd.to_numeric(frame["kilometraje"], errors="coerce").fillna(0)
            if "categoria" not in frame.columns:
                frame["categoria"] = "OTROS"
            frame["categoria"] = frame["categoria"].fillna("OTROS").astype(str)
            frame = frame.dropna(subset=["fecha"])
    except (KeyError, TypeError, ValueError) as exc:
        raise DataExportImportError(
            f"No fue posible transformar los registros analíticos: {exc}"
        ) from exc
    else:
        return frame
    finally:
        pass


class PandasAnalyticsProcessor(AbstractAnalyticsProcessor):
    """Procesador encapsulado y sustituible para cálculo analítico con Pandas."""

    def __init__(self, records: list[dict[str, Any]]) -> None:
        self._records = records

    @property
    def records(self) -> tuple[dict[str, Any], ...]:
        """Devuelve una copia inmutable de los registros fuente."""
        return tuple(self._records)

    def process(self, records: list[dict[str, Any]]) -> AnalyticsSummaryResponse:
        del records
        return compute_analytics_summary(list(self.records))


def compute_analytics_summary(records: list[dict[str, Any]]) -> AnalyticsSummaryResponse:
    """Compute aggregated cost and cost-per-km KPIs using Pandas."""
    df = prepare_expenses_dataframe(records)
    if df.empty:
        return AnalyticsSummaryResponse(
            total_gastado=0.0,
            total_combustible=0.0,
            total_mantenimiento=0.0,
            costo_promedio_km=0.0,
            total_registros=0,
        )

    total_gastado = float(df["monto"].sum())
    total_combustible = float(df.loc[df["categoria"] == "GASOLINA", "monto"].sum())
    total_mantenimiento = float(
        df.loc[df["categoria"] != "GASOLINA", "monto"].sum()
    )

    if "id_vehiculo" in df.columns and df["id_vehiculo"].notna().any():
        per_vehicle = df.groupby("id_vehiculo")["kilometraje"].agg(["min", "max"])
        total_km = int((per_vehicle["max"] - per_vehicle["min"]).clip(lower=1).sum())
    else:
        total_km = max(int(df["kilometraje"].max() - df["kilometraje"].min()), 1)

    costo_promedio_km = round(total_gastado / max(total_km, 1), 4)
    return AnalyticsSummaryResponse(
        total_gastado=round(total_gastado, 2),
        total_combustible=round(total_combustible, 2),
        total_mantenimiento=round(total_mantenimiento, 2),
        costo_promedio_km=costo_promedio_km,
        total_registros=len(df),
    )


def _style_axes(ax: plt.Axes, title: str, xlabel: str, ylabel: str) -> None:
    ax.set_facecolor(SURFACE_COLOR)
    ax.set_title(title, color=TEXT_LIGHT, fontsize=13, fontweight="bold", pad=12)
    ax.set_xlabel(xlabel, color=TEXT_MUTED, fontsize=10)
    ax.set_ylabel(ylabel, color=TEXT_MUTED, fontsize=10)
    ax.tick_params(colors=TEXT_MUTED, labelsize=9)
    ax.grid(color=GRID_COLOR, linestyle="--", linewidth=0.6, alpha=0.6)
    for spine in ax.spines.values():
        spine.set_color(GRID_COLOR)


def _render_figure_to_png(fig: plt.Figure) -> bytes:
    buffer = BytesIO()
    fig.savefig(buffer, format="png", dpi=130, bbox_inches="tight", facecolor=BG_COLOR)
    plt.close(fig)
    buffer.seek(0)
    return buffer.read()


def generate_chart_png(records: list[dict[str, Any]], chart_type: ChartType) -> bytes:
    """Generate one of the 3 Matplotlib analytical charts as PNG bytes."""
    df = prepare_expenses_dataframe(records)
    fig, ax = plt.subplots(figsize=(8, 4.4), facecolor=BG_COLOR)

    if df.empty:
        _style_axes(ax, "Sin datos disponibles", "Periodo", "MXN")
        ax.text(
            0.5,
            0.5,
            "No hay registros para graficar",
            color=TEXT_MUTED,
            ha="center",
            va="center",
            transform=ax.transAxes,
        )
        return _render_figure_to_png(fig)

    if chart_type == "evolucion_mensual":
        df["mes"] = df["fecha"].dt.to_period("M").astype(str)
        df["grupo"] = df["categoria"].apply(
            lambda c: "Combustible" if c == "GASOLINA" else "Mantenimiento y otros"
        )
        pivot = df.pivot_table(
            index="mes", columns="grupo", values="monto", aggfunc="sum", fill_value=0.0
        ).sort_index()

        x = range(len(pivot.index))
        bottom = [0.0] * len(pivot.index)
        colors = {"Combustible": ACCENT_RED, "Mantenimiento y otros": "#FFC35C"}
        for col in pivot.columns:
            vals = pivot[col].tolist()
            ax.bar(x, vals, bottom=bottom, label=col, color=colors.get(col, TEXT_MUTED))
            bottom = [b + v for b, v in zip(bottom, vals, strict=True)]

        ax.set_xticks(list(x))
        ax.set_xticklabels(pivot.index.tolist(), rotation=25, ha="right")
        ax.legend(facecolor=SURFACE_COLOR, edgecolor=GRID_COLOR, labelcolor=TEXT_LIGHT)
        _style_axes(
            ax,
            "Evolución mensual de gastos (Combustible vs. Mantenimiento)",
            "Mes",
            "Monto (MXN)",
        )

    elif chart_type == "distribucion_categoria":
        grouped = df.groupby("categoria")["monto"].sum().sort_values(ascending=False)
        ax.bar(grouped.index.tolist(), grouped.values.tolist(), color=ACCENT_RED)
        ax.tick_params(axis="x", rotation=15)
        _style_axes(
            ax,
            "Distribución de gastos por categoría",
            "Categoría",
            "Total (MXN)",
        )

    elif chart_type == "costo_promedio_km":
        df_sorted = df.sort_values("fecha").copy()
        df_sorted["mes"] = df_sorted["fecha"].dt.to_period("M").astype(str)
        monthly = df_sorted.groupby("mes").agg(
            gasto=("monto", "sum"),
            km_min=("kilometraje", "min"),
            km_max=("kilometraje", "max"),
        ).sort_index()
        recorrido = (monthly["km_max"] - monthly["km_min"]).clip(lower=1)
        monthly["costo_km"] = monthly["gasto"] / recorrido

        ax.plot(
            monthly.index.tolist(),
            monthly["costo_km"].tolist(),
            marker="o",
            color=ACCENT_RED,
            linewidth=2.4,
        )
        ax.fill_between(
            range(len(monthly.index)),
            monthly["costo_km"].tolist(),
            color=ACCENT_RED,
            alpha=0.18,
        )
        ax.set_xticks(range(len(monthly.index)))
        ax.set_xticklabels(monthly.index.tolist(), rotation=25, ha="right")
        _style_axes(
            ax,
            "Costo promedio por kilómetro",
            "Mes",
            "MXN / km",
        )
    else:
        plt.close(fig)
        raise ValueError(f"Tipo de gráfica no soportado: {chart_type}")

    return _render_figure_to_png(fig)


def generate_chart_base64(records: list[dict[str, Any]], chart_type: ChartType) -> str:
    """Return a Base64-encoded PNG string for the requested analytical chart."""
    png_bytes = generate_chart_png(records, chart_type)
    return base64.b64encode(png_bytes).decode("ascii")
