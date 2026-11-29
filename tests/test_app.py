"""Tests for flag-debt-demo behavior after stale-flag cleanup."""

from app import render_checkout, render_page, render_signup_form


class FakeFlags:
    """Lightweight stub matching Flagsmith SDK's feature evaluation interface."""

    def __init__(
        self,
        *,
        checkout_variant: str = "control",
    ) -> None:
        self._enabled = {
            "checkout_ab_test": True,
        }
        self._values = {
            "checkout_ab_test": checkout_variant,
        }

    def is_feature_enabled(self, feature_name: str) -> bool:
        return self._enabled.get(feature_name, False)

    def get_feature_value(self, feature_name: str):
        return self._values.get(feature_name)


def test_graduated_signup_always_v2():
    assert "signup-v2" in render_signup_form()


def test_page_no_longer_has_banner():
    page = render_page(FakeFlags())
    assert "banner" not in page


def test_active_checkout_experiment_variants_stay_dynamic():
    assert render_checkout(FakeFlags(checkout_variant="control")) == "checkout: control"
    assert render_checkout(FakeFlags(checkout_variant="express")) == "checkout: express-one-click"
