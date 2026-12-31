# GAMES STORE — Build status

## Implemented in this source package
- Arabic RTL responsive storefront with the selected black / neon purple / electric blue visual direction.
- Light/dark theme toggle.
- PWA manifest, icon, and basic service worker shell cache.
- Game catalog and product catalog from Supabase; demo catalog is used only when Supabase is not configured.
- Product search, game filters, product detail modal.
- Persistent browser cart, quantity controls, guest checkout.
- Secure guest order creation RPC that recalculates totals from database prices.
- Guest tracking RPC requiring order number and phone.
- Availability-first workflow.
- Payment settings for Vodafone Cash and InstaPay stored in Supabase.
- Payment proof upload to private Storage bucket and submission RPC.
- Admin authentication with explicit allowlist (`admin_users`).
- Admin order review, availability approval/rejection, payment proof preview, payment approval/rejection, and text delivery.
- Basic product creation and activation/deactivation from admin panel.
- Telegram server function for new order, proof, and status-change notices.
- SQL schema, RLS policies, starter game records, and order activity logging trigger.

## Not implemented yet — must be completed before calling the store feature-complete
- Full game/category/page builder and homepage section management.
- Dynamic per-product custom checkout fields (currently a general notes field).
- Full product variants and bundle logic.
- Supplier CRM, supplier comparisons, and cost/profit accounting dashboards.
- Gaming-account vault and encrypted credential delivery workflow.
- Digital-code inventory with unique-code reservation and atomic fulfillment.
- Subscription lifecycle management.
- Full warranty claims workflow.
- Live chat and AI assistant with human handoff.
- Complete Telegram settings/testing UI and notification preferences.
- Coupons, scheduled promotions, reviews, referrals, loyalty, and VIP tiers.
- Multi-currency conversion and localized content management.
- Push notification subscription management.
- Ads manager, social links manager, CMS pages, SEO editor, analytics, exports, and sales goals.
- Automated offsite backups and restore testing.
- Full audit logging for all admin entities, not only order state transitions.
- Automated test suite, penetration/security review, and production acceptance testing.

Do not accept real customer orders until Supabase is configured, real product prices and payment details are entered, and end-to-end testing is complete.
