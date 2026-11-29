// Example: React component with stale feature flags
// This file demonstrates the kind of code Flag Debt Sweeper cleans up.

import { useFlags } from "flagsmith/react";
import { CheckoutV1 } from "../checkout/CheckoutV1";
import { CheckoutV2 } from "../checkout/CheckoutV2";

export function PricingPage() {
  const flags = useFlags(["signup_v2", "cancelled_feature", "checkout_ab_test"]);

  // ── GRADUATED FLAG: signup_v2 ──────────────────────────
  // Enabled for all users for 3 months.
  // Sweeper removes the conditional, keeps the enabled branch.
  const renderSignupForm = () => {
    if (flags.signup_v2.enabled) {
      return (
        <form className="signup-v2">
          <input name="email" placeholder="Email" />
          <input name="name" placeholder="Name" />
          <button type="submit">Start free trial</button>
        </form>
      );
    } else {
      return (
        <form className="signup-v1-legacy">
          <input name="email" placeholder="Email" />
          <input name="first_name" placeholder="First name" />
          <input name="last_name" placeholder="Last name" />
          <input name="company" placeholder="Company" />
          <input name="phone" placeholder="Phone" />
          <button type="submit">Sign up</button>
        </form>
      );
    }
  };

  // ── ABANDONED FLAG: cancelled_feature ──────────────────
  // Disabled everywhere. Feature was cancelled.
  // Sweeper removes the entire block.
  const renderBetaBanner = () => {
    if (flags.cancelled_feature.enabled) {
      return (
        <div className="beta-banner">
          <p>Try our new beta feature!</p>
          <button>Enable beta</button>
        </div>
      );
    }
    return null;
  };

  // ── ACTIVE FLAG: checkout_ab_test ──────────────────────
  // Part of a running experiment (MULTIVARIATE type).
  // Sweeper will NOT touch it.
  const renderCheckout = () => {
    if (flags.checkout_ab_test.enabled) {
      return <CheckoutV2 />;
    }
    return <CheckoutV1 />;
  };

  return (
    <div>
      <h1>Pricing</h1>
      {renderSignupForm()}
      {renderBetaBanner()}
      {renderCheckout()}
    </div>
  );
}

// ═══════════════════════════════════════════════════════════
// AFTER Flag Debt Sweeper runs, this file becomes:
// ═══════════════════════════════════════════════════════════
//
// import { useFlags } from "flagsmith/react";
// import { CheckoutV1 } from "../checkout/CheckoutV1";
// import { CheckoutV2 } from "../checkout/CheckoutV2";
//
// export function PricingPage() {
//   const flags = useFlags(["checkout_ab_test"]);
//
//   const renderSignupForm = () => {
//     return (
//       <form className="signup-v2">
//         <input name="email" placeholder="Email" />
//         <input name="name" placeholder="Name" />
//         <button type="submit">Start free trial</button>
//       </form>
//     );
//   };
//
//   // checkout_ab_test — active experiment, untouched
//   const renderCheckout = () => {
//     if (flags.checkout_ab_test.enabled) {
//       return <CheckoutV2 />;
//     }
//     return <CheckoutV1 />;
//   };
//
//   return (
//     <div>
//       <h1>Pricing</h1>
//       {renderSignupForm()}
//       {renderCheckout()}
//     </div>
//   );
// }
