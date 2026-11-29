# Example: Python/Flask with stale feature flags
# Demonstrates graduated, abandoned, and active flags in a backend service.

from flask import Flask, render_template
from flagsmith import Flagsmith

app = Flask(__name__)
flagsmith = Flagsmith(environment_key="your-key")


def run_beta_export():
    return {"status": "exported"}


# ── GRADUATED FLAG: new_dashboard ─────────────────────
# Enabled across all environments. Keep enabled branch.
@app.route("/dashboard")
def dashboard():
    flags = flagsmith.get_environment_flags()
    if flags.is_feature_enabled("new_dashboard"):
        return render_template("dashboard_v2.html")
    return render_template("dashboard_v1.html")


# ── ABANDONED FLAG: beta_export ───────────────────────
# Disabled everywhere; dead feature path removed.
@app.route("/export")
def export_data():
    flags = flagsmith.get_environment_flags()
    if flags.is_feature_enabled("beta_export"):
        return run_beta_export()
    return {"error": "Export not available"}, 404


# ── ACTIVE FLAG: checkout_flow (multivariate) ─────────
# Experiment in progress — Sweeper leaves this untouched.
@app.route("/checkout")
def checkout():
    flags = flagsmith.get_environment_flags()
    variant = flags.get_feature_value("checkout_flow")
    return render_template(f"checkout_{variant}.html")


# ═══════════════════════════════════════════════════════
# AFTER Flag Debt Sweeper runs:
# ═══════════════════════════════════════════════════════
#
# from flask import Flask, render_template
# from flagsmith import Flagsmith
#
# app = Flask(__name__)
# flagsmith = Flagsmith(environment_key="your-key")
#
#
# @app.route("/dashboard")
# def dashboard():
#     return render_template("dashboard_v2.html")
#
#
# # Note: run_beta_export() and /export flag check removed;
# # if no flags remain in a file, `flagsmith` import/client is removed too.
# @app.route("/export")
# def export_data():
#     return {"error": "Export not available"}, 404
#
#
# @app.route("/checkout")
# def checkout():
#     flags = flagsmith.get_environment_flags()
#     variant = flags.get_feature_value("checkout_flow")
#     return render_template(f"checkout_{variant}.html")
