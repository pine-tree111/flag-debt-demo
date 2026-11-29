"""Minimal demo service illustrating stale vs active Flagsmith feature flags."""


def render_signup_form(flags) -> str:
    """Render signup form (signup_v2 is rolled out everywhere)."""
    if flags.is_feature_enabled("signup_v2"):
        return "signup-v2: email, name, submit"
    return "signup-v1-legacy: email, first_name, last_name, company, phone, submit"


def render_beta_banner(flags) -> str | None:
    """Render cancelled beta banner (cancelled_feature is disabled everywhere)."""
    if flags.is_feature_enabled("cancelled_feature"):
        return "Try our legacy beta feature!"
    return None


def render_checkout(flags) -> str:
    """Render checkout flow (checkout_ab_test is an active multivariate experiment)."""
    variant = flags.get_feature_value("checkout_ab_test")
    if variant == "express":
        return "checkout: express-one-click"
    return "checkout: control"


def render_page(flags) -> dict[str, object]:
    """Assemble page sections for a request."""
    return {
        "signup": render_signup_form(flags),
        "banner": render_beta_banner(flags),
        "checkout": render_checkout(flags),
    }
