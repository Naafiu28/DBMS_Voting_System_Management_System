"""Export election results to CSV and format readable terminal tally tables."""

from __future__ import annotations

import csv
from pathlib import Path
from typing import Any


def export_results_csv(rows: list[dict[str, Any]], output_path: Path | str) -> Path:
    """Write rows from `v_election_results` to a UTF-8 CSV file."""
    out = Path(output_path)
    out.parent.mkdir(parents=True, exist_ok=True)
    fieldnames = [
        "election_id",
        "election_title",
        "election_status",
        "position_id",
        "position_title",
        "candidate_id",
        "candidate_name",
        "candidate_department",
        "vote_count",
        "vote_share_pct",
    ]
    with out.open("w", newline="", encoding="utf-8") as fh:
        writer = csv.DictWriter(fh, fieldnames=fieldnames, extrasaction="ignore")
        writer.writeheader()
        writer.writerows(rows)
    return out


def format_results_table(rows: list[dict[str, Any]]) -> str:
    """Render election tally rows into an aligned ASCII summary table."""
    if not rows:
        return "No election results available."
    lines = [
        f"{'Position':<20} {'Candidate':<20} {'Dept':<6} {'Votes':>6} {'Share':>8}",
        "-" * 66,
    ]
    for r in rows:
        lines.append(
            f"{str(r['position_title'])[:20]:<20} "
            f"{str(r['candidate_name'])[:20]:<20} "
            f"{str(r['candidate_department'])[:6]:<6} "
            f"{int(r['vote_count']):>6} "
            f"{float(r['vote_share_pct']):>7.2f}%"
        )
    return "\n".join(lines)
