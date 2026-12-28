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
