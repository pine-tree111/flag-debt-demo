"""Minimal demo service illustrating stale vs active Flagsmith feature flags."""


def render_signup_form() -> str:
    """Render signup form (signup_v2 graduated — flag removed)."""
    return "signup-v2: email, name, submit"


def render_checkout(flags) -> str:
    """Render checkout flow (checkout_ab_test is an active multivariate experiment)."""
    variant = flags.get_feature_value("checkout_ab_test")
    if variant == "express":
        return "checkout: express-one-click"
    return "checkout: control"


def render_page(flags) -> dict[str, object]:
    """Assemble page sections for a request."""
    return {
        "signup": render_signup_form(),
        "checkout": render_checkout(flags),
    }
