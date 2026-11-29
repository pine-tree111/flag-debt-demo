"""Tests for flag-debt-demo behavior before and after stale-flag cleanup."""

from app import render_checkout, render_page


class FakeFlags:
    """Lightweight stub matching Flagsmith SDK's feature evaluation interface."""

    def __init__(
        self,
        *,
        signup_v2: bool = True,
        cancelled_feature: bool = False,
        checkout_variant: str = "control",
    ) -> None:
        self._enabled = {
            "signup_v2": signup_v2,
            "cancelled_feature": cancelled_feature,
            "checkout_ab_test": True,
        }
        self._values = {
            "checkout_ab_test": checkout_variant,
        }

    def is_feature_enabled(self, feature_name: str) -> bool:
        return self._enabled.get(feature_name, False)

    def get_feature_value(self, feature_name: str):
        return self._values.get(feature_name)


def test_graduated_signup_path():
    page = render_page(FakeFlags(signup_v2=True))
    assert "signup-v2" in str(page["signup"])


def test_abandoned_banner_hidden_on_page():
    page = render_page(FakeFlags(cancelled_feature=False))
    assert page.get("banner") is None


def test_active_checkout_experiment_variants_stay_dynamic():
    assert render_checkout(FakeFlags(checkout_variant="control")) == "checkout: control"
    assert render_checkout(FakeFlags(checkout_variant="express")) == "checkout: express-one-click"
