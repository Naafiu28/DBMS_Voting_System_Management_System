"""Desktop Tkinter GUI for the DBMS Voting System Management System."""

from __future__ import annotations

import tkinter as tk
from tkinter import messagebox, ttk

from src.db import DEFAULT_DB_PATH, seed_demo_data
from src.reports import export_results_csv
from src.voting_service import VotingError, VotingService


class VotingSystemApp(tk.Tk):
    """Tabbed desktop portal offering Voter Ballot Casting and Admin DBMS Management."""

    def __init__(self) -> None:
        super().__init__()
        seed_demo_data(DEFAULT_DB_PATH)
        self.service = VotingService(DEFAULT_DB_PATH)
        self.current_voter: dict | None = None
        self.current_admin: dict | None = None

        self.title("BallotGuard — DBMS Voting System Management System")
        self.geometry("1040x680")
        self.minsize(900, 580)
        self.configure(bg="#f1f5f9")

        self._configure_styles()
        self._build_header()
        self._build_tabs()
        self._refresh_all()

    def _configure_styles(self) -> None:
        style = ttk.Style(self)
        style.theme_use("clam")
        style.configure("TNotebook.Tab", padding=[16, 8], font=("Segoe UI", 10, "bold"))
        style.configure("Treeview.Heading", font=("Segoe UI", 9, "bold"))
        style.configure("Treeview", rowheight=26, font=("Segoe UI", 9))

    def _build_header(self) -> None:
        header = tk.Frame(self, bg="#0f172a", height=76)
        header.pack(fill="x")
        header.pack_propagate(False)

        tk.Label(
            header,
            text="BallotGuard  •  DBMS Voting System",
            bg="#0f172a",
            fg="#f8fafc",
            font=("Segoe UI", 17, "bold"),
        ).pack(side="left", padx=22, pady=18)

        tk.Label(
            header,
            text="SQLite 3 (3NF/BCNF)  |  ACID Transactions  |  Demo Admin: admin / admin123  |  Voter: 011221005 / voter123",
            bg="#0f172a",
            fg="#94a3b8",
            font=("Segoe UI", 9),
        ).pack(side="right", padx=22)

    def _build_tabs(self) -> None:
        self.notebook = ttk.Notebook(self)
        self.notebook.pack(fill="both", expand=True, padx=14, pady=12)

        self.voter_tab = tk.Frame(self.notebook, bg="#f8fafc")
        self.results_tab = tk.Frame(self.notebook, bg="#f8fafc")
        self.admin_tab = tk.Frame(self.notebook, bg="#f8fafc")
        self.audit_tab = tk.Frame(self.notebook, bg="#f8fafc")

        self.notebook.add(self.voter_tab, text="Voter Portal")
        self.notebook.add(self.results_tab, text="Live Results & Turnout")
        self.notebook.add(self.admin_tab, text="Admin Console")
        self.notebook.add(self.audit_tab, text="Audit Trail")

        self._build_voter_tab()
        self._build_results_tab()
        self._build_admin_tab()
        self._build_audit_tab()

    # ------------------------------------------------------------------
    # Voter Tab
    # ------------------------------------------------------------------
    def _build_voter_tab(self) -> None:
        left = tk.LabelFrame(self.voter_tab, text="Voter Login", bg="#f8fafc", padx=14, pady=14)
        left.pack(side="left", fill="y", padx=14, pady=14)

        tk.Label(left, text="Student Code:", bg="#f8fafc").pack(anchor="w")
        self.v_code = ttk.Entry(left, width=26)
        self.v_code.pack(pady=(2, 8))

        tk.Label(left, text="Password:", bg="#f8fafc").pack(anchor="w")
        self.v_pass = ttk.Entry(left, width=26, show="*")
        self.v_pass.pack(pady=(2, 10))

        ttk.Button(left, text="Sign In as Voter", command=self._voter_login).pack(fill="x", pady=4)
        self.v_status = tk.Label(left, text="Not signed in", bg="#f8fafc", fg="#475569", wraplength=210, justify="left")
        self.v_status.pack(anchor="w", pady=(10, 16))

        tk.Label(left, text="Tip: Try unvoted demo voter\n011221005 / voter123", bg="#f8fafc", fg="#64748b", justify="left").pack(anchor="w")

        right = tk.LabelFrame(self.voter_tab, text="Cast Ballot", bg="#f8fafc", padx=14, pady=14)
        right.pack(side="left", fill="both", expand=True, padx=(0, 14), pady=14)

        self.ballot_tree = ttk.Treeview(
            right,
            columns=("position", "candidate", "dept", "manifesto"),
            show="headings",
        )
        for col, heading, width in [
            ("position", "Position", 150),
            ("candidate", "Candidate", 160),
            ("dept", "Dept", 70),
            ("manifesto", "Manifesto", 280),
        ]:
            self.ballot_tree.heading(col, text=heading)
            self.ballot_tree.column(col, width=width)
        self.ballot_tree.pack(fill="both", expand=True, pady=(0, 10))

        self._ballot_lookup: dict[str, tuple[int, int, int]] = {}
        ttk.Button(right, text="Cast Vote for Selected Candidate", command=self._cast_selected_vote).pack(anchor="e")

    def _voter_login(self) -> None:
        voter = self.service.authenticate_voter(self.v_code.get(), self.v_pass.get())
        if not voter:
            messagebox.showerror("Login Failed", "Invalid student code or password.")
            return
        self.current_voter = voter
        verified_txt = "Verified" if voter["is_verified"] else "Pending Admin Verification"
        self.v_status.config(text=f"Signed in:\n{voter['full_name']} ({voter['student_code']})\nStatus: {verified_txt}")
        self._load_ballot_candidates()

    def _load_ballot_candidates(self) -> None:
        self.ballot_tree.delete(*self.ballot_tree.get_children())
        self._ballot_lookup.clear()
        for election in self.service.list_elections():
            if election["status"] != "ACTIVE":
                continue
            eid = election["election_id"]
            for pos in self.service.list_positions(eid):
                pid = pos["position_id"]
                for cand in self.service.list_candidates(pid):
                    iid = self.ballot_tree.insert(
                        "", "end",
                        values=(pos["title"], cand["full_name"], cand["department"], cand["manifesto"]),
                    )
                    self._ballot_lookup[iid] = (eid, pid, cand["candidate_id"])

    def _cast_selected_vote(self) -> None:
        if not self.current_voter:
            messagebox.showwarning("Sign In Required", "Please sign in as a voter first.")
            return
        sel = self.ballot_tree.selection()
        if not sel:
            messagebox.showwarning("No Candidate Selected", "Select a candidate row first.")
            return
        eid, pid, cid = self._ballot_lookup[sel[0]]
        try:
            bid = self.service.cast_ballot(eid, pid, cid, self.current_voter["voter_id"])
            messagebox.showinfo("Vote Recorded", f"Ballot #{bid} recorded securely.")
            self._refresh_all()
        except VotingError as exc:
            messagebox.showerror("Vote Blocked", str(exc))

    # ------------------------------------------------------------------
    # Results Tab
    # ------------------------------------------------------------------
    def _build_results_tab(self) -> None:
        top = tk.Frame(self.results_tab, bg="#f8fafc")
        top.pack(fill="x", padx=14, pady=(12, 6))

        self.turnout_label = tk.Label(top, text="Turnout: --", bg="#f8fafc", fg="#0f172a", font=("Segoe UI", 11, "bold"))
        self.turnout_label.pack(side="left")

        ttk.Button(top, text="Refresh", command=self._refresh_all).pack(side="right", padx=(8, 0))
        ttk.Button(top, text="Export CSV", command=self._export_csv).pack(side="right")

        self.results_tree = ttk.Treeview(
            self.results_tab,
            columns=("position", "candidate", "dept", "votes", "share"),
            show="headings",
        )
        for col, heading, width in [
            ("position", "Position", 180),
            ("candidate", "Candidate", 200),
            ("dept", "Department", 100),
            ("votes", "Votes", 80),
            ("share", "Share (%)", 100),
        ]:
            self.results_tree.heading(col, text=heading)
            self.results_tree.column(col, width=width)
        self.results_tree.pack(fill="both", expand=True, padx=14, pady=8)

    def _export_csv(self) -> None:
        rows = self.service.get_results()
        out = export_results_csv(rows, DEFAULT_DB_PATH.parent / "exports" / "election_results.csv")
        messagebox.showinfo("CSV Exported", f"Saved {len(rows)} rows to:\n{out}")

    # ------------------------------------------------------------------
    # Admin Tab
    # ------------------------------------------------------------------
    def _build_admin_tab(self) -> None:
        auth = tk.Frame(self.admin_tab, bg="#f8fafc")
        auth.pack(fill="x", padx=14, pady=12)

        tk.Label(auth, text="Admin Username:", bg="#f8fafc").pack(side="left")
        self.a_user = ttk.Entry(auth, width=18)
        self.a_user.pack(side="left", padx=(6, 12))
        tk.Label(auth, text="Password:", bg="#f8fafc").pack(side="left")
        self.a_pass = ttk.Entry(auth, width=18, show="*")
        self.a_pass.pack(side="left", padx=(6, 12))
        ttk.Button(auth, text="Sign In", command=self._admin_login).pack(side="left")
        self.a_status = tk.Label(auth, text="Locked (sign in to verify voters)", bg="#f8fafc", fg="#b91c1c")
        self.a_status.pack(side="left", padx=14)

        self.voters_tree = ttk.Treeview(
            self.admin_tab,
            columns=("id", "code", "name", "email", "dept", "verified"),
            show="headings",
        )
        for col, heading, width in [
            ("id", "ID", 50),
            ("code", "Student Code", 120),
            ("name", "Full Name", 180),
            ("email", "Email", 200),
            ("dept", "Dept", 80),
            ("verified", "Verified", 80),
        ]:
            self.voters_tree.heading(col, text=heading)
            self.voters_tree.column(col, width=width)
        self.voters_tree.pack(fill="both", expand=True, padx=14, pady=8)

        ttk.Button(self.admin_tab, text="Verify Selected Voter", command=self._verify_selected_voter).pack(anchor="e", padx=14, pady=(0, 12))

    def _admin_login(self) -> None:
        admin = self.service.authenticate_admin(self.a_user.get(), self.a_pass.get())
        if not admin:
            messagebox.showerror("Admin Auth Failed", "Invalid admin credentials.")
            return
        self.current_admin = admin
        self.a_status.config(text=f"Unlocked: {admin['full_name']} ({admin['role']})", fg="#15803d")

    def _verify_selected_voter(self) -> None:
        if not self.current_admin:
            messagebox.showwarning("Admin Required", "Sign in as admin first.")
            return
        sel = self.voters_tree.selection()
        if not sel:
            return
        voter_id = int(self.voters_tree.item(sel[0], "values")[0])
        self.service.set_voter_verified(voter_id, True)
        self._refresh_all()

    # ------------------------------------------------------------------
    # Audit Tab
    # ------------------------------------------------------------------
    def _build_audit_tab(self) -> None:
        self.audit_tree = ttk.Treeview(
            self.audit_tab,
            columns=("time", "event", "actor", "details"),
            show="headings",
        )
        for col, heading, width in [
            ("time", "Timestamp", 160),
            ("event", "Event Type", 150),
            ("actor", "Actor", 120),
            ("details", "Details", 420),
        ]:
            self.audit_tree.heading(col, text=heading)
            self.audit_tree.column(col, width=width)
        self.audit_tree.pack(fill="both", expand=True, padx=14, pady=12)

    # ------------------------------------------------------------------
    # Refresh
    # ------------------------------------------------------------------
    def _refresh_all(self) -> None:
        self._load_ballot_candidates()

        self.results_tree.delete(*self.results_tree.get_children())
        for r in self.service.get_results():
            self.results_tree.insert(
                "", "end",
                values=(r["position_title"], r["candidate_name"], r["candidate_department"], r["vote_count"], f"{r['vote_share_pct']:.2f}%"),
            )

        turnout = self.service.get_turnout()
        if turnout:
            t = turnout[0]
            self.turnout_label.config(
                text=f"{t['election_title']} — Turnout: {t['voters_participated']}/{t['verified_voters']} ({t['turnout_pct']:.2f}%)"
            )

        self.voters_tree.delete(*self.voters_tree.get_children())
        for v in self.service.list_voters():
            self.voters_tree.insert(
                "", "end",
                values=(v["voter_id"], v["student_code"], v["full_name"], v["email"], v["department"], "Yes" if v["is_verified"] else "No"),
            )

        self.audit_tree.delete(*self.audit_tree.get_children())
        for a in self.service.get_audit_logs(100):
            self.audit_tree.insert("", "end", values=(a["created_at"], a["event_type"], a["actor"], a["details"]))


def main() -> None:
    app = VotingSystemApp()
    app.mainloop()


if __name__ == "__main__":
    main()
