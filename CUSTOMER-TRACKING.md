# Customers, accounts and order tracking

The upgrade adds customer suggestions in the invoice form and a Customers & Accounts tab. Existing customer names are registered from saved invoices. A typed new customer is saved when the invoice is saved; customers can also be added directly in the customer list. Names are matched after trimming, collapsing whitespace and ignoring case.

Account totals use all saved invoices and their recorded payments, in USD. Local drafts are excluded. Each customer's view shows invoices, received payments and the outstanding balance. Refresh loads changes from other devices.

Each invoice has an order status, sea/air shipping method, optional estimated delivery date or date range, and a separate customer-visible note. Save the invoice online to publish tracking updates. These fields do not change the professional invoice print layout.

## Customer links

In Customers & Accounts, select a customer and enable the tracking link. Copy that link and send it to the intended customer. `track.html` shows only that customer's invoices, item descriptions and quantities, shipment details and tracking updates. Prices, payment history, invoice notes and contact information are excluded from the anonymous response.

Anyone with a customer's link can view that customer's order information. Links contain random 256-bit tokens in the URL fragment; they are disabled by default. Disable a link to stop access, or change it to invalidate the previous token. Links provide read-only access and cannot edit invoices. No customer list or invoice table is exposed to anonymous requests.

The customer page refreshes when reopened and every minute while visible. It also has a manual Refresh button. Customers with more than 50 invoices can load additional pages.

## Database setup

Existing installations: run `customer-tracking.sql` once after the original invoice setup. This migration has already been applied to the YallaShip project. It preserves invoice documents and revision numbers, backfills the customer list, adds owner-only customer policies, and installs a token-checked read-only function for the portal.

New installations: run `supabase-setup.sql`, then `customer-tracking.sql`. Update the public configuration in both `index.html` and `track.html`. Publish only public publishable/anon keys, never service-role keys or database credentials. Deploy both HTML files in the same folder.

## Verification

Local checks cover original commercial/CBM invoice calculations, payment totals per customer, name normalization, tracking validation, safe HTML rendering and customer-page field visibility. Transactional database tests verify owner isolation, default-disabled links, valid/invalid tokens, disabling and rotating links, invoice grouping, live status changes, older-client preservation, and denied anonymous table access. Test records are rolled back. Browser QA covers accounts, adding a customer, generating a link and portal rendering using isolated local fixtures. No test invoices were added to the live ledger.

## Customer picker and reversible deletion

The invoice form uses its own searchable customer picker with a visible Choose button, touch/click selection, arrow-key navigation and Enter/Escape support. It does not depend on browser datalist support. Typed new names remain supported.

Select a customer in Customers & Accounts and choose Delete from list to archive the customer. This hides the name from active customer suggestions, disables the tracking link and invalidates its token. All invoices, payments and global account totals remain intact. Show deleted customers to restore a customer. Restoration keeps the previous link disabled; a fresh link must be enabled separately. Adding an already archived name through the Add Customer form restores the existing customer rather than duplicating it.

Run `customer-archive.sql` once after `customer-tracking.sql` for this upgrade. It has already been applied to the YallaShip project. Owner-only RLS remains in force, and the server also prevents sharing archived customers. Transactional database tests verify archive/restore, retained invoices and invalidated links. Local browser tests verify clicking, searching, keyboard selection, hiding and restoring customer names.

## Unconfirmed orders and status colors

The status selector and customer portal include Unconfirmed (`pending`) before Confirmed. Saved invoices retain their current statuses. Status badges use red for Unconfirmed, light blue for Confirmed, yellow for Production, orange for Ready, blue for Shipping, purple for Arrived in Lebanon, and green for Delivered. Labels accompany all colors. Badges appear in the editor, saved-invoice list, customer accounts and tracking page; the invoice print layout remains monochrome. Run `order-status-pending.sql` once on existing databases. The migration has already been applied to YallaShip.

The customer tracking page uses English labels, statuses, dates and messages in a left-to-right layout. The administration interface remains Arabic. Product descriptions and customer-visible notes retain the language entered by the administrator.

## Multiple CBM rates in one shipping invoice

Shipping-only invoices support up to 100 shipping lines. Each line has its own cargo description, optional carton count and weight, CBM volume and price per CBM. Charges are rounded to cents per line and then added. Payments, outstanding balances and customer account totals use the combined total. The printed invoice lists every line separately.

Existing single-shipment invoices open as one line without changing their amounts. The legacy `shipment` field is retained for compatibility; new invoices also store the complete `shipments` array. An older cached client is blocked from saving an existing multi-line shipping invoice without its lines, so users should refresh the application on every device after the upgrade.

The customer tracking page shows all shipment descriptions, cartons, volumes and weights. Private rates remain excluded from the token-checked API response. Run `multiple-shipping-lines.sql` once after the existing setup migrations. It has already been applied to YallaShip. Verification covers mixed rates, per-line rounding, legacy amounts, validation of every line, partial/final payments, printed rows, account totals, safe portal projection and older-client protection. Test records are rolled back.
